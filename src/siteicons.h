#pragma once

#include <QImage>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QUrl>
#include <functional>
#include <qqmlintegration.h>

class QNetworkAccessManager;
class QNetworkReply;

// The icon of the website something plays from, for when it has no cover. It comes from the site
// itself, which is only asked by its name: never for the page, and without cookies. Any app can
// say it's playing from anywhere, so only public https sites are asked, and only plain image
// formats are opened. Icons are kept for a while, so a site is rarely asked twice.
class SiteIcons : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    // A host (www.youtube.com), or nothing.
    Q_PROPERTY(QString site READ site WRITE setSite NOTIFY siteChanged)
    // Its icon, a file, once there is one.
    Q_PROPERTY(QUrl icon READ icon NOTIFY iconChanged)

public:
    explicit SiteIcons(QObject *parent = nullptr);
    // delayMs: the time a cover still has to arrive before the site is asked.
    SiteIcons(const QString &dir, int delayMs, QObject *parent = nullptr);
    ~SiteIcons() override;

    QString site() const { return m_site; }
    void setSite(const QString &site);
    QUrl icon() const { return m_icon; }

    // Whether it's the name of a public website: not an address, and not on the local network.
    static bool publicHost(const QString &host);
    // The icons a page lists, from the best down: the smallest that's big enough for the Music tab, then the largest.
    static QList<QUrl> listed(const QByteArray &html, const QUrl &page);
    // Nothing for what isn't a PNG, JPEG, GIF, WebP or ICO, or is too small or large to be an icon.
    static QImage decode(const QByteArray &data);

Q_SIGNALS:
    void siteChanged();
    void iconChanged();

protected:
    // Where a site is, and what may be asked for, redirects included. Tests have a site of their own.
    virtual QUrl address(const QString &site) const;
    virtual bool allowed(const QUrl &url) const;

private:
    QString file() const;
    void setIcon(const QUrl &icon);
    void stop();
    void ask();
    void tryNext();
    // done gets nothing if it failed. With part, what came before the limit is enough.
    void get(const QUrl &url, qint64 limit, bool part, std::function<void(const QByteArray &data, const QUrl &from)> done);

    QString m_dir;
    QString m_site;
    QUrl m_icon;
    QTimer m_delay;
    QList<QUrl> m_next;
    // Whether the site was there at all: without a connection it's asked again another time.
    bool m_answered = false;
    QSet<QString> m_without;
    QNetworkAccessManager *m_net = nullptr;
    QNetworkReply *m_reply = nullptr;
};
