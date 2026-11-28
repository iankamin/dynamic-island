#include "desktopwatcher.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QVariantMap>
#include <algorithm>

namespace
{
const QString kService = QStringLiteral("org.kde.KWin");
const QString kPath = QStringLiteral("/VirtualDesktopManager");
const QString kIface = QStringLiteral("org.kde.KWin.VirtualDesktopManager");
const QString kProps = QStringLiteral("org.freedesktop.DBus.Properties");
}

QDBusArgument &operator<<(QDBusArgument &arg, const DesktopRow &row)
{
    arg.beginStructure();
    arg << row.position << row.id << row.name;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, DesktopRow &row)
{
    arg.beginStructure();
    arg >> row.position >> row.id >> row.name;
    arg.endStructure();
    return arg;
}

DesktopWatcher::DesktopWatcher(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<DesktopRow>();
    qDBusRegisterMetaType<DesktopRows>();

    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kIface, QStringLiteral("currentChanged"), this, SLOT(onCurrentChanged(QString)));
    // Added, removed, renamed or moved: the whole list is read again.
    for (const QString &signal : {QStringLiteral("desktopCreated"), QStringLiteral("desktopRemoved"), QStringLiteral("desktopDataChanged")})
        bus.connect(kService, kPath, kIface, signal, this, SLOT(refresh()));
    auto *service = new QDBusServiceWatcher(kService, bus, QDBusServiceWatcher::WatchForRegistration, this);
    connect(service, &QDBusServiceWatcher::serviceRegistered, this, &DesktopWatcher::refresh);
}

void DesktopWatcher::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on) {
        refresh();
    } else {
        m_rows.clear();
        m_current.clear();
        update();
    }
    Q_EMIT enabledChanged();
}

void DesktopWatcher::refresh()
{
    if (!m_enabled)
        return;
    auto get = QDBusMessage::createMethodCall(kService, kPath, kProps, QStringLiteral("GetAll"));
    get << kIface;
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(get), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call] {
        call->deleteLater();
        const QDBusPendingReply<QVariantMap> reply = *call;
        if (!m_enabled || !reply.isValid())
            return;
        const QVariantMap props = reply.value();
        m_rows = qdbus_cast<DesktopRows>(props.value(QStringLiteral("desktops")));
        m_current = props.value(QStringLiteral("current")).toString();
        update();
    });
}

void DesktopWatcher::onCurrentChanged(const QString &id)
{
    if (!m_enabled)
        return;
    m_current = id;
    update();
}

void DesktopWatcher::update()
{
    const QVariantList list = describe(m_rows, m_current);
    if (list == m_desktops)
        return;
    m_desktops = list;
    Q_EMIT desktopsChanged();
}

QVariantList DesktopWatcher::describe(DesktopRows rows, const QString &current)
{
    std::stable_sort(rows.begin(), rows.end(), [](const DesktopRow &a, const DesktopRow &b) {
        return a.position < b.position;
    });
    QVariantList out;
    for (const DesktopRow &row : std::as_const(rows)) {
        out.append(QVariantMap{
            {QStringLiteral("id"), row.id},
            {QStringLiteral("number"), int(out.size()) + 1},
            {QStringLiteral("name"), row.name},
            {QStringLiteral("current"), row.id == current},
        });
    }
    return out;
}

void DesktopWatcher::switchTo(const QString &id)
{
    const bool known = std::any_of(m_rows.cbegin(), m_rows.cend(), [&id](const DesktopRow &row) {
        return row.id == id;
    });
    if (!known || id == m_current)
        return;
    auto set = QDBusMessage::createMethodCall(kService, kPath, kProps, QStringLiteral("Set"));
    set << kIface << QStringLiteral("current") << QVariant::fromValue(QDBusVariant(id));
    QDBusConnection::sessionBus().asyncCall(set);
}
