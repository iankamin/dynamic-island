#pragma once

#include <QDateTime>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <functional>
#include <optional>
#include <qqmlintegration.h>
#include <utility>

class SystemStatus : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    // Percent of all the laptop's batteries together, weighed by how much each one holds; -1 without any.
    Q_PROPERTY(int battery MEMBER m_battery NOTIFY changed)
    Q_PROPERTY(bool charging MEMBER m_charging NOTIFY changed)
    // The batteries' status together ("Charging", "Discharging", "Full", "Not charging"), and the
    // minutes until all are full or empty at the current draw; -1 when it can't be told.
    Q_PROPERTY(QString batteryState MEMBER m_batteryState NOTIFY changed)
    Q_PROPERTY(int batteryMinutes MEMBER m_batteryMinutes NOTIFY changed)
    // Each battery on its own, in order: {percent, state, minutes}.
    Q_PROPERTY(QVariantList batteries MEMBER m_batteries NOTIFY changed)
    Q_PROPERTY(int volume MEMBER m_volume NOTIFY changed)
    Q_PROPERTY(bool muted MEMBER m_muted NOTIFY changed)
    Q_PROPERTY(bool wifi MEMBER m_wifi NOTIFY changed)
    Q_PROPERTY(bool bluetooth MEMBER m_bluetooth NOTIFY changed)
    Q_PROPERTY(bool dnd MEMBER m_dnd NOTIFY changed)
    // The island hosts notifications: do not disturb is then KDE's own setting, not a hold on Plasma.
    Q_PROPERTY(bool hosting READ hosting WRITE setHosting NOTIFY changed)
    // Whether it's on, which the host works out for itself.
    Q_PROPERTY(bool hostSilent READ hostSilent WRITE setHostSilent NOTIFY changed)
    Q_PROPERTY(bool keepAwake MEMBER m_keepAwake NOTIFY changed)
    Q_PROPERTY(bool editMode MEMBER m_editMode NOTIFY changed)
    // No keyboard or pointer input for a minute; the idle animation pauses.
    Q_PROPERTY(bool userIdle MEMBER m_userIdle NOTIFY changed)

public:
    // One battery's sysfs readings. now and full are µWh and rate is µW; a battery that only
    // reports charge is converted with its voltage, so batteries can be added up.
    struct Battery {
        int percent = 0;
        QString status;
        qint64 now = 0;
        qint64 full = 0;
        qint64 rate = 0;
    };
    struct BatteryTotal {
        int percent = -1;
        QString status;
        int minutes = -1;
    };

    explicit SystemStatus(QObject *parent = nullptr);
    ~SystemStatus() override;

    static std::optional<std::pair<int, bool>> parseWpctlVolume(const QString &output);
    static bool parseNmcliRadio(const QString &output);
    static bool parseBluetoothPowered(const QString &output);
    static std::pair<int, bool> parseBattery(const QString &capacity, const QString &status);
    // Minutes to full (charging) or to empty (discharging) from sysfs readings: energy in µWh and
    // power in µW, or charge in µAh and current in µA. -1 when idle, full or unknown.
    static int minutesLeft(const QString &status, qint64 now, qint64 full, qint64 rate);
    // The batteries that power the computer, by name. Leaves out those of mice and other devices
    // (scope "Device") and empty bays.
    static QList<Battery> readBatteries(const QString &powerSupplyDir);
    // All batteries as one. Laptops with two often use or charge one at a time, so the time
    // counts the energy in every battery against the draw of those in use.
    static BatteryTotal combine(const QList<Battery> &batteries);
    // Plugged in: any charger (Mains or USB power supply) online. supplies: {type, online} for
    // each power supply. Without any charger listed, the battery's status decides.
    static bool pluggedIn(const QList<std::pair<QString, bool>> &supplies, const QString &batteryStatus);
    // Whether a UPower property change is about the charger or charging, not routine readings.
    static bool isChargerChange(const QVariantMap &changed);
    static bool dndUntilActive(const QString &until, const QDateTime &now);
    // ownDnd: the island's button; trayDnd: Plasma's tray switch; inhibited: holds from apps,
    // including Plasma's own while a full-screen app is active, which ignoreHolds looks past.
    static bool silenced(bool ownDnd, bool trayDnd, bool inhibited, bool ignoreHolds);

    bool hosting() const { return m_hosting; }
    void setHosting(bool on);
    bool hostSilent() const { return m_hostSilent; }
    void setHostSilent(bool on);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshBattery() { readBattery(); }
    // Plasma announces no change to its edit mode, so it has to be asked.
    Q_INVOKABLE void refreshEditMode();
    // Reads do-not-disturb now; notifications arrive between panel opens. Over a full-screen app
    // pass ignoreHolds: Plasma then holds every notification, and the island filters its own.
    Q_INVOKABLE bool dndActive(bool ignoreHolds = false)
    {
        readDnd();
        return m_hosting ? m_hostSilent : silenced(m_dndCookie, m_trayDnd, m_inhibited, ignoreHolds);
    }
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void changeVolume(int deltaPercent);
    Q_INVOKABLE void setWifi(bool on);
    Q_INVOKABLE void setBluetooth(bool on);
    // minutes: how long to turn it on for, or 0 until it's turned off. Only while hosting.
    Q_INVOKABLE void setDnd(bool on, int minutes = 0);
    Q_INVOKABLE void setKeepAwake(bool on);
    Q_INVOKABLE void screenshot();
    Q_INVOKABLE void lock();
    // KWin's picker: the next click anywhere on screen; Escape cancels and nothing is sent.
    Q_INVOKABLE void pickColor();

Q_SIGNALS:
    void changed();
    void aboutToScreenshot();
    void brightnessChanged(int percent);
    void colorPicked(const QString &hex);
    // While hosting, setDnd() only asks: the host sets it with KDE's library, which saves it its own way.
    void dndRequested(bool on, int minutes);

private Q_SLOTS:
    // UPower saw a charger or battery change: read the battery now.
    void onPowerChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated);
    void onBrightnessChanged(const QString &display, int value, const QString &sourceClient, const QString &sourceContext);

private:
    void run(const QString &program, const QStringList &args, std::function<void(const QString &)> done = {});
    void readBattery();
    void readDnd();
    void readKeepAwake();

    int m_battery = -1;
    bool m_charging = false;
    QString m_batteryState;
    int m_batteryMinutes = -1;
    QVariantList m_batteries;
    int m_volume = 0;
    bool m_muted = false;
    bool m_wifi = false;
    bool m_bluetooth = false;
    bool m_hosting = false;
    bool m_hostSilent = false;
    bool m_dnd = false;
    bool m_trayDnd = false;
    bool m_inhibited = false;
    bool m_keepAwake = false;
    bool m_editMode = false;
    bool m_userIdle = false;
    uint m_dndCookie = 0;
    uint m_awakeCookie = 0;
};
