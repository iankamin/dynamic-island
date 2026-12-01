#include "mpriseeks.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDBusConnectionInterface>
#include <QRegularExpression>
#include <QUrl>
#include <QUrlQuery>
#include <memory>

MprisSeeks::MprisSeeks(QObject *parent)
    : QObject(parent)
{
    QDBusConnection::sessionBus().connect(QString(), QStringLiteral("/org/mpris/MediaPlayer2"),
                                          QStringLiteral("org.mpris.MediaPlayer2.Player"),
                                          QStringLiteral("Seeked"), this, SLOT(onSeeked(qlonglong)));
}

// Properties.Get on a player, async; done gets nothing on an error.
void MprisSeeks::get(const QString &service, const QString &iface, const QString &name, std::function<void(const QVariant &)> done)
{
    auto msg = QDBusMessage::createMethodCall(service, QStringLiteral("/org/mpris/MediaPlayer2"),
                                              QStringLiteral("org.freedesktop.DBus.Properties"),
                                              QStringLiteral("Get"));
    msg << iface << name;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, done] {
        watcher->deleteLater();
        const QDBusPendingReply<QDBusVariant> reply = *watcher;
        done(reply.isError() ? QVariant() : reply.value().variant());
    });
}

void MprisSeeks::title(const QString &service, std::function<void(const QString &)> done)
{
    get(service, QStringLiteral("org.mpris.MediaPlayer2.Player"), QStringLiteral("Metadata"), [done](const QVariant &v) {
        done(qdbus_cast<QVariantMap>(v).value(QStringLiteral("xesam:title")).toString());
    });
}

void MprisSeeks::onSeeked(qlonglong position)
{
    // The signal names the sender only by its bus address; its Identity and song are what QML can match.
    const QString service = message().service();
    get(service, QStringLiteral("org.mpris.MediaPlayer2"), QStringLiteral("Identity"), [this, service, position](const QVariant &v) {
        if (!v.isValid())
            return;
        const QString identity = v.toString();
        title(service, [this, identity, position](const QString &song) {
            Q_EMIT seeked(identity, song, position);
        });
    });
}

void MprisSeeks::askPosition(const QString &identity, const QString &song)
{
    find(identity, song, [this, identity, song](const QString &service) { readPosition(identity, song, service); });
}

void MprisSeeks::askSite(const QString &identity, const QString &song)
{
    find(identity, song, [this, identity, song](const QString &service) { readSite(identity, song, service); });
}

void MprisSeeks::find(const QString &identity, const QString &song, std::function<void(const QString &)> done)
{
    if (identity.isEmpty())
        return;
    const QString key = identity + QLatin1Char('\n') + song;
    const auto known = m_services.constFind(key);
    if (known != m_services.constEnd()) {
        done(*known);
        return;
    }
    // Not known yet: ask every player on the bus for its Identity, then its song. Each search has
    // its own answer, as another for the same song can be under way.
    const auto found = std::make_shared<bool>(false);
    const QStringList names = QDBusConnection::sessionBus().interface()->registeredServiceNames().value();
    for (const QString &name : names) {
        if (!name.startsWith(QLatin1String("org.mpris.MediaPlayer2.")))
            continue;
        get(name, QStringLiteral("org.mpris.MediaPlayer2"), QStringLiteral("Identity"), [this, name, identity, song, key, found, done](const QVariant &v) {
            if (v.toString() != identity)
                return;
            title(name, [this, name, song, key, found, done](const QString &playing) {
                if (playing != song || *found)
                    return;
                *found = true;
                m_services.insert(key, name);
                done(name);
            });
        });
    }
}

QString MprisSeeks::siteOf(const QString &url)
{
    const QUrl page(url);
    return page.scheme() == QLatin1String("https") || page.scheme() == QLatin1String("http") ? page.host(QUrl::FullyEncoded).toLower() : QString();
}

QString MprisSeeks::thumbnailOf(const QString &url)
{
    const QUrl page(url);
    const QString site = siteOf(url);
    const QStringList path = page.path().split(QLatin1Char('/'), Qt::SkipEmptyParts);
    const auto at = [&site](const QString &domain) { return site == domain || site.endsWith(QLatin1Char('.') + domain); };
    QString id;
    if (site == QLatin1String("youtu.be"))
        id = path.value(0);
    else if (at(QStringLiteral("youtube.com")) || at(QStringLiteral("youtube-nocookie.com"))) {
        static const QStringList kinds{QStringLiteral("shorts"), QStringLiteral("live"), QStringLiteral("embed"), QStringLiteral("v")};
        id = path.value(0) == QLatin1String("watch") ? QUrlQuery(page).queryItemValue(QStringLiteral("v"))
            : kinds.contains(path.value(0))          ? path.value(1)
                                                     : QString();
    }
    static const QRegularExpression valid(QStringLiteral("^[A-Za-z0-9_-]{11}$"));
    // These are as long as a video's id, but they're a playlist and a channel's live stream.
    if (!valid.match(id).hasMatch() || id == QLatin1String("videoseries") || id == QLatin1String("live_stream"))
        return {};
    // 320x180, which every video has; the larger 4:3 ones have black bars.
    return QStringLiteral("https://i.ytimg.com/vi/%1/mqdefault.jpg").arg(id);
}

void MprisSeeks::readSite(const QString &identity, const QString &song, const QString &service)
{
    get(service, QStringLiteral("org.mpris.MediaPlayer2.Player"), QStringLiteral("Metadata"), [this, identity, song](const QVariant &v) {
        const QVariantMap metadata = qdbus_cast<QVariantMap>(v);
        const QString url = metadata.value(QStringLiteral("xesam:url")).toString();
        if (metadata.value(QStringLiteral("xesam:title")).toString() == song)
            Q_EMIT siteRead(identity, song, siteOf(url), thumbnailOf(url));
        else
            m_services.remove(identity + QLatin1Char('\n') + song);
    });
}

void MprisSeeks::readPosition(const QString &identity, const QString &song, const QString &service)
{
    // The song is read again: a player found earlier may have moved on.
    title(service, [this, identity, song, service](const QString &now) {
        if (now != song) {
            m_services.remove(identity + QLatin1Char('\n') + song);
            return;
        }
        get(service, QStringLiteral("org.mpris.MediaPlayer2.Player"), QStringLiteral("Position"), [this, identity, song](const QVariant &v) {
            if (v.isValid())
                Q_EMIT positionRead(identity, song, v.toLongLong());
            else
                m_services.remove(identity + QLatin1Char('\n') + song);
        });
    });
}
