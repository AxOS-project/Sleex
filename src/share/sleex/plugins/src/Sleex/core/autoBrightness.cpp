#include "autoBrightness.hpp"

#include <QByteArray>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QStringList>

#include <algorithm>
#include <cmath>

namespace SleexCore {

namespace {

constexpr int POLL_INTERVAL_MS = 1000;
constexpr int ANIM_INTERVAL_MS = 25;
constexpr int ANIM_DURATION_MS = 1200;

constexpr double MIN_AUTO_BRIGHTNESS = 0.08;
constexpr double MAX_BRIGHTNESS = 1.0;
constexpr double MAX_LUX_REF = 2000.0;

constexpr double EMA_ALPHA = 0.25;
constexpr double HYSTERESIS_THRESHOLD = 0.03;
constexpr double EXTERNAL_CHANGE_TOLERANCE = 0.015;

bool readDoubleFile(const QString& path, double& outValue) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return false;
    }
    const QByteArray raw = file.readAll().trimmed();
    bool ok = false;
    const double parsed = raw.toDouble(&ok);
    if (!ok || !std::isfinite(parsed)) {
        return false;
    }
    outValue = parsed;
    return true;
}

bool readUInt32File(const QString& path, uint32_t& outValue) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return false;
    }
    const QByteArray raw = file.readAll().trimmed();
    bool ok = false;
    const unsigned long parsed = raw.toULong(&ok);
    if (!ok) {
        return false;
    }
    outValue = static_cast<uint32_t>(parsed);
    return true;
}

int backlightPriority(const QString& type) {
    if (type == QLatin1String("raw")) return 3;
    if (type == QLatin1String("platform")) return 2;
    if (type == QLatin1String("firmware")) return 1;
    return 0;
}

} // namespace

AutoBrightness::AutoBrightness(QObject* parent) : QObject(parent) {
    discoverSensor();
    discoverBacklight();

    available_ = !sensorValuePath_.isEmpty() && !backlightName_.empty() && maxBrightness_ > 0;

    if (available_) {
        const double hw = readCurrentBrightness();
        if (hw >= 0.0) {
            currentBrightness_ = hw;
            targetBrightness_ = hw;
        }
    }

    pollTimer_.setInterval(POLL_INTERVAL_MS);
    connect(&pollTimer_, &QTimer::timeout, this, &AutoBrightness::pollSensor);

    animTimer_.setInterval(ANIM_INTERVAL_MS);
    connect(&animTimer_, &QTimer::timeout, this, &AutoBrightness::stepAnimation);
}

AutoBrightness::~AutoBrightness() {
    pollTimer_.stop();
    animTimer_.stop();
    logindProxy_.reset();
    systemBus_.reset();
}

void AutoBrightness::discoverSensor() {
    QDir iioDir(QStringLiteral("/sys/bus/iio/devices"));
    if (!iioDir.exists()) {
        return;
    }

    const QStringList entries = iioDir.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QString& entry : entries) {
        if (!entry.startsWith(QLatin1String("iio:device"))) {
            continue;
        }

        const QString devPath = iioDir.filePath(entry);
        const QString rawPath = devPath + QStringLiteral("/in_illuminance_raw");
        double probe = 0.0;
        if (readDoubleFile(rawPath, probe)) {
            sensorValuePath_ = rawPath;

            double scale = 1.0;
            if (readDoubleFile(devPath + QStringLiteral("/in_illuminance_scale"), scale) && scale > 0.0) {
                sensorScale_ = scale;
            } else {
                sensorScale_ = 1.0;
            }

            double offset = 0.0;
            if (readDoubleFile(devPath + QStringLiteral("/in_illuminance_offset"), offset)) {
                sensorOffset_ = offset;
            } else {
                sensorOffset_ = 0.0;
            }
            return;
        }

        const QString inputPath = devPath + QStringLiteral("/in_illuminance_input");
        if (readDoubleFile(inputPath, probe)) {
            sensorValuePath_ = inputPath;
            sensorScale_ = 1.0;
            sensorOffset_ = 0.0;
            return;
        }
    }
}

void AutoBrightness::discoverBacklight() {
    QDir blDir(QStringLiteral("/sys/class/backlight"));
    if (!blDir.exists()) {
        return;
    }

    int bestPriority = -1;
    const QStringList entries = blDir.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QString& entry : entries) {
        const QString devPath = blDir.filePath(entry);
        const QString maxPath = devPath + QStringLiteral("/max_brightness");
        const QString brPath = devPath + QStringLiteral("/brightness");

        uint32_t maxVal = 0;
        uint32_t curVal = 0;
        if (!readUInt32File(maxPath, maxVal) || maxVal == 0 || !readUInt32File(brPath, curVal)) {
            continue;
        }

        int priority = 0;
        QFile typeFile(devPath + QStringLiteral("/type"));
        if (typeFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
            priority = backlightPriority(QString::fromUtf8(typeFile.readAll()).trimmed());
        }

        if (priority > bestPriority) {
            bestPriority = priority;
            backlightName_ = entry.toStdString();
            backlightBrightnessPath_ = brPath;
            maxBrightness_ = maxVal;
        }
    }
}

void AutoBrightness::setEnabled(bool enabled) {
    if (!available_) {
        enabled = false;
    }
    if (enabled_ == enabled) {
        return;
    }

    enabled_ = enabled;
    emit enabledChanged();

    if (enabled_) {
        bias_ = 0.0;
        hasLuxSample_ = false;
        hasWrittenRaw_ = false;
        lastEmittedPercent_ = -1;
        warnedWriteFailure_ = false;

        const double hw = readCurrentBrightness();
        if (hw >= 0.0) {
            currentBrightness_ = hw;
            targetBrightness_ = hw;
            emit currentBrightnessChanged();
        }

        if (!paused_) {
            pollTimer_.start();
            pollSensor();
        }
    } else {
        pollTimer_.stop();
        animTimer_.stop();
        bias_ = 0.0;
        hasLuxSample_ = false;
        hasWrittenRaw_ = false;
        logindProxy_.reset();
        systemBus_.reset();
    }
}

void AutoBrightness::setPaused(bool paused) {
    if (paused_ == paused) {
        return;
    }

    paused_ = paused;
    emit pausedChanged();

    if (paused_) {
        pollTimer_.stop();
        animTimer_.stop();
    } else if (enabled_ && available_) {
        const double hw = readCurrentBrightness();
        if (hw >= 0.0) {
            currentBrightness_ = hw;
            targetBrightness_ = hw;
            emit currentBrightnessChanged();
        }
        hasWrittenRaw_ = false;
        pollTimer_.start();
        pollSensor();
    }
}

void AutoBrightness::notifyManualBrightness(double level) {
    if (!available_ || !enabled_) {
        return;
    }

    level = std::clamp(level, 0.01, MAX_BRIGHTNESS);
    animTimer_.stop();

    if (hasLuxSample_) {
        bias_ = std::clamp(level - lastBaseTarget_, -0.9, 0.9);
    }

    currentBrightness_ = level;
    targetBrightness_ = level;
    lastWrittenRaw_ = static_cast<uint32_t>(
        std::clamp<long>(std::lround(level * maxBrightness_), 1L, static_cast<long>(maxBrightness_)));
    hasWrittenRaw_ = true;
    lastEmittedPercent_ = static_cast<int>(std::lround(level * 100.0));
    emit currentBrightnessChanged();
}

void AutoBrightness::resetBias() {
    bias_ = 0.0;
    if (available_ && enabled_ && !paused_) {
        pollSensor();
    }
}

bool AutoBrightness::readLux(double& outLux) const {
    if (sensorValuePath_.isEmpty()) {
        return false;
    }

    double rawValue = 0.0;
    if (!readDoubleFile(sensorValuePath_, rawValue)) {
        return false;
    }

    outLux = std::max(0.0, (rawValue + sensorOffset_) * sensorScale_);
    return true;
}

double AutoBrightness::readCurrentBrightness() const {
    if (backlightBrightnessPath_.isEmpty() || maxBrightness_ == 0) {
        return -1.0;
    }

    uint32_t cur = 0;
    if (!readUInt32File(backlightBrightnessPath_, cur)) {
        return -1.0;
    }

    return std::clamp(static_cast<double>(cur) / static_cast<double>(maxBrightness_), 0.01, MAX_BRIGHTNESS);
}

double AutoBrightness::luxToBrightness(double lux) const {
    const double clamped = std::max(0.0, lux);
    const double norm = std::clamp(std::log1p(clamped) / std::log1p(MAX_LUX_REF), 0.0, 1.0);
    return MIN_AUTO_BRIGHTNESS + (MAX_BRIGHTNESS - MIN_AUTO_BRIGHTNESS) * norm;
}

void AutoBrightness::pollSensor() {
    if (!available_ || !enabled_ || paused_) {
        return;
    }

    // Detect external backlight changes (e.g., Settings slider in separate process, brightnessctl, or idle dim)
    if (hasWrittenRaw_ && !animTimer_.isActive()) {
        const double actual = readCurrentBrightness();
        if (actual >= 0.0) {
            const double expected = static_cast<double>(lastWrittenRaw_) / static_cast<double>(maxBrightness_);
            if (std::abs(actual - expected) > EXTERNAL_CHANGE_TOLERANCE) {
                bias_ = hasLuxSample_ ? std::clamp(actual - lastBaseTarget_, -0.9, 0.9) : 0.0;
                currentBrightness_ = actual;
                targetBrightness_ = actual;
                lastWrittenRaw_ = static_cast<uint32_t>(
                    std::clamp<long>(std::lround(actual * maxBrightness_), 1L, static_cast<long>(maxBrightness_)));
                emit currentBrightnessChanged();
            }
        }
    }

    double lux = 0.0;
    if (!readLux(lux)) {
        return;
    }

    if (!hasLuxSample_) {
        smoothedLux_ = lux;
        hasLuxSample_ = true;
    } else {
        smoothedLux_ = EMA_ALPHA * lux + (1.0 - EMA_ALPHA) * smoothedLux_;
    }
    emit currentLuxChanged();

    lastBaseTarget_ = luxToBrightness(smoothedLux_);
    const double desired = std::clamp(lastBaseTarget_ + bias_, 0.01, MAX_BRIGHTNESS);
    const double reference = animTimer_.isActive() ? animTarget_ : currentBrightness_;

    if (std::abs(desired - reference) < HYSTERESIS_THRESHOLD) {
        return;
    }

    animStart_ = currentBrightness_;
    animTarget_ = desired;
    targetBrightness_ = desired;
    animElapsed_.restart();
    animTimer_.start();
}

void AutoBrightness::stepAnimation() {
    const double t = std::clamp(static_cast<double>(animElapsed_.elapsed()) / ANIM_DURATION_MS, 0.0, 1.0);
    // Cubic ease-out for smooth, natural brightness transitions
    const double eased = 1.0 - std::pow(1.0 - t, 3.0);
    const double level = animStart_ + (animTarget_ - animStart_) * eased;

    writeBacklight(level);

    currentBrightness_ = level;
    emit currentBrightnessChanged();

    const int pct = static_cast<int>(std::lround(level * 100.0));
    if (pct != lastEmittedPercent_ || t >= 1.0) {
        lastEmittedPercent_ = pct;
        emit brightnessApplied(level);
    }

    if (t >= 1.0) {
        animTimer_.stop();
    }
}

bool AutoBrightness::writeBacklight(double level) {
    if (backlightName_.empty() || maxBrightness_ == 0) {
        return false;
    }

    const uint32_t raw = static_cast<uint32_t>(
        std::clamp<long>(std::lround(level * maxBrightness_), 1L, static_cast<long>(maxBrightness_)));

    if (hasWrittenRaw_ && raw == lastWrittenRaw_) {
        return true;
    }

    try {
        if (!systemBus_) {
            systemBus_ = sdbus::createSystemBusConnection();
        }
        if (!logindProxy_) {
            logindProxy_ = sdbus::createProxy(*systemBus_,
                                              sdbus::ServiceName{"org.freedesktop.login1"},
                                              sdbus::ObjectPath{"/org/freedesktop/login1/session/auto"});
        }

        logindProxy_->callMethod("SetBrightness")
            .onInterface("org.freedesktop.login1.Session")
            .withArguments(std::string("backlight"), backlightName_, raw);

        lastWrittenRaw_ = raw;
        hasWrittenRaw_ = true;
        warnedWriteFailure_ = false;
        return true;
    } catch (const sdbus::Error& e) {
        logindProxy_.reset();
        systemBus_.reset();

        // Fallback to direct sysfs write when user has write permission (e.g. video group)
        QFile file(backlightBrightnessPath_);
        if (file.open(QIODevice::WriteOnly | QIODevice::Text)) {
            const QByteArray payload = QByteArray::number(static_cast<qulonglong>(raw));
            const qint64 written = file.write(payload);
            file.close();
            if (written == payload.size()) {
                lastWrittenRaw_ = raw;
                hasWrittenRaw_ = true;
                warnedWriteFailure_ = false;
                return true;
            }
        }

        if (!warnedWriteFailure_) {
            warnedWriteFailure_ = true;
            qWarning() << "[AutoBrightness] Failed to set backlight brightness:" << e.getMessage().c_str();
        }
        return false;
    }
}

} // namespace SleexCore
