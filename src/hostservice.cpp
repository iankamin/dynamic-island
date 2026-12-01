#include "hostservice.h"
#include "islandversion.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>

namespace
{
const QString kDirect = QStringLiteral("org.freedesktop.Notifications");
const QString kPortal = QStringLiteral("org.freedesktop.impl.portal.desktop.plasmanotify");
}

HostService::HostService(QObject *parent)
    : QObject(parent)
{
    auto *watcher = new QDBusServiceWatcher(this);
    watcher->setConnection(QDBusConnection::sessionBus());
    watcher->setWatchMode(QDBusServiceWatcher::WatchForOwnerChange);
    watcher->addWatchedService(kDirect);
    watcher->addWatchedService(kPortal);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, &HostService::refresh);
    refresh();
}

QString HostService::ownerOf(const QString &name)
{
    const auto bus = QDBusConnection::sessionBus();
    if (!bus.interface())
        return {};
    const QDBusReply<QString> owner = bus.interface()->serviceOwner(name);
    if (!owner.isValid() || owner.value().isEmpty())
        return {};
    if (owner.value() == bus.baseService())
        return QStringLiteral("island");
    const QDBusReply<uint> pid = bus.interface()->servicePid(owner.value());
    QFile comm(QStringLiteral("/proc/%1/comm").arg(pid.isValid() ? pid.value() : 0));
    const bool plasma = comm.open(QIODevice::ReadOnly) && comm.readAll().trimmed() == "plasmashell";
    return plasma ? QStringLiteral("plasma") : QStringLiteral("other");
}

void HostService::refresh()
{
    m_direct = ownerOf(kDirect);
    m_portal = ownerOf(kPortal);
    if (m_direct == QLatin1String("island") && m_portal == QLatin1String("island"))
        m_hadBoth = true;
    Q_EMIT changed();
}

QString HostService::stateFor(bool wanted, bool hadBoth, const QString &direct, const QString &portal)
{
    const QString island = QStringLiteral("island");
    if (!wanted)
        return QStringLiteral("off");
    if (direct == island && portal == island)
        return QStringLiteral("active");
    if (hadBoth)
        return QStringLiteral("lost");
    return direct.isEmpty() && portal.isEmpty() ? QStringLiteral("ready") : QStringLiteral("waiting");
}

QString HostService::state() const
{
    return stateFor(m_wanted, m_hadBoth, m_direct, m_portal);
}

void HostService::setWanted(bool on)
{
    if (on == m_wanted)
        return;
    m_wanted = on;
    refresh();
}

void HostService::release()
{
    auto bus = QDBusConnection::sessionBus();
    for (const QString &name : {kDirect, kPortal}) {
        if (ownerOf(name) == QLatin1String("island"))
            bus.unregisterService(name);
    }
    refresh();
}

bool HostService::openSwitch(bool toIsland)
{
    const QString script = QStringLiteral(ISLAND_SOURCE_DIR "/data/host-switch.sh");
    if (!QFile::exists(script) || QStandardPaths::findExecutable(QStringLiteral("konsole")).isEmpty())
        return false;
    return QProcess::startDetached(QStringLiteral("systemd-run"),
                                   {QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet"), QStringLiteral("konsole"),
                                    QStringLiteral("--separate"), QStringLiteral("--hold"), QStringLiteral("-e"), QStringLiteral("bash"), script,
                                    toIsland ? QStringLiteral("enable") : QStringLiteral("disable"), QStringLiteral(ISLAND_BINARY)});
}

QStringList HostService::kdeSettingsArguments(const QString &desktopEntry, const QString &service, const QString &event)
{
    static const QRegularExpression plain(QStringLiteral("^[A-Za-z0-9_@+][A-Za-z0-9_@+.:-]*$"));
    QStringList page;
    const auto add = [&page](const QString &option, const QString &value) {
        if (plain.match(value).hasMatch())
            page << option << value;
    };
    add(QStringLiteral("--desktop-entry"), desktopEntry);
    add(QStringLiteral("--notifyrc"), service);
    add(QStringLiteral("--event-id"), event);
    QStringList arguments{QStringLiteral("kcm_notifications")};
    if (!page.isEmpty())
        arguments << QStringLiteral("--args") << page.join(QLatin1Char(' '));
    return arguments;
}

void HostService::openKdeSettings(const QString &desktopEntry, const QString &service, const QString &event)
{
    QProcess::startDetached(QStringLiteral("systemd-run"),
                            QStringList{QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet"), QStringLiteral("systemsettings")}
                                + kdeSettingsArguments(desktopEntry, service, event));
}
