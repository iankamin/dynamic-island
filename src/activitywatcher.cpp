#include "activitywatcher.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <memory>

namespace
{
const QString kService = QStringLiteral("org.kde.ActivityManager");
const QString kPath = QStringLiteral("/ActivityManager/Activities");
const QString kIface = QStringLiteral("org.kde.ActivityManager.Activities");
}

ActivityWatcher::ActivityWatcher(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kIface, QStringLiteral("CurrentActivityChanged"), this, SLOT(load(QString)));
    bus.connect(kService, kPath, kIface, QStringLiteral("ActivityNameChanged"), this, SLOT(refresh()));
    bus.connect(kService, kPath, kIface, QStringLiteral("ActivityIconChanged"), this, SLOT(refresh()));
    bus.connect(kService, kPath, kIface, QStringLiteral("ActivityAdded"), this, SLOT(loadNames()));
    bus.connect(kService, kPath, kIface, QStringLiteral("ActivityRemoved"), this, SLOT(loadNames()));
    // At login the island can be up before the activity manager.
    auto *service = new QDBusServiceWatcher(kService, bus, QDBusServiceWatcher::WatchForRegistration, this);
    connect(service, &QDBusServiceWatcher::serviceRegistered, this, &ActivityWatcher::refresh);
}

void ActivityWatcher::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on) {
        refresh();
    } else {
        ++m_serial;
        ++m_namesSerial;
        set({});
        setNames({});
    }
    Q_EMIT enabledChanged();
}

void ActivityWatcher::refresh()
{
    if (!m_enabled)
        return;
    ++m_serial;
    ask(QStringLiteral("CurrentActivity"), {}, [this](const QString &id) { load(id); });
    loadNames();
}

void ActivityWatcher::loadNames()
{
    if (!m_enabled)
        return;
    const int serial = ++m_namesSerial;
    auto list = QDBusMessage::createMethodCall(kService, kPath, kIface, QStringLiteral("ListActivities"));
    list.setAutoStartService(false);
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(list), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call, serial] {
        call->deleteLater();
        const QDBusPendingReply<QStringList> ids = *call;
        if (serial != m_namesSerial || !ids.isValid())
            return;
        if (ids.value().isEmpty()) {
            setNames({});
            return;
        }
        // Each name is asked for on its own; they're set together once all have come back.
        auto found = std::make_shared<QStringList>();
        auto left = std::make_shared<int>(int(ids.value().size()));
        for (const QString &id : ids.value()) {
            auto msg = QDBusMessage::createMethodCall(kService, kPath, kIface, QStringLiteral("ActivityName"));
            msg.setArguments({id});
            msg.setAutoStartService(false);
            auto *nameCall = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
            connect(nameCall, &QDBusPendingCallWatcher::finished, this, [this, nameCall, serial, found, left] {
                nameCall->deleteLater();
                const QDBusPendingReply<QString> name = *nameCall;
                if (name.isValid() && !name.value().isEmpty())
                    found->append(name.value());
                if (--*left == 0 && serial == m_namesSerial) {
                    found->sort();
                    setNames(*found);
                }
            });
        }
    });
}

void ActivityWatcher::load(const QString &id)
{
    if (!m_enabled)
        return;
    ++m_serial;
    ask(QStringLiteral("ActivityName"), {id}, [this, id](const QString &name) {
        ask(QStringLiteral("ActivityIcon"), {id}, [this, id, name](const QString &icon) {
            set({{QStringLiteral("id"), id}, {QStringLiteral("name"), name}, {QStringLiteral("icon"), icon}});
        });
    });
}

void ActivityWatcher::ask(const QString &method, const QVariantList &args, std::function<void(const QString &)> done)
{
    auto msg = QDBusMessage::createMethodCall(kService, kPath, kIface, method);
    msg.setArguments(args);
    // Only looks: never starts the activity manager itself.
    msg.setAutoStartService(false);
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call, done, serial = m_serial] {
        call->deleteLater();
        const QDBusPendingReply<QString> reply = *call;
        if (serial == m_serial && reply.isValid())
            done(reply.value());
    });
}

void ActivityWatcher::openSwitcher()
{
    auto msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
                                              QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("toggleActivityManager"));
    msg.setAutoStartService(false);
    QDBusConnection::sessionBus().asyncCall(msg);
}

void ActivityWatcher::setNames(const QStringList &names)
{
    if (names == m_names)
        return;
    m_names = names;
    Q_EMIT namesChanged();
}

void ActivityWatcher::set(const QVariantMap &activity)
{
    if (activity == m_activity)
        return;
    m_activity = activity;
    Q_EMIT activityChanged();
}
