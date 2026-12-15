#include "resourceUsage.hpp"
#include <QDebug>
#include <QDir>
#include <QStorageInfo>
#include <QTextStream>
#include <algorithm>
#include <fcntl.h>
#include <unistd.h>

namespace sleex::services {

ResourceMonitor::ResourceMonitor(QObject* parent)
    : QObject(parent)
{
    // default 1000 ms (1s) update
    m_timer.setInterval(1000);
    connect(&m_timer, &QTimer::timeout, this, &ResourceMonitor::onTimeout);
    m_timer.start();

    // initial read
    updateMemory();
    updateCpu();
    // discover sensor path before attempting to read temperature
    discoverTemperaturePath();
    updateTemperature();
    updateDisk();
}

void ResourceMonitor::setDiskPath(const QString& path) {
    const QString cleaned = path.trimmed().isEmpty() ? QStringLiteral("/") : path.trimmed();
    if (m_diskPath == cleaned) return;
    m_diskPath = cleaned;
    updateDisk();
}

void ResourceMonitor::setUpdateIntervalMs(int ms) {
    if (ms <= 0) ms = 1000;
    if (m_timer.interval() == ms) return;
    m_timer.setInterval(ms);
    emit intervalChanged();
}

void ResourceMonitor::onTimeout() {
    updateMemory();
    updateCpu();
    updateTemperature();
    if (++m_diskTickCounter >= 3600) {
        m_diskTickCounter = 0;
        updateDisk();
    }
}

void ResourceMonitor::updateMemory() {
    // use sysinfo(2) — very cheap
    QFile f("/proc/meminfo");
    if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        const QByteArray all = f.readAll();
        auto getVal = [&](const char* key) -> double {
            int idx = all.indexOf(key);
            if (idx < 0) return 0.0;
            const char* start = all.constData() + idx + strlen(key);
            unsigned long long v = 0;
            sscanf(start, "%llu", &v);
            return static_cast<double>(v); // Already in KiB!
        };

        m_memoryTotal = getVal("MemTotal:");
        m_memoryFree  = getVal("MemAvailable:"); 
        m_swapTotal   = getVal("SwapTotal:");
        m_swapFree    = getVal("SwapFree:");

        emit memoryChanged();
        return;
    }
}

void ResourceMonitor::updateCpu() {
    // Read /proc/stat in one shot with ::open/read for speed
    int fd = ::open("/proc/stat", O_RDONLY | O_CLOEXEC);
    if (fd < 0) return;

    char buf[1024];
    ssize_t n = ::read(fd, buf, sizeof(buf) - 1);
    ::close(fd);
    if (n <= 0) return;
    buf[n] = '\0';

    // find line starting with "cpu "
    const char* p = strstr(buf, "cpu ");
    if (!p) return;

    // parse first 7-8 fields: user nice system idle iowait irq softirq steal
    unsigned long long user=0, nice=0, system=0, idle=0, iowait=0, irq=0, softirq=0, steal=0;
    // Use sscanf — fast enough for small string
    int parsed = sscanf(p + 4, "%llu %llu %llu %llu %llu %llu %llu %llu",
                        &user, &nice, &system, &idle, &iowait, &irq, &softirq, &steal);
    unsigned long long idleAll = idle + iowait;
    unsigned long long nonIdle = user + nice + system + irq + softirq + steal;
    unsigned long long total = idleAll + nonIdle;

    if (m_prevTotal != 0) {
        unsigned long long totalDiff = total - m_prevTotal;
        unsigned long long idleDiff = idleAll - m_prevIdle;
        if (totalDiff > 0) {
            m_cpuUsage = static_cast<double>(totalDiff - idleDiff) / static_cast<double>(totalDiff);
        } else {
            m_cpuUsage = 0.0;
        }
        emit cpuChanged();
    }

    m_prevTotal = total;
    m_prevIdle = idleAll;
}

void ResourceMonitor::discoverTemperaturePath() {
    QDir d("/sys/class/hwmon");
    const auto entries = d.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);

    auto readTrimmed = [](const QString &path) -> QString {
        QFile f(path);
        return f.open(QIODevice::ReadOnly | QIODevice::Text)
                   ? QString::fromUtf8(f.readAll()).trimmed()
                   : QString();
    };

    // Priority list: AMD (k10temp / zenpower), Intel (coretemp), generic ACPI fallback
    const QStringList preferredDrivers = {"k10temp", "zenpower", "coretemp", "acpitz"};

    for (const QString &targetDriver : preferredDrivers) {
        for (const QFileInfo &fi : entries) {
            QString hwmonPath = fi.filePath();
            if (readTrimmed(hwmonPath + "/name") != targetDriver) continue;

            // For AMD (k10temp/zenpower), explicitly hunt for Tctl or Tdie
            // because temp1_input isn't guaranteed to be the primary die temp on all Ryzen chips
            if (targetDriver == "k10temp" || targetDriver == "zenpower") {
                for (int i = 1; i <= 8; ++i) {
                    QString label = readTrimmed(QString("%1/temp%2_label").arg(hwmonPath).arg(i));
                    if (label == "Tctl" || label == "Tdie") {
                        QString candidate = QString("%1/temp%2_input").arg(hwmonPath).arg(i);
                        if (QFileInfo::exists(candidate)) {
                            m_temperaturePath = candidate;
                            return;
                        }
                    }
                }
            }

            // For coretemp (temp1_input is Package id 0) or acpitz, temp1_input is right
            QString candidate = hwmonPath + "/temp1_input";
            if (QFileInfo::exists(candidate)) {
                m_temperaturePath = candidate;
                return;
            }
        }
    }

    // Fallback: thermal_zone (look for x86_pkg_temp first, then anything valid)
    QString firstValidZone;
    for (int i = 0; i < 16; ++i) {
        QString zoneDir = QString("/sys/class/thermal/thermal_zone%1").arg(i);
        QString tempFile = zoneDir + "/temp";
        if (!QFileInfo::exists(tempFile)) continue;

        if (readTrimmed(zoneDir + "/type") == "x86_pkg_temp") {
            m_temperaturePath = tempFile;
            return;
        }
        if (firstValidZone.isEmpty()) firstValidZone = tempFile;
    }
    m_temperaturePath = firstValidZone;
}


void ResourceMonitor::updateTemperature() {
    if (m_temperaturePath.isEmpty()) return;
    QFile f(m_temperaturePath);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) return;
    bool ok = false;
    long long val = f.readAll().trimmed().toLongLong(&ok);
    if (!ok) return;
    if (val == 0) return;
    m_cpuTemperature = (val > 1000) ? int(val / 1000) : int(val);
    emit cpuChanged();
}

void ResourceMonitor::updateDisk() {
    QStorageInfo storage(m_diskPath);
    if (!storage.isValid()) {
        storage = QStorageInfo::root();
    }
    if (!storage.isValid()) return;

    m_diskTotal = static_cast<double>(storage.bytesTotal());
    m_diskFree = static_cast<double>(storage.bytesAvailable());
    m_diskUsed = std::max(0.0, m_diskTotal - m_diskFree);
    emit diskChanged();
}

} // namespace sleex::services
