#include "siteicons.h"

#include <QBuffer>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QHostAddress>
#include <QImageReader>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <algorithm>
#include <memory>

namespace
{
constexpr int kDelayMs = 1500;
constexpr int kTimeoutMs = 8000;
constexpr qint64 kPageLimit = 512 * 1024;
constexpr qint64 kImageLimit = 1024 * 1024;
constexpr int kKeepDays = 30;
// The icon is about this big on the Music tab, and saved no larger than kSaved.
constexpr int kWanted = 128;
constexpr int kSaved = 256;
constexpr int kLargest = 2048;
constexpr int kSmallest = 16;

bool old(const QFileInfo &file)
{
    return file.lastModified().daysTo(QDateTime::currentDateTime()) >= kKeepDays;
}

// By its first bytes: asking every image plugin would have them all read it.
QByteArray formatOf(const QByteArray &data)
{
    if (data.startsWith("\x89PNG\r\n\x1a\n"))
        return "png";
    if (data.startsWith("\xff\xd8\xff"))
        return "jpeg";
    if (data.startsWith("GIF8"))
        return "gif";
    if (data.startsWith("RIFF") && data.mid(8, 4) == "WEBP")
        return "webp";
    if (data.startsWith(QByteArray("\0\0\1\0", 4)))
        return "ico";
    return {};
}
}

SiteIcons::SiteIcons(QObject *parent)
    : SiteIcons(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/dynamic-island/sites"), kDelayMs, parent)
{
}

SiteIcons::SiteIcons(const QString &dir, int delayMs, QObject *parent)
    : QObject(parent)
    , m_dir(dir)
{
    m_delay.setSingleShot(true);
    m_delay.setInterval(delayMs);
    connect(&m_delay, &QTimer::timeout, this, &SiteIcons::ask);
    for (const QFileInfo &file : QDir(m_dir).entryInfoList({QStringLiteral("*.png")}, QDir::Files)) {
        if (old(file))
            QFile::remove(file.filePath());
    }
}

SiteIcons::~SiteIcons()
{
    stop();
}

bool SiteIcons::publicHost(const QString &host)
{
    static const QRegularExpression name(QStringLiteral("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]$"));
    static const QSet<QString> local{QStringLiteral("local"),    QStringLiteral("localhost"), QStringLiteral("localdomain"), QStringLiteral("lan"),
                                     QStringLiteral("home"),     QStringLiteral("internal"),  QStringLiteral("intranet"),    QStringLiteral("private"),
                                     QStringLiteral("corp"),     QStringLiteral("arpa"),      QStringLiteral("onion"),       QStringLiteral("test"),
                                     QStringLiteral("invalid"),  QStringLiteral("ts")};
    return host.size() <= 200 && name.match(host).hasMatch() && QHostAddress(host).isNull() && !local.contains(host.section(QLatin1Char('.'), -1))
        && !host.endsWith(QStringLiteral(".ts.net"));
}

QUrl SiteIcons::address(const QString &site) const
{
    return QUrl(QStringLiteral("https://%1/").arg(site));
}

bool SiteIcons::allowed(const QUrl &url) const
{
    return url.scheme() == QStringLiteral("https") && url.port(443) == 443 && url.userInfo().isEmpty() && publicHost(url.host(QUrl::FullyEncoded));
}

QString SiteIcons::file() const
{
    return m_dir + QLatin1Char('/') + m_site + QStringLiteral(".png");
}

void SiteIcons::setIcon(const QUrl &icon)
{
    if (m_icon == icon)
        return;
    m_icon = icon;
    Q_EMIT iconChanged();
}

void SiteIcons::setSite(const QString &wanted)
{
    const QString site = publicHost(wanted) ? wanted : QString();
    if (m_site == site)
        return;
    stop();
    m_site = site;
    const QFileInfo saved(file());
    const bool have = !site.isEmpty() && saved.isFile() && !old(saved);
    setIcon(have ? QUrl::fromLocalFile(saved.filePath()) : QUrl());
    if (!site.isEmpty() && !have && !m_without.contains(site))
        m_delay.start();
    Q_EMIT siteChanged();
}

void SiteIcons::stop()
{
    m_delay.stop();
    m_next.clear();
    if (!m_reply)
        return;
    m_reply->disconnect(this);
    m_reply->abort();
    m_reply->deleteLater();
    m_reply = nullptr;
}

void SiteIcons::ask()
{
    m_answered = false;
    const QUrl page = address(m_site);
    get(page, kPageLimit, true, [this, page](const QByteArray &html, const QUrl &from) {
        m_next = listed(html, from).mid(0, 3);
        // Where sites have them without saying so.
        m_next << page.resolved(QUrl(QStringLiteral("/apple-touch-icon.png"))) << page.resolved(QUrl(QStringLiteral("/favicon.ico")));
        tryNext();
    });
}

void SiteIcons::tryNext()
{
    if (m_next.isEmpty()) {
        if (m_answered)
            m_without.insert(m_site);
        return;
    }
    get(m_next.takeFirst(), kImageLimit, false, [this](const QByteArray &data, const QUrl &) {
        const QImage image = decode(data);
        if (image.isNull()) {
            tryNext();
            return;
        }
        m_next.clear();
        // The names say where things were played from.
        QDir().mkpath(m_dir);
        QFile::setPermissions(m_dir, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
        QSaveFile out(file());
        if (out.open(QIODevice::WriteOnly) && image.save(&out, "PNG") && out.commit())
            setIcon(QUrl::fromLocalFile(file()));
    });
}

void SiteIcons::get(const QUrl &url, qint64 limit, bool part, std::function<void(const QByteArray &, const QUrl &)> done)
{
    if (!allowed(url)) {
        done({}, url);
        return;
    }
    if (!m_net)
        m_net = new QNetworkAccessManager(this);
    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::UserVerifiedRedirectPolicy);
    request.setMaximumRedirectsAllowed(5);
    for (const auto attribute : {QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::AuthenticationReuseAttribute})
        request.setAttribute(attribute, QNetworkRequest::Manual);
    QNetworkReply *reply = m_net->get(request);
    m_reply = reply;
    // For all of it: a transfer timeout starts again with every byte.
    QTimer::singleShot(kTimeoutMs, reply, &QNetworkReply::abort);

    const auto data = std::make_shared<QByteArray>();
    const auto read = [reply, data, limit] {
        *data += reply->read(limit + 1 - data->size());
    };
    connect(reply, &QNetworkReply::redirected, this, [this, reply](const QUrl &to) {
        if (allowed(reply->url().resolved(to)))
            Q_EMIT reply->redirectAllowed();
        else
            reply->abort();
    });
    connect(reply, &QIODevice::readyRead, this, [reply, data, limit, read] {
        read();
        if (data->size() > limit)
            reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, data, limit, part, read, done] {
        if (reply->isOpen() && reply->error() == QNetworkReply::NoError)
            read();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool cut = data->size() > limit;
        m_answered = m_answered || status > 0;
        m_reply = nullptr;
        reply->deleteLater();
        done(status == 200 && (cut ? part : reply->error() == QNetworkReply::NoError) ? *data : QByteArray(), reply->url());
    });
}

QList<QUrl> SiteIcons::listed(const QByteArray &html, const QUrl &page)
{
    static const QRegularExpression link(QStringLiteral("<link\\b[^>]*>"), QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression attribute(QStringLiteral("\\s(rel|href|sizes|type)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s\"'>]+))"), QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression size(QStringLiteral("(\\d{1,4})x\\d{1,4}"), QRegularExpression::CaseInsensitiveOption);
    const QString text = QString::fromUtf8(html);
    const QString head = text.left(text.indexOf(QStringLiteral("</head"), 0, Qt::CaseInsensitive));

    QList<std::pair<int, QUrl>> found;
    for (auto links = link.globalMatch(head); links.hasNext();) {
        QHash<QString, QString> values;
        for (auto all = attribute.globalMatch(links.next().captured()); all.hasNext();) {
            const auto one = all.next();
            values.insert(one.captured(1).toLower(), (one.captured(2) + one.captured(3) + one.captured(4)).trimmed());
        }
        const QStringList rel = values.value(QStringLiteral("rel")).toLower().split(QLatin1Char(' '), Qt::SkipEmptyParts);
        const bool touch = rel.contains(QStringLiteral("apple-touch-icon")) || rel.contains(QStringLiteral("apple-touch-icon-precomposed"));
        const QUrl url = page.resolved(QUrl(values.value(QStringLiteral("href")).replace(QStringLiteral("&amp;"), QStringLiteral("&"))));
        if ((!touch && !rel.contains(QStringLiteral("icon"))) || values.value(QStringLiteral("href")).isEmpty() || !url.isValid()
            || values.value(QStringLiteral("type")).contains(QStringLiteral("svg"), Qt::CaseInsensitive) || url.path().endsWith(QStringLiteral(".svg"), Qt::CaseInsensitive))
            continue;
        // The usual sizes, where it doesn't say.
        int side = 0;
        for (auto sizes = size.globalMatch(values.value(QStringLiteral("sizes"))); sizes.hasNext();)
            side = std::max(side, sizes.next().captured(1).toInt());
        if (side == 0)
            side = touch ? 180 : 32;
        found.append({side >= kWanted ? side : 100000 - side, url});
    }
    std::stable_sort(found.begin(), found.end(), [](const auto &a, const auto &b) { return a.first < b.first; });
    QList<QUrl> urls;
    for (const auto &icon : std::as_const(found)) {
        if (!urls.contains(icon.second))
            urls << icon.second;
    }
    return urls;
}

QImage SiteIcons::decode(const QByteArray &data)
{
    const QByteArray format = formatOf(data);
    if (format.isEmpty())
        return {};
    QBuffer buffer;
    buffer.setData(data);
    buffer.open(QIODevice::ReadOnly);
    QImageReader reader(&buffer, format);
    reader.setAutoDetectImageFormat(false);
    // An ICO has the same icon in several sizes.
    if (format == "ico") {
        int best = 0, side = 0;
        for (int i = 0; i < std::min(reader.imageCount(), 32); ++i) {
            if (reader.jumpToImage(i) && reader.size().width() > side) {
                best = i;
                side = reader.size().width();
            }
        }
        reader.jumpToImage(best);
    }
    // Before it's unpacked, which can take far more memory than the file.
    const QSize size = reader.size();
    if (!size.isValid() || std::min(size.width(), size.height()) < kSmallest || std::max(size.width(), size.height()) > kLargest)
        return {};
    const QImage image = reader.read();
    return std::max(image.width(), image.height()) > kSaved ? image.scaled(kSaved, kSaved, Qt::KeepAspectRatio, Qt::SmoothTransformation) : image;
}
