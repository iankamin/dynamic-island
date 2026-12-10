#pragma once

#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QMap>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <qqmlintegration.h>

// BlueZ's GetManagedObjects reply: object path -> interface -> properties.
using BluezInterfaces = QMap<QString, QVariantMap>;
using BluezObjects = QMap<QDBusObjectPath, BluezInterfaces>;

// Reports BlueZ devices connecting and disconnecting, with their battery when they share it,
// and keeps the list of connected devices for the panel and the idle pill.
class BluetoothWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Connected devices: [{path, name, icon, battery (-1 when unknown)}], by name.
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    // Paired devices that aren't connected: [{path, name, icon}], by name.
    Q_PROPERTY(QVariantList paired READ paired NOTIFY devicesChanged)
    // The paths of those connectDevice() is connecting.
    Q_PROPERTY(QStringList connecting READ connecting NOTIFY connectingChanged)

public:
    explicit BluetoothWatcher(QObject *parent = nullptr);

    // {name, icon, connected, battery (-1 when unknown)} from org.bluez.Device1 and Battery1 properties.
    static QVariantMap describe(const QVariantMap &device, const QVariantMap &battery, bool connected);
    // The connected devices among BlueZ's objects.
    static QVariantList connectedDevices(const BluezObjects &objects);
    // The paired ones that aren't connected.
    static QVariantList pairedDevices(const BluezObjects &objects);

    QVariantList devices() const { return m_devices; }
    QVariantList paired() const { return m_paired; }
    QStringList connecting() const { return m_connecting; }
    Q_INVOKABLE void refresh();
    // Connects a paired device, by its path.
    Q_INVOKABLE void connectDevice(const QString &path);
    // Opens KDE's wizard for pairing a new device, or its Bluetooth settings without it.
    Q_INVOKABLE bool pairDevice();

Q_SIGNALS:
    void deviceChanged(const QVariantMap &device);
    void devicesChanged();
    void connectingChanged();
    // A connectDevice() that didn't work.
    void connectFailed(const QString &name);

private Q_SLOTS:
    void onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated, const QDBusMessage &message);

    void onObjectsChanged();

private:
    void report(const QString &path, bool connected);
    QVariantList m_devices;
    QVariantList m_paired;
    QStringList m_connecting;
};
