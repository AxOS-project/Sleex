#pragma once

#include <QElapsedTimer>
#include <QObject>
#include <QString>
#include <QTimer>
#include <qqmlintegration.h>

#include <cstdint>
#include <memory>
#include <string>

#include <sdbus-c++/sdbus-c++.h>

namespace SleexCore {

class AutoBrightness : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(double currentLux READ currentLux NOTIFY currentLuxChanged)
    Q_PROPERTY(double currentBrightness READ currentBrightness NOTIFY currentBrightnessChanged)

public:
    explicit AutoBrightness(QObject* parent = nullptr);
    ~AutoBrightness() override;

    AutoBrightness(const AutoBrightness&) = delete;
    AutoBrightness& operator=(const AutoBrightness&) = delete;
    AutoBrightness(AutoBrightness&&) = delete;
    AutoBrightness& operator=(AutoBrightness&&) = delete;

    bool available() const { return available_; }
    bool enabled() const { return enabled_; }
    void setEnabled(bool enabled);

    bool paused() const { return paused_; }
    void setPaused(bool paused);

    double currentLux() const { return smoothedLux_; }
    double currentBrightness() const { return currentBrightness_; }

    Q_INVOKABLE void notifyManualBrightness(double level);
    Q_INVOKABLE void resetBias();

signals:
    void enabledChanged();
    void pausedChanged();
    void currentLuxChanged();
    void currentBrightnessChanged();
    void brightnessApplied(double level);

private:
    void discoverSensor();
    void discoverBacklight();

    bool readLux(double& outLux) const;
    double readCurrentBrightness() const;
    bool writeBacklight(double level);
    double luxToBrightness(double lux) const;

    void pollSensor();
    void stepAnimation();

    bool available_{false};
    bool enabled_{false};
    bool paused_{false};

    // Sensor sysfs state
    QString sensorValuePath_;
    double sensorScale_{1.0};
    double sensorOffset_{0.0};

    // Backlight sysfs / logind state
    std::string backlightName_;
    QString backlightBrightnessPath_;
    uint32_t maxBrightness_{0};

    // Filtering and adaptive curve state
    bool hasLuxSample_{false};
    double smoothedLux_{0.0};
    double lastBaseTarget_{0.5};
    double bias_{0.0};

    double currentBrightness_{0.5};
    double targetBrightness_{0.5};

    bool hasWrittenRaw_{false};
    uint32_t lastWrittenRaw_{0};
    int lastEmittedPercent_{-1};
    bool warnedWriteFailure_{false};

    // Transition animation state
    QTimer pollTimer_;
    QTimer animTimer_;
    QElapsedTimer animElapsed_;
    double animStart_{0.5};
    double animTarget_{0.5};

    // Lazy D-Bus proxy for systemd-logind SetBrightness
    std::unique_ptr<sdbus::IConnection> systemBus_;
    std::unique_ptr<sdbus::IProxy> logindProxy_;
};

} // namespace SleexCore
