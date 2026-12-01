#include "appnotifysettings.h"

#include <KConfig>
#include <KConfigGroup>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>
#include <memory>

namespace
{
const QString APPLICATIONS = QStringLiteral("Applications");
const QString SERVICES = QStringLiteral("Services");
// Every app KDE can't tell apart.
const QString OTHER = QStringLiteral("@other");
// Events that any app can use: turning them off for one would for all of them.
const QString SHARED = QStringLiteral("plasma_workspace");

// The system's events, with the user's changes on top; nothing if there are none by that name. Apps
// choose the name themselves, so it mustn't lead anywhere else.
std::unique_ptr<KConfig> openEvents(const QString &service)
{
    static const QRegularExpression valid(QStringLiteral("^[A-Za-z0-9_@+-][A-Za-z0-9_@+.-]*$"));
    if (!valid.match(service).hasMatch())
        return nullptr;
    const QString file = service + QStringLiteral(".notifyrc");
    for (const QString &dir : {QStringLiteral("knotifications6/"), QStringLiteral("knotifications5/")}) {
        QStringList sources = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, dir + file);
        if (sources.isEmpty())
            continue;
        // The first one found matters most; for KConfig that's the last one added.
        std::reverse(sources.begin(), sources.end());
        auto config = std::make_unique<KConfig>(file, KConfig::NoGlobals);
        config->addConfigSources(sources);
        return config;
    }
    return nullptr;
}

QString eventsEntry(const KConfig &events)
{
    return KConfigGroup(&events, QStringLiteral("Global")).readEntry("DesktopEntry", QString());
}

QStringList eventIds(const KConfig &events)
{
    QStringList ids;
    for (const QString &group : events.groupList()) {
        if (group.startsWith(QStringLiteral("Event/")) && group.count(QLatin1Char('/')) == 1)
            ids << group.mid(6);
    }
    return ids;
}

// The events of an app that doesn't say so in its notifications.
QString serviceFor(const QString &desktopEntry)
{
    const QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, QStringLiteral("knotifications6"), QStandardPaths::LocateDirectory)
        + QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, QStringLiteral("knotifications5"), QStandardPaths::LocateDirectory);
    for (const QString &dir : dirs) {
        for (const QFileInfo &file : QDir(dir).entryInfoList({QStringLiteral("*.notifyrc")}, QDir::Files, QDir::Name)) {
            const KConfig events(file.filePath(), KConfig::SimpleConfig);
            if (eventsEntry(events) == desktopEntry)
                return file.completeBaseName();
        }
    }
    return {};
}

struct Group {
    QString section;
    QString name;
};

// Where the settings for a notification are. KDE goes by its app and its service, so something
// turned off in either one is off. The first is the one that System Settings shows.
struct Source {
    QList<Group> groups;
    std::unique_ptr<KConfig> events;
    QString service;
    bool other = false;
};

Source find(const QString &desktopEntry, const QString &service)
{
    Source source;
    if (service != SHARED || desktopEntry.isEmpty() || desktopEntry == QStringLiteral("org.kde.plasmashell"))
        source.events = openEvents(service);
    const bool named = source.events != nullptr;
    source.service = named ? service : QString();
    if (!named && !desktopEntry.isEmpty()) {
        source.service = serviceFor(desktopEntry);
        source.events = openEvents(source.service);
    }
    const bool ownService = named && eventsEntry(*source.events).isEmpty();
    if (ownService)
        source.groups << Group{SERVICES, service};
    if (!desktopEntry.isEmpty()) {
        source.groups << Group{APPLICATIONS, desktopEntry};
    } else if (!named || eventIds(*source.events).isEmpty()) {
        source.other = source.groups.isEmpty();
        source.groups << Group{APPLICATIONS, OTHER};
    }
    if (named && !ownService)
        source.groups << Group{SERVICES, service};
    return source;
}

struct Option {
    const char *key;
    bool usual;
    // Whether it takes all of the groups to have it on, or any of them.
    bool needsAll;
};

const Option *optionFor(const QString &name)
{
    static const QHash<QString, Option> options{
        {QStringLiteral("popups"), {"ShowPopups", true, true}},
        {QStringLiteral("dnd"), {"ShowPopupsInDndMode", false, false}},
        {QStringLiteral("history"), {"ShowInHistory", true, true}},
        {QStringLiteral("badges"), {"ShowBadges", true, true}},
    };
    const auto it = options.constFind(name);
    return it == options.constEnd() ? nullptr : &*it;
}

// Badges are only for apps that can be told apart.
QList<Group> groupsWith(const Source &source, const QString &option)
{
    if (option != QStringLiteral("badges"))
        return source.groups;
    QList<Group> apps;
    for (const Group &group : source.groups) {
        if (group.section == APPLICATIONS && group.name != OTHER)
            apps << group;
    }
    return apps;
}

KConfigGroup groupIn(KConfig &config, const Group &group)
{
    return config.group(group.section).group(group.name);
}

QStringList actionsIn(const KConfigGroup &event)
{
    QStringList actions = event.readEntry("Action", QString()).split(QLatin1Char('|'), Qt::SkipEmptyParts);
    actions.removeAll(QStringLiteral("None"));
    actions.sort();
    return actions;
}

// What the system has for an event, without the user's changes.
template<typename Read>
auto usual(KConfig &events, Read read)
{
    events.setReadDefaults(true);
    const auto value = read();
    events.setReadDefaults(false);
    return value;
}

// Running apps read their events again when they hear this, as after a change in System Settings.
void saveEvents(KConfig &events, const QString &service)
{
    events.sync();
    auto message = QDBusMessage::createSignal(QStringLiteral("/Config"), QStringLiteral("org.kde.knotification"), QStringLiteral("reparseConfiguration"));
    message << service;
    QDBusConnection::sessionBus().send(message);
}

// The sound theme, then the ones it's based on.
QStringList soundThemes()
{
    const KConfig globals(QStringLiteral("kdeglobals"), KConfig::NoGlobals);
    QStringList next{KConfigGroup(&globals, QStringLiteral("Sounds")).readEntry("Theme", QStringLiteral("ocean"))};
    QStringList themes;
    while (!next.isEmpty()) {
        const QString theme = next.takeFirst();
        if (theme.isEmpty() || theme.contains(QLatin1Char('/')) || theme.startsWith(QLatin1Char('.')) || themes.contains(theme))
            continue;
        themes << theme;
        const QString index = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("sounds/%1/index.theme").arg(theme));
        if (!index.isEmpty()) {
            const KConfig file(index, KConfig::SimpleConfig);
            next << KConfigGroup(&file, QStringLiteral("Sound Theme")).readEntry("Inherits", QStringList());
        }
    }
    if (!themes.contains(QStringLiteral("freedesktop")))
        themes << QStringLiteral("freedesktop");
    return themes;
}
}

QVariantMap AppNotifySettings::load(const QString &desktopEntry, const QString &service) const
{
    const Source source = find(desktopEntry, service);
    KConfig config(QStringLiteral("plasmanotifyrc"), KConfig::NoGlobals);
    QVariantMap out{{QStringLiteral("other"), source.other}, {QStringLiteral("service"), source.service}};

    bool known = source.other || source.events;
    if (!known && !desktopEntry.contains(QLatin1Char('/')))
        known = groupIn(config, {APPLICATIONS, desktopEntry}).exists()
            || !QStandardPaths::locate(QStandardPaths::ApplicationsLocation, desktopEntry + QStringLiteral(".desktop")).isEmpty();
    out.insert(QStringLiteral("known"), known);
    out.insert(QStringLiteral("hasBadges"), !groupsWith(source, QStringLiteral("badges")).isEmpty());
    for (const char *name : {"popups", "dnd", "history", "badges"}) {
        const Option *option = optionFor(QLatin1String(name));
        bool on = option->needsAll;
        for (const Group &group : groupsWith(source, QLatin1String(name))) {
            const bool here = groupIn(config, group).readEntry(option->key, option->usual);
            on = option->needsAll ? on && here : on || here;
        }
        out.insert(QLatin1String(name), on);
    }

    QVariantList events;
    if (source.events) {
        out.insert(QStringLiteral("name"), KConfigGroup(source.events.get(), QStringLiteral("Global")).readEntry("Name", QString()));
        for (const QString &id : eventIds(*source.events)) {
            const KConfigGroup event(source.events.get(), QStringLiteral("Event/") + id);
            const QStringList actions = actionsIn(event);
            const auto sound = [&event] { return event.readEntry("Sound", QString()); };
            events << QVariantMap{{QStringLiteral("id"), id},
                                  {QStringLiteral("name"), event.readEntry("Name", id)},
                                  {QStringLiteral("popup"), actions.contains(QStringLiteral("Popup"))},
                                  {QStringLiteral("sound"), actions.contains(QStringLiteral("Sound"))},
                                  {QStringLiteral("soundName"), sound()},
                                  {QStringLiteral("soundChanged"), sound() != usual(*source.events, sound)}};
        }
        std::sort(events.begin(), events.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value(QStringLiteral("name")).toString().localeAwareCompare(b.toMap().value(QStringLiteral("name")).toString()) < 0;
        });
    }
    out.insert(QStringLiteral("events"), events);
    return out;
}

void AppNotifySettings::set(const QString &desktopEntry, const QString &service, const QString &name, bool on)
{
    const Option *option = optionFor(name);
    const QList<Group> groups = groupsWith(find(desktopEntry, service), name);
    if (!option || groups.isEmpty())
        return;
    KConfig config(QStringLiteral("plasmanotifyrc"), KConfig::NoGlobals);
    // Changing one is enough, unless the others would still decide it.
    for (const Group &group : on == option->needsAll ? groups : groups.first(1)) {
        KConfigGroup settings = groupIn(config, group);
        if (settings.readEntry(option->key, option->usual) == on)
            continue;
        // What's the same as the system's isn't saved, so a later change to that still counts.
        settings.revertToDefault(option->key, KConfig::Notify);
        if (settings.readEntry(option->key, option->usual) != on)
            settings.writeEntry(option->key, on, KConfig::Notify);
    }
    config.sync();
    Q_EMIT changed();
}

void AppNotifySettings::setAction(const QString &service, const QString &event, const QString &action, bool on)
{
    const auto events = openEvents(service);
    if (!events || !eventIds(*events).contains(event) || (action != QStringLiteral("Popup") && action != QStringLiteral("Sound")))
        return;
    KConfigGroup group(events.get(), QStringLiteral("Event/") + event);
    QStringList actions = actionsIn(group);
    actions.removeAll(action);
    if (on)
        actions << action;
    actions.sort();
    if (actions == usual(*events, [&group] { return actionsIn(group); }))
        group.revertToDefault("Action");
    else // An empty one could be taken for one that isn't there.
        group.writeEntry("Action", actions.isEmpty() ? QStringLiteral("None") : actions.join(QLatin1Char('|')));
    saveEvents(*events, service);
    Q_EMIT changed();
}

void AppNotifySettings::setSound(const QString &service, const QString &event, const QString &sound)
{
    const auto events = openEvents(service);
    if (!events || !eventIds(*events).contains(event))
        return;
    KConfigGroup group(events.get(), QStringLiteral("Event/") + event);
    if (sound.isEmpty() || sound == usual(*events, [&group] { return group.readEntry("Sound", QString()); }))
        group.revertToDefault("Sound");
    else
        group.writeEntry("Sound", sound);
    saveEvents(*events, service);
    Q_EMIT changed();
}

QStringList AppNotifySettings::sounds() const
{
    QSet<QString> names;
    for (const QString &theme : soundThemes()) {
        const QStringList dirs = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, QStringLiteral("sounds/%1/stereo").arg(theme), QStandardPaths::LocateDirectory);
        for (const QString &dir : dirs) {
            for (const QFileInfo &file : QDir(dir).entryInfoList({QStringLiteral("*.oga"), QStringLiteral("*.ogg"), QStringLiteral("*.wav")}, QDir::Files))
                names.insert(file.completeBaseName());
        }
    }
    QStringList sorted(names.cbegin(), names.cend());
    sorted.sort();
    return sorted;
}

QString AppNotifySettings::soundFile(const QString &sound)
{
    const QUrl url(sound);
    const QString path = url.isLocalFile() ? url.toLocalFile() : sound;
    if (path.startsWith(QLatin1Char('/')))
        return QFileInfo(path).isFile() ? path : QString();
    if (path.isEmpty() || path.contains(QStringLiteral("..")))
        return {};
    // Older apps name a file.
    const QString named = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("sounds/") + path);
    if (!named.isEmpty())
        return named;
    // Without a sound for dialog-error-serious, dialog-error's is used.
    const QStringList themes = soundThemes();
    for (QString name = path; !name.isEmpty(); name = name.contains(QLatin1Char('-')) ? name.section(QLatin1Char('-'), 0, -2) : QString()) {
        for (const QString &theme : themes) {
            for (const char *type : {"oga", "ogg", "wav"}) {
                const QString file = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("sounds/%1/stereo/%2.%3").arg(theme, name, QLatin1String(type)));
                if (!file.isEmpty())
                    return file;
            }
        }
    }
    return {};
}

void AppNotifySettings::play(const QString &sound)
{
    const QString file = soundFile(sound);
    if (file.isEmpty())
        return;
    // Only the last one clicked.
    if (m_player) {
        m_player->disconnect(this);
        m_player->kill();
        m_player->deleteLater();
    }
    m_player = new QProcess(this);
    m_player->start(QStringLiteral("pw-play"), {file});
}
