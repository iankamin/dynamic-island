#include "bluetoothwatcher.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>

namespace
{
const QString kBluez = QStringLiteral("org.bluez");
const QString kProps = QStringLiteral("org.freedesktop.DBus.Properties");
}

BluetoothWatcher::BluetoothWatcher(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<BluezInterfaces>();
    qDBusRegisterMetaType<BluezObjects>();
    // An empty path matches every device.
    QDBusConnection::systemBus().connect(kBluez, QString(), kProps, QStringLiteral("PropertiesChanged"), this,
                                         SLOT(onPropertiesChanged(QString, QVariantMap, QStringList, QDBusMessage)));
    // Devices paired, removed, or their battery interface coming and going.
    const QString om = QStringLiteral("org.freedesktop.DBus.ObjectManager");
    QDBusConnection::systemBus().connect(kBluez, QStringLiteral("/"), om, QStringLiteral("InterfacesAdded"), this, SLOT(onObjectsChanged()));
    QDBusConnection::systemBus().connect(kBluez, QStringLiteral("/"), om, QStringLiteral("InterfacesRemoved"), this, SLOT(onObjectsChanged()));
    refresh();
}

void BluetoothWatcher::onObjectsChanged()
{
    refresh();
}

void BluetoothWatcher::refresh()
{
    auto msg = QDBusMessage::createMethodCall(kBluez, QStringLiteral("/"), QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("GetManagedObjects"));
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call] {
        call->deleteLater();
        const QDBusPendingReply<BluezObjects> reply = *call;
        const QVariantList list = reply.isValid() ? connectedDevices(reply.value()) : QVariantList();
        const QVariantList paired = reply.isValid() ? pairedDevices(reply.value()) : QVariantList();
        if (list != m_devices || paired != m_paired) {
            m_devices = list;
            m_paired = paired;
            Q_EMIT devicesChanged();
        }
    });
}

namespace
{
// BlueZ's devices for which keep(Device1's properties) holds, described, with their paths, by name.
template<typename Keep>
QVariantList devicesWhere(const BluezObjects &objects, Keep keep, bool withBattery)
{
    QList<QVariantMap> found;
    for (auto it = objects.cbegin(); it != objects.cend(); ++it) {
        const QVariantMap device = it.value().value(QStringLiteral("org.bluez.Device1"));
        if (device.isEmpty() || !keep(device))
            continue;
        QVariantMap d = BluetoothWatcher::describe(device, it.value().value(QStringLiteral("org.bluez.Battery1")), true);
        d.remove(QStringLiteral("connected"));
        if (!withBattery)
            d.remove(QStringLiteral("battery"));
        d.insert(QStringLiteral("path"), it.key().path());
        found.append(d);
    }
    std::sort(found.begin(), found.end(), [](const QVariantMap &a, const QVariantMap &b) {
        return a.value(QStringLiteral("name")).toString().localeAwareCompare(b.value(QStringLiteral("name")).toString()) < 0;
    });
    QVariantList out;
    for (const QVariantMap &d : found)
        out.append(d);
    return out;
}
}

QVariantList BluetoothWatcher::connectedDevices(const BluezObjects &objects)
{
    return devicesWhere(objects, [](const QVariantMap &d) { return d.value(QStringLiteral("Connected")).toBool(); }, true);
}

QVariantList BluetoothWatcher::pairedDevices(const BluezObjects &objects)
{
    return devicesWhere(objects, [](const QVariantMap &d) {
        return d.value(QStringLiteral("Paired")).toBool() && !d.value(QStringLiteral("Connected")).toBool();
    }, false);
}

void BluetoothWatcher::connectDevice(const QString &path)
{
    if (path.isEmpty() || m_connecting.contains(path))
        return;
    QString name;
    for (const QVariant &d : std::as_const(m_paired))
        if (d.toMap().value(QStringLiteral("path")).toString() == path)
            name = d.toMap().value(QStringLiteral("name")).toString();
    m_connecting.append(path);
    Q_EMIT connectingChanged();
    auto msg = QDBusMessage::createMethodCall(kBluez, path, QStringLiteral("org.bluez.Device1"), QStringLiteral("Connect"));
    // Some take a while to answer.
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 30000), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call, path, name] {
        call->deleteLater();
        const bool ok = !call->isError();
        m_connecting.removeAll(path);
        Q_EMIT connectingChanged();
        refresh();
        if (!ok)
            Q_EMIT connectFailed(name);
    });
}

bool BluetoothWatcher::pairDevice()
{
    if (!QStandardPaths::findExecutable(QStringLiteral("bluedevil-wizard")).isEmpty())
        return QProcess::startDetached(QStringLiteral("bluedevil-wizard"), {});
    return QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_bluetooth")});
}

void BluetoothWatcher::onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &, const QDBusMessage &message)
{
    if (interface == QLatin1String("org.bluez.Battery1")) {
        refresh();
        return;
    }
    if (interface != QLatin1String("org.bluez.Device1"))
        return;
    // Paired, unpaired or renamed: only the lists change.
    if (!changed.contains(QStringLiteral("Connected"))) {
        if (changed.contains(QStringLiteral("Paired")) || changed.contains(QStringLiteral("Alias")))
            refresh();
        return;
    }
    // The list follows connections; the battery arrives a moment later and refreshes again.
    refresh();
    QTimer::singleShot(3000, this, &BluetoothWatcher::refresh);
    const bool connected = changed.value(QStringLiteral("Connected")).toBool();
    const QString path = message.path();
    // Battery1 shows up a moment after the connection, so give it time.
    QTimer::singleShot(connected ? 2500 : 0, this, [this, path, connected] { report(path, connected); });
}

void BluetoothWatcher::report(const QString &path, bool connected)
{
    // By value: the battery lookup runs after this call (and the timer that made it) is gone.
    auto getAll = [path](const QString &iface) {
        auto msg = QDBusMessage::createMethodCall(kBluez, path, kProps, QStringLiteral("GetAll"));
        msg << iface;
        return QDBusConnection::systemBus().asyncCall(msg);
    };
    auto *device = new QDBusPendingCallWatcher(getAll(QStringLiteral("org.bluez.Device1")), this);
    connect(device, &QDBusPendingCallWatcher::finished, this, [=, this] {
        device->deleteLater();
        const QVariantMap props = QDBusPendingReply<QVariantMap>(*device).value();
        auto *battery = new QDBusPendingCallWatcher(getAll(QStringLiteral("org.bluez.Battery1")), this);
        connect(battery, &QDBusPendingCallWatcher::finished, this, [=, this] {
            battery->deleteLater();
            Q_EMIT deviceChanged(describe(props, QDBusPendingReply<QVariantMap>(*battery).value(), connected));
        });
    });
}

QVariantMap BluetoothWatcher::describe(const QVariantMap &device, const QVariantMap &battery, bool connected)
{
    const QString alias = device.value(QStringLiteral("Alias")).toString();
    return {
        {QStringLiteral("name"), alias.isEmpty() ? device.value(QStringLiteral("Name")).toString() : alias},
        {QStringLiteral("icon"), device.value(QStringLiteral("Icon"), QStringLiteral("bluetooth")).toString()},
        {QStringLiteral("connected"), connected},
        {QStringLiteral("battery"), battery.contains(QStringLiteral("Percentage")) ? battery.value(QStringLiteral("Percentage")).toInt() : -1},
    };
}
