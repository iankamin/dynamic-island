#include "activitywatcher.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>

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
        set({});
    }
    Q_EMIT enabledChanged();
}

void ActivityWatcher::refresh()
{
    if (!m_enabled)
        return;
    ++m_serial;
    ask(QStringLiteral("CurrentActivity"), {}, [this](const QString &id) { load(id); });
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

void ActivityWatcher::set(const QVariantMap &activity)
{
    if (activity == m_activity)
        return;
    m_activity = activity;
    Q_EMIT activityChanged();
}
