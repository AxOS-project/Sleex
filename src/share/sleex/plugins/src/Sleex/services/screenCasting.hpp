#pragma once

#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

namespace sleex::services {

// Owns only daemon instances launched by this process. Existing user sessions
// are reused but never terminated as a side effect of opening Display settings.
class ScreenCasting : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(QVariantList displays READ displays NOTIFY displaysChanged)
    Q_PROPERTY(QString activeName READ activeName NOTIFY sessionChanged)
    Q_PROPERTY(bool stopping READ stopping NOTIFY sessionChanged)
    Q_PROPERTY(bool streaming READ streaming NOTIFY sessionChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)

public:
    explicit ScreenCasting(QObject *parent = nullptr);
    ~ScreenCasting() override;

    bool available() const { return m_available; }
    QVariantList displays() const { return m_displays; }
    QString activeName() const { return m_activeName; }
    bool stopping() const { return m_stopping; }
    bool streaming() const { return m_streaming; }
    bool scanning() const { return m_scanning; }
    QString error() const { return m_error; }

    // Discovery runs only while the settings page needs it. An active cast is
    // allowed to outlive the page and remains manageable when settings reopens.
    Q_INVOKABLE void setBrowsing(bool browsing);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void startCast(const QString &uuid, const QString &name);
    Q_INVOKABLE void stopCast();

Q_SIGNALS:
    void displaysChanged();
    void sessionChanged();
    void scanningChanged();
    void errorChanged();

private Q_SLOTS:
    void readDisplays();

private:
    void startDaemon();
    void stopDaemon();
    void startScan();
    void finishScan();
    void pollUnit();
    void onPolled();
    void endSession(const QString &error);
    void stopIdleDaemon();
    void clearDisplays();
    void setScanning(bool scanning);
    void setError(const QString &error);
    void stopActiveUnit();

    bool m_available = false;
    bool m_browsing = false;
    bool m_ownsDaemon = false;
    bool m_stoppingDaemon = false;
    bool m_restartAfterStop = false;
    bool m_stopping = false;
    bool m_starting = false;
    bool m_cancelStart = false;
    bool m_streaming = false;
    bool m_scanning = false;
    bool m_readPending = false;
    bool m_readAgain = false;
    int m_stopPolls = 0;
    int m_generation = 0;
    int m_sessionGeneration = 0;
    int m_daemonStopGeneration = 0;
    QVariantList m_displays;
    QString m_activeName;
    QString m_activeUuid;
    QString m_unit;
    QString m_polledUnit;
    QString m_error;
    QProcess m_daemon;
    QProcess m_poll;
    QTimer m_pollTimer;
    QTimer m_scanTimer;
};

} // namespace sleex::services
