#include "screenCasting.hpp"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDebug>
#include <QFile>
#include <QFileInfo>
#include <QList>
#include <QStandardPaths>
#include <QVariantMap>

#include <signal.h>
#include <sys/prctl.h>

namespace {

const QString kService = QStringLiteral("org.gnome.NetworkDisplays.Manager");
const QString kPath = QStringLiteral("/org/gnome/NetworkDisplays/Manager");
const QString kProperties = QStringLiteral("org.freedesktop.DBus.Properties");
const QString kDaemon = QStringLiteral("gnome-network-displays-daemon");
const QString kStreamHelper = QStringLiteral("/usr/libexec/gnome-network-displays-stream");
// Arch installs the helper in /usr/lib (libexecdir), matching the daemon.
const QString kStreamHelperArch = QStringLiteral("/usr/lib/gnome-network-displays-stream");

// Values from GNOME Network Displays 0.98+ nd-sink.h (NdSinkProtocol).
constexpr uint kWfdP2p = 3;
constexpr uint kWfdMice = 4;
constexpr uint kChromecast = 5;
constexpr uint kSinkStateStreaming = 0x1000;
constexpr int kScanDurationMs = 10000;
constexpr int kStopGracePeriodMs = 1200;
constexpr qint64 kStreamingWriteThreshold = 16 * 1024;

bool systemctl(const QStringList &args)
{
    return QProcess::startDetached(QStringLiteral("systemctl"),
                                   QStringList{QStringLiteral("--user")} + args);
}

template <typename Handler>
void callAsync(const QDBusMessage &message, QObject *context, Handler handler,
               int timeoutMs = 5000)
{
    auto *watcher = new QDBusPendingCallWatcher(
        QDBusConnection::sessionBus().asyncCall(message, timeoutMs), context);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, context,
                     [watcher, handler] {
        handler(*watcher);
        watcher->deleteLater();
    });
}

bool serviceRegistered()
{
    auto *bus = QDBusConnection::sessionBus().interface();
    return bus && bus->isServiceRegistered(kService);
}

QString displayName(const QString &name)
{
    const QString trimmed = name.trimmed();
    if (trimmed.isEmpty())
        return QStringLiteral("Wireless display");

    // GND joins Chromecast friendly name and model with " - ". Skyworth
    // advertises the same value for both (for example "SWTV - SWTV").
    const QStringList parts = trimmed.split(QStringLiteral(" - "), Qt::KeepEmptyParts);
    bool allSame = parts.size() > 1;
    for (const QString &part : parts) {
        if (part.trimmed().isEmpty()
                || part.trimmed().compare(parts.first().trimmed(), Qt::CaseInsensitive) != 0) {
            allSame = false;
            break;
        }
    }
    return allSame ? parts.first().trimmed() : trimmed;
}

qint64 readWrittenBytes(qint64 pid)
{
    QFile ioFile(QStringLiteral("/proc/%1/io").arg(pid));
    if (!ioFile.open(QIODevice::ReadOnly))
        return -1;

    const QList<QByteArray> lines = ioFile.readAll().split('\n');
    for (const QByteArray &line : lines) {
        if (!line.startsWith(QByteArrayLiteral("wchar:")))
            continue;
        bool ok = false;
        const qint64 written = line.mid(6).trimmed().toLongLong(&ok);
        return ok ? written : -1;
    }
    return -1;
}

} // namespace

namespace sleex::services {

ScreenCasting::ScreenCasting(QObject *parent) : QObject(parent)
{
    m_available = !QStandardPaths::findExecutable(kDaemon).isEmpty()
        && (QFileInfo(kStreamHelper).isExecutable()
            || QFileInfo(kStreamHelperArch).isExecutable())
        && !QStandardPaths::findExecutable(QStringLiteral("systemctl")).isEmpty();

    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kProperties, QStringLiteral("PropertiesChanged"),
                this, SLOT(readDisplays()));
    auto *watcher = new QDBusServiceWatcher(
        kService, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged,
            this, &ScreenCasting::readDisplays);

    m_daemon.setProcessChannelMode(QProcess::ForwardedChannels);
    // Discovery should not remain orphaned if the shell exits unexpectedly.
    m_daemon.setChildProcessModifier([] { ::prctl(PR_SET_PDEATHSIG, SIGTERM); });
    connect(&m_daemon, &QProcess::started, this, [this] {
        if (m_browsing)
            readDisplays();
    });
    connect(&m_daemon, &QProcess::errorOccurred, this,
            [this](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        m_ownsDaemon = false;
        ++m_daemonStopGeneration;
        m_stoppingDaemon = false;
        m_restartAfterStop = false;
        setScanning(false);
        setError(QStringLiteral("Could not start the casting service"));
    });
    connect(&m_daemon, &QProcess::finished, this,
            [this](int, QProcess::ExitStatus) {
        const bool restart = m_restartAfterStop;
        const bool unexpected = m_browsing && !m_stoppingDaemon
            && !restart && !serviceRegistered();
        ++m_daemonStopGeneration;
        m_stoppingDaemon = false;
        m_ownsDaemon = false;
        m_restartAfterStop = false;

        if (unexpected)
            setError(QStringLiteral("The casting service stopped unexpectedly"));
        if (restart && m_browsing) {
            setError({});
            startDaemon();
            startScan();
        }
    });

    m_pollTimer.setInterval(1000);
    connect(&m_pollTimer, &QTimer::timeout, this, &ScreenCasting::pollUnit);
    connect(&m_poll, &QProcess::finished, this, &ScreenCasting::onPolled);
    connect(&m_poll, &QProcess::errorOccurred, this,
            [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart && !m_unit.isEmpty()) {
            stopActiveUnit();
            endSession(QStringLiteral("Could not monitor the casting session"));
        }
    });

    m_scanTimer.setSingleShot(true);
    m_scanTimer.setInterval(kScanDurationMs);
    connect(&m_scanTimer, &QTimer::timeout, this, &ScreenCasting::finishScan);
}

ScreenCasting::~ScreenCasting()
{
    m_scanTimer.stop();
    m_pollTimer.stop();
    m_poll.disconnect(this);
    m_daemon.disconnect(this);

    // A cast is represented by a transient systemd user unit. Stop that unit
    // independently of the daemon so it cannot outlive the shell process.
    if (!m_unit.isEmpty())
        systemctl({QStringLiteral("stop"), QStringLiteral("--no-block"), m_unit});

    // Never terminate a daemon that was already running before Sleex opened
    // this page. Only synchronously clean up the child process we own here.
    if (m_ownsDaemon && m_daemon.state() != QProcess::NotRunning) {
        m_daemon.terminate();
        if (!m_daemon.waitForFinished(1000)) {
            m_daemon.kill();
            m_daemon.waitForFinished(500);
        }
    }
}

void ScreenCasting::setBrowsing(bool browsing)
{
    if (browsing == m_browsing)
        return;

    m_browsing = browsing;
    if (!browsing) {
        m_scanTimer.stop();
        setScanning(false);
        if (m_activeName.isEmpty())
            clearDisplays();
        stopIdleDaemon();
        return;
    }

    refresh();
}

void ScreenCasting::startDaemon()
{
    if (!m_available || m_ownsDaemon || serviceRegistered()
            || m_daemon.state() != QProcess::NotRunning)
        return;

    m_stoppingDaemon = false;
    m_ownsDaemon = true;
    m_daemon.start(kDaemon, QStringList{});
}

void ScreenCasting::stopDaemon()
{
    // A daemon not launched by this object may belong to another client.
    if (!m_ownsDaemon || m_daemon.state() == QProcess::NotRunning
            || m_stoppingDaemon)
        return;

    m_stoppingDaemon = true;
    const int stopGeneration = ++m_daemonStopGeneration;
    m_daemon.terminate();
    QTimer::singleShot(kStopGracePeriodMs, this, [this, stopGeneration] {
        if (stopGeneration == m_daemonStopGeneration && m_stoppingDaemon
                && m_daemon.state() != QProcess::NotRunning)
            m_daemon.kill();
    });
}

void ScreenCasting::stopIdleDaemon()
{
    if (m_browsing || !m_activeName.isEmpty())
        return;
    stopDaemon();
}

void ScreenCasting::refresh()
{
    if (!m_available || !m_activeName.isEmpty())
        return;

    setError({});
    clearDisplays();

    // Restart only a daemon owned by this object. Reuse an existing user
    // daemon rather than killing another application's session.
    if (m_stoppingDaemon || m_ownsDaemon) {
        m_restartAfterStop = true;
        setScanning(true);
        if (!m_stoppingDaemon)
            stopDaemon();
        return;
    }

    startDaemon();
    startScan();
}

void ScreenCasting::startScan()
{
    // Discard anything an in-flight reply may have added since refresh().
    clearDisplays();
    m_scanTimer.start();
    setScanning(true);
    readDisplays();
}

void ScreenCasting::finishScan()
{
    m_scanTimer.stop();
    // Stop the progress indicator, not discovery itself. Some receivers take
    // longer than the initial scan window to advertise; keep listening while
    // the Display page is open and let setBrowsing(false) clean up afterwards.
    setScanning(false);
}

void ScreenCasting::readDisplays()
{
    // Do not let the daemon instance being replaced republish its old sink
    // list after clearing. The finished handler starts a fresh scan.
    if (m_stoppingDaemon || m_restartAfterStop)
        return;
    if (!serviceRegistered())
        return;

    // Coalesce property-change bursts and the one-second session poll into a
    // single outstanding D-Bus request. A final read is queued if one arrives
    // while the request is in flight.
    if (m_readPending) {
        m_readAgain = true;
        return;
    }

    auto message = QDBusMessage::createMethodCall(
        kService, kPath, kProperties, QStringLiteral("Get"));
    message << kService << QStringLiteral("Displays");

    m_readPending = true;
    const int generation = m_generation;
    callAsync(message, this, [this, generation](const QDBusPendingCall &call) {
        m_readPending = false;
        const bool readAgain = m_readAgain;
        m_readAgain = false;

        const QDBusPendingReply<QDBusVariant> reply = call;
        // A temporary D-Bus error must not erase a valid display list.
        if (generation == m_generation && !m_stoppingDaemon
                && !m_restartAfterStop && !reply.isError()) {
            QVariantList displays;
            bool sinkStreaming = false;
            const auto sinks = qdbus_cast<QList<QVariantMap>>(
                reply.value().variant());

            for (const QVariantMap &sink : sinks) {
                const QString uuid = sink.value(QStringLiteral("uuid")).toString();
                if (uuid.isEmpty())
                    continue;

                const QString name = displayName(
                    sink.value(QStringLiteral("display-name")).toString());
                const uint protocol = sink.value(QStringLiteral("protocol")).toUInt();
                const QString protocolName = protocol == kChromecast
                    ? QStringLiteral("chromecast")
                    : (protocol == kWfdP2p || protocol == kWfdMice)
                        ? QStringLiteral("miracast")
                        : QStringLiteral("unknown");

                displays.append(QVariantMap{
                    {QStringLiteral("uuid"), uuid},
                    {QStringLiteral("name"), name},
                    {QStringLiteral("protocol"), protocolName},
                });

                // Match by the daemon's stable sink UUID only. Display names
                // are not unique and can be duplicated by identical receivers.
                if (!m_activeUuid.isEmpty()
                        && uuid.compare(m_activeUuid, Qt::CaseInsensitive) == 0
                        && sink.value(QStringLiteral("state")).toUInt()
                            == kSinkStateStreaming)
                    sinkStreaming = true;
            }

            // The manager exposes discovery sinks while the actual stream runs
            // in a separate systemd unit. A confirmed streaming state is
            // monotonic for the lifetime of this unit and is cleared on exit.
            if (sinkStreaming && !m_streaming) {
                m_streaming = true;
                Q_EMIT sessionChanged();
            }
            if (displays != m_displays) {
                m_displays = displays;
                Q_EMIT displaysChanged();
            }
            if (!m_displays.isEmpty() && m_scanning)
                finishScan();
        }

        if (readAgain)
            readDisplays();
    });
}

void ScreenCasting::startCast(const QString &uuid, const QString &name)
{
    const QString sinkUuid = uuid.trimmed();
    if (!m_available || sinkUuid.isEmpty() || !m_activeName.isEmpty())
        return;

    bool displayAvailable = false;
    for (const QVariant &display : m_displays) {
        if (display.toMap().value(QStringLiteral("uuid")).toString()
                .compare(sinkUuid, Qt::CaseInsensitive) == 0) {
            displayAvailable = true;
            break;
        }
    }
    if (!displayAvailable) {
        setError(QStringLiteral("This display is no longer available. Search again."));
        return;
    }

    if (!serviceRegistered()) {
        setError(QStringLiteral("The casting service is not running. Search again."));
        return;
    }

    m_scanTimer.stop();
    setScanning(false);
    setError({});
    m_activeName = displayName(name);
    m_activeUuid = sinkUuid;
    m_starting = true;
    m_cancelStart = false;
    m_streaming = false;
    m_stopping = false;
    const int generation = ++m_sessionGeneration;
    Q_EMIT sessionChanged();

    auto message = QDBusMessage::createMethodCall(
        kService, kPath, kService, QStringLiteral("StartStream"));
    message << sinkUuid;

    callAsync(message, this, [this, generation](const QDBusPendingCall &call) {
        const QDBusPendingReply<QString> reply = call;
        if (generation != m_sessionGeneration) {
            if (!reply.isError() && !reply.value().isEmpty())
                systemctl({QStringLiteral("stop"), QStringLiteral("--no-block"),
                          reply.value()});
            return;
        }

        if (reply.isError() || reply.value().trimmed().isEmpty()) {
            qWarning() << "ScreenCasting: StartStream failed"
                       << (reply.isError() ? reply.error().message()
                                           : QStringLiteral("empty unit name"));
            endSession(m_cancelStart ? QString()
                                     : QStringLiteral("Could not connect. Try again."));
            return;
        }

        m_unit = reply.value().trimmed();
        m_starting = false;
        m_stopPolls = 0;
        m_pollTimer.start();
        if (m_cancelStart || m_stopping)
            stopActiveUnit();
        Q_EMIT sessionChanged();
    }, 15000);
}

void ScreenCasting::stopCast()
{
    if (m_activeName.isEmpty() || m_stopping)
        return;

    m_stopping = true;
    m_cancelStart = m_starting;
    m_stopPolls = 0;
    Q_EMIT sessionChanged();

    // StartStream is asynchronous. Remember the cancellation and stop the
    // transient unit as soon as its name is returned instead of silently
    // ignoring Stop while the connection dialog is still opening.
    if (!m_starting)
        stopActiveUnit();
}

void ScreenCasting::stopActiveUnit()
{
    if (m_unit.isEmpty())
        return;

    if (!systemctl({QStringLiteral("stop"), QStringLiteral("--no-block"), m_unit}))
        setError(QStringLiteral("Could not request the cast to stop"));
}

void ScreenCasting::pollUnit()
{
    if (m_unit.isEmpty())
        return;

    // Keep D-Bus sink updates flowing, but never block the UI thread while
    // asking systemd for the stream process PID/state.
    readDisplays();

    if (m_stopping && ++m_stopPolls == 3)
        systemctl({QStringLiteral("kill"), QStringLiteral("--signal=SIGKILL"), m_unit});

    if (m_poll.state() == QProcess::NotRunning) {
        m_polledUnit = m_unit;
        m_poll.start(QStringLiteral("systemctl"),
                     {QStringLiteral("--user"), QStringLiteral("show"), m_polledUnit,
                      QStringLiteral("--property=ActiveState"),
                      QStringLiteral("--property=ExecMainPID")});
    }
}

void ScreenCasting::onPolled()
{
    const QString polledUnit = m_polledUnit;
    m_polledUnit.clear();
    // Ignore a late result from the previous session after a quick reconnect.
    if (m_unit.isEmpty() || polledUnit.isEmpty() || polledUnit != m_unit)
        return;

    if (m_poll.exitStatus() != QProcess::NormalExit || m_poll.exitCode() != 0) {
        qWarning() << "ScreenCasting: Could not inspect stream unit"
                   << polledUnit << m_poll.readAllStandardError();
        stopActiveUnit();
        endSession(QStringLiteral("Could not monitor the casting session"));
        return;
    }

    QString activeState;
    qint64 pid = 0;
    const QList<QByteArray> lines = m_poll.readAllStandardOutput().split('\n');
    for (const QByteArray &line : lines) {
        if (line.startsWith(QByteArrayLiteral("ActiveState="))) {
            activeState = QString::fromUtf8(line.mid(12)).trimmed();
        } else if (line.startsWith(QByteArrayLiteral("ExecMainPID="))) {
            bool ok = false;
            const qint64 parsedPid = QString::fromUtf8(line.mid(12).trimmed())
                                        .toLongLong(&ok);
            if (ok && parsedPid > 0)
                pid = parsedPid;
        }
    }

    if (activeState == QStringLiteral("active")) {
        if (!m_streaming && pid > 0
                && readWrittenBytes(pid) >= kStreamingWriteThreshold) {
            m_streaming = true;
            Q_EMIT sessionChanged();
        }
        return;
    }

    if (activeState == QStringLiteral("activating")
            || activeState == QStringLiteral("deactivating")
            || activeState == QStringLiteral("reloading"))
        return;

    if (activeState.isEmpty()) {
        qWarning() << "ScreenCasting: Missing ActiveState for stream unit" << polledUnit;
        stopActiveUnit();
        endSession(QStringLiteral("Could not determine the casting session state"));
        return;
    }

    const QString endError = m_stopping ? QString()
        : m_streaming ? QStringLiteral("Casting ended.")
                      : QStringLiteral("Could not connect. Try again.");
    endSession(endError);
}

void ScreenCasting::endSession(const QString &error)
{
    m_pollTimer.stop();
    if (!m_unit.isEmpty())
        systemctl({QStringLiteral("reset-failed"), m_unit});

    ++m_sessionGeneration;
    m_unit.clear();
    m_activeName.clear();
    m_activeUuid.clear();
    m_starting = false;
    m_cancelStart = false;
    m_streaming = false;
    m_stopping = false;
    setError(error);
    Q_EMIT sessionChanged();
    stopIdleDaemon();
}

void ScreenCasting::clearDisplays()
{
    ++m_generation;
    m_readAgain = false;
    if (m_displays.isEmpty())
        return;
    m_displays.clear();
    Q_EMIT displaysChanged();
}

void ScreenCasting::setScanning(bool scanning)
{
    if (scanning == m_scanning)
        return;
    m_scanning = scanning;
    Q_EMIT scanningChanged();
}

void ScreenCasting::setError(const QString &error)
{
    if (error == m_error)
        return;
    m_error = error;
    Q_EMIT errorChanged();
}

} // namespace sleex::services
