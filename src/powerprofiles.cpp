#include "powerprofiles.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>

namespace
{
const QString kService = QStringLiteral("org.kde.Solid.PowerManagement");
const QString kPath = QStringLiteral("/org/kde/Solid/PowerManagement/Actions/PowerProfile");
const QString kIface = QStringLiteral("org.kde.Solid.PowerManagement.Actions.PowerProfile");

QDBusPendingCall ask(const QString &method, const QVariantList &args = {})
{
    auto msg = QDBusMessage::createMethodCall(kService, kPath, kIface, method);
    msg.setArguments(args);
    msg.setAutoStartService(false);
    return QDBusConnection::sessionBus().asyncCall(msg, 5000);
}
}

PowerProfiles::PowerProfiles(QObject *parent)
    : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kIface, QStringLiteral("currentProfileChanged"), this, SLOT(setProfile(QString)));
    bus.connect(kService, kPath, kIface, QStringLiteral("profileChoicesChanged"), this, SLOT(setChoices(QStringList)));
    // At login the island can be up before Plasma's power service.
    auto *service = new QDBusServiceWatcher(kService, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(service, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &owner) {
        if (!owner.isEmpty()) {
            refresh();
        } else {
            setChoices({});
            setProfile({});
        }
    });
    refresh();
}

QString PowerProfiles::next(const QStringList &choices, const QString &current)
{
    if (choices.isEmpty() || choices == QStringList{current})
        return {};
    return choices.at((choices.indexOf(current) + 1) % choices.size());
}

void PowerProfiles::refresh()
{
    auto *choices = new QDBusPendingCallWatcher(ask(QStringLiteral("profileChoices")), this);
    connect(choices, &QDBusPendingCallWatcher::finished, this, [this, choices] {
        choices->deleteLater();
        const QDBusPendingReply<QStringList> reply = *choices;
        if (reply.isValid())
            setChoices(reply.value());
    });
    auto *current = new QDBusPendingCallWatcher(ask(QStringLiteral("currentProfile")), this);
    connect(current, &QDBusPendingCallWatcher::finished, this, [this, current] {
        current->deleteLater();
        const QDBusPendingReply<QString> reply = *current;
        if (reply.isValid())
            setProfile(reply.value());
    });
}

void PowerProfiles::cycle()
{
    const QString target = next(m_choices, m_profile);
    if (target.isEmpty())
        return;
    // Shown at once, so quick clicks keep moving on; Plasma's own answer corrects it if it's refused.
    setProfile(target);
    auto *call = new QDBusPendingCallWatcher(ask(QStringLiteral("setProfile"), {target}), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call] {
        call->deleteLater();
        if (call->isError()) {
            refresh();
            Q_EMIT failed();
        }
    });
}

void PowerProfiles::setProfile(const QString &profile)
{
    if (profile == m_profile)
        return;
    m_profile = profile;
    Q_EMIT changed();
}

void PowerProfiles::setChoices(const QStringList &choices)
{
    if (choices == m_choices)
        return;
    m_choices = choices;
    Q_EMIT changed();
}
