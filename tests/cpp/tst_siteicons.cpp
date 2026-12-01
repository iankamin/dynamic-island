#include "siteicons.h"

#include <QBuffer>
#include <QDir>
#include <QPainter>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTest>

namespace
{
QByteArray picture(int side, const char *format = "PNG", const QColor &color = Qt::red)
{
    QImage image(side, side, QImage::Format_RGB32);
    image.fill(color);
    QByteArray data;
    QBuffer buffer(&data);
    buffer.open(QIODevice::WriteOnly);
    image.save(&buffer, format);
    return data;
}

// A website on this computer: what each path has, and everything that was asked for.
struct Site {
    QTcpServer server;
    QHash<QString, QByteArray> pages;
    QHash<QString, QString> redirects;
    QStringList asked;
    QByteArray requests;

    Site()
    {
        server.listen(QHostAddress::LocalHost);
        QObject::connect(&server, &QTcpServer::newConnection, &server, [this] {
            QTcpSocket *socket = server.nextPendingConnection();
            QObject::connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
            QObject::connect(socket, &QTcpSocket::readyRead, socket, [this, socket] {
                const QByteArray request = socket->readAll();
                requests += request;
                const QString path = QString::fromLatin1(request.split(' ').value(1));
                asked << path;
                QByteArray body = pages.value(path);
                QByteArray head = pages.contains(path) ? "HTTP/1.1 200 OK\r\n" : "HTTP/1.1 404 Not Found\r\n";
                if (redirects.contains(path))
                    head = "HTTP/1.1 302 Found\r\nLocation: " + redirects.value(path).toLatin1() + "\r\n";
                socket->write(head + "Set-Cookie: id=1\r\nConnection: close\r\nContent-Length: " + QByteArray::number(body.size()) + "\r\n\r\n" + body);
                socket->disconnectFromHost();
            });
        });
    }
    QUrl at(const QString &path = QStringLiteral("/")) const { return QUrl(QStringLiteral("http://127.0.0.1:%1%2").arg(server.serverPort()).arg(path)); }
};

class LocalSiteIcons : public SiteIcons
{
public:
    LocalSiteIcons(const Site &site, const QString &dir, int delayMs = 0) : SiteIcons(dir, delayMs), m_address(site.at()) {}

protected:
    QUrl address(const QString &) const override { return m_address; }
    // Only this one: anything else would be a real one.
    bool allowed(const QUrl &url) const override { return url.host() == QStringLiteral("127.0.0.1") && url.port() == m_address.port(); }

private:
    // Kept, as it's the same while the site is away.
    const QUrl m_address;
};

// What really decides, without asking anything.
class Rules : public SiteIcons
{
public:
    using SiteIcons::SiteIcons;
    using SiteIcons::address;
    using SiteIcons::allowed;
};
}

class TestSiteIcons : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testPublicSitesOnly()
    {
        for (const char *good : {"www.youtube.com", "soundcloud.com", "a.b.c.example.org", "xn--bcher-kva.example", "x.xn--p1ai"})
            QVERIFY2(SiteIcons::publicHost(QLatin1String(good)), good);
        for (const char *bad : {"", "localhost", "router", "192.168.1.1", "127.0.0.1", "10.1", "2130706433", "0x7f.1", "[::1]", "::1", "nas.local", "printer.lan", "a.home",
                                "db.internal", "x.home.arpa", "laptop.tail1234.ts.net", "../../etc/passwd", "a/b.com", "a b.com", "WWW.UPPER.COM", "-a.com", "a..com", ".com", "a.com.", "a.com:80",
                                "user@a.com", "b\xc3\xbc.com"})
            QVERIFY2(!SiteIcons::publicHost(QString::fromUtf8(bad)), bad);

        QTemporaryDir dir;
        Rules rules(dir.path(), 0);
        QCOMPARE(rules.address(QStringLiteral("www.youtube.com")), QUrl(QStringLiteral("https://www.youtube.com/")));
        QVERIFY(rules.allowed(QUrl(QStringLiteral("https://cdn.example.org/icon.png"))));
        for (const char *bad : {"http://example.org/", "https://example.org:8443/", "https://user@example.org/", "https://192.168.1.1/", "https://localhost/", "file:///etc/passwd",
                                "https://nas.local/", "ftp://example.org/", "data:image/png;base64,AA=="})
            QVERIFY2(!rules.allowed(QUrl(QLatin1String(bad))), bad);
    }

    void testListedIcons()
    {
        const QUrl page(QStringLiteral("https://www.example.org/"));
        const auto listed = [&page](const QByteArray &html) {
            QStringList out;
            for (const QUrl &url : SiteIcons::listed(html, page))
                out << url.toString();
            return out;
        };
        // The smallest that's big enough, then larger ones, then the largest of the small ones.
        QCOMPARE(listed("<head><link rel=\"shortcut icon\" href=\"/favicon.ico\"><LINK REL='icon' SIZES='48x48' href='/48.png'>"
                        "<link rel=icon sizes=512x512 href=/512.png><link href=\"//cdn.example.org/144.png?a=1&amp;b=2\" sizes=\"96x96 144x144\" rel=\"icon\">"
                        "<link rel=\"apple-touch-icon\" href=\"touch.png\"></head><link rel=icon sizes=128x128 href=/body.png>"),
                 QStringList({QStringLiteral("https://cdn.example.org/144.png?a=1&b=2"), QStringLiteral("https://www.example.org/touch.png"), QStringLiteral("https://www.example.org/512.png"),
                              QStringLiteral("https://www.example.org/48.png"), QStringLiteral("https://www.example.org/favicon.ico")}));
        // SVGs, masks and other links aren't icons it can use.
        QCOMPARE(listed("<link rel=icon type=\"image/svg+xml\" href=/a><link rel=icon href=/b.SVG><link rel=\"mask-icon\" href=/c.png><link rel=stylesheet href=/d.css>"
                        "<link rel=icon><link rel=icon href=\"\"><script>link rel=icon href=/e.png</script>"),
                 QStringList());
        QCOMPARE(listed("<link rel=icon href=/same.png><link rel=icon href=/same.png>").size(), 1);
        QCOMPARE(listed(""), QStringList());
    }

    void testOnlyImagesAreOpened()
    {
        for (const char *format : {"PNG", "JPEG", "WEBP"})
            QCOMPARE(SiteIcons::decode(picture(64, format)).size(), QSize(64, 64));
        QCOMPARE(SiteIcons::decode(picture(48, "ICO")).size(), QSize(48, 48));
        QCOMPARE(SiteIcons::decode(picture(1000)).size(), QSize(256, 256));
        // Not an icon's size, checked before it's unpacked.
        QVERIFY(SiteIcons::decode(picture(8)).isNull());
        QVERIFY(SiteIcons::decode(picture(2100)).isNull());
        for (const QByteArray &bad : {QByteArray(), QByteArray("<html></html>"), QByteArray("<svg xmlns='http://www.w3.org/2000/svg' width='64' height='64'/>"),
                                      QByteArray("%PDF-1.4"), picture(64, "BMP"), picture(64).left(40), QByteArray("\x89PNG\r\n\x1a\nnot really"), QByteArray("\0\0\1\0", 4)})
            QVERIFY2(SiteIcons::decode(bad).isNull(), bad.left(20).toHex());
    }

    void testFindsAndKeepsAnIcon()
    {
        QTemporaryDir cache;
        const QString dir = cache.filePath(QStringLiteral("sites"));
        Site site;
        site.pages[QStringLiteral("/")] = "<head><link rel=icon sizes=144x144 href=/broken.png><link rel=icon sizes=192x192 href=/moved.png></head>";
        site.pages[QStringLiteral("/broken.png")] = "not an image";
        site.redirects[QStringLiteral("/moved.png")] = QStringLiteral("/good.png");
        site.pages[QStringLiteral("/good.png")] = picture(192);
        {
            LocalSiteIcons icons(site, dir);
            QSignalSpy changed(&icons, &SiteIcons::iconChanged);
            icons.setSite(QStringLiteral("music.example"));
            QVERIFY(icons.icon().isEmpty());
            QTRY_COMPARE(changed.count(), 1);
            QCOMPARE(icons.icon(), QUrl::fromLocalFile(dir + QStringLiteral("/music.example.png")));
            QCOMPARE(QImage(icons.icon().toLocalFile()).size(), QSize(192, 192));
            QCOMPARE(site.asked, QStringList({QStringLiteral("/"), QStringLiteral("/broken.png"), QStringLiteral("/moved.png"), QStringLiteral("/good.png")}));
            // Nothing is kept between them, or said about what's playing.
            QVERIFY(!site.requests.toLower().contains("cookie:") && !site.requests.toLower().contains("referer:"));
            // Where things were played from is nobody else's business.
            QCOMPARE(QFileInfo(dir).permissions() & (QFileDevice::ReadGroup | QFileDevice::ExeGroup | QFileDevice::ReadOther | QFileDevice::ExeOther), QFileDevice::Permissions());
            icons.setSite(QString());
            QVERIFY(icons.icon().isEmpty());
        }
        // At once the next time, without asking.
        site.asked.clear();
        LocalSiteIcons icons(site, dir);
        icons.setSite(QStringLiteral("music.example"));
        QVERIFY(!icons.icon().isEmpty());
        QTest::qWait(100);
        QCOMPARE(site.asked, QStringList());
        // Until it's old.
        QFile file(dir + QStringLiteral("/music.example.png"));
        QVERIFY(file.open(QIODevice::ReadWrite));
        QVERIFY(file.setFileTime(QDateTime::currentDateTime().addDays(-31), QFileDevice::FileModificationTime));
        file.close();
        LocalSiteIcons later(site, dir);
        QVERIFY(!file.exists());
        later.setSite(QStringLiteral("music.example"));
        QTRY_VERIFY(!later.icon().isEmpty());
        QVERIFY(site.asked.contains(QStringLiteral("/good.png")));
    }

    void testUsualPlaces()
    {
        QTemporaryDir cache;
        Site site;
        site.pages[QStringLiteral("/favicon.ico")] = picture(32, "ICO");
        LocalSiteIcons icons(site, cache.path());
        icons.setSite(QStringLiteral("music.example"));
        QTRY_VERIFY(!icons.icon().isEmpty());
        QCOMPARE(site.asked, QStringList({QStringLiteral("/"), QStringLiteral("/apple-touch-icon.png"), QStringLiteral("/favicon.ico")}));
        // A site without one isn't asked again and again.
        site.pages.clear();
        site.asked.clear();
        icons.setSite(QStringLiteral("other.example"));
        QTRY_COMPARE(site.asked.size(), 3);
        QTest::qWait(100);
        icons.setSite(QString());
        icons.setSite(QStringLiteral("other.example"));
        QTest::qWait(150);
        QCOMPARE(site.asked.size(), 3);
        QVERIFY(icons.icon().isEmpty());
    }

    void testNothingElseIsAsked()
    {
        QTemporaryDir cache;
        Site site, other;
        other.pages[QStringLiteral("/secret.png")] = picture(64);
        // Links and redirects to somewhere that isn't allowed, and more than an icon could need.
        site.pages[QStringLiteral("/")] = "<link rel=icon sizes=128x128 href=\"" + other.at(QStringLiteral("/secret.png")).toEncoded() + "\"><link rel=icon sizes=144x144 href=/away.png>"
                                          "<link rel=icon sizes=192x192 href=/huge.png>";
        site.redirects[QStringLiteral("/away.png")] = other.at(QStringLiteral("/secret.png")).toString();
        site.pages[QStringLiteral("/huge.png")] = picture(64) + QByteArray(2 * 1024 * 1024, 'x');
        LocalSiteIcons icons(site, cache.path());
        icons.setSite(QStringLiteral("music.example"));
        QTRY_VERIFY_WITH_TIMEOUT(site.asked.contains(QStringLiteral("/favicon.ico")), 5000);
        QTest::qWait(100);
        QVERIFY(site.asked.contains(QStringLiteral("/away.png")) && site.asked.contains(QStringLiteral("/huge.png")));
        QCOMPARE(other.asked, QStringList());
        QVERIFY(icons.icon().isEmpty());
        QVERIFY(QDir(cache.path()).isEmpty());

        // A page that's too long still has its icons at its start.
        site.pages[QStringLiteral("/")] = "<head><link rel=icon sizes=144x144 href=/icon.png>" + QByteArray(1024 * 1024, ' ');
        site.pages[QStringLiteral("/icon.png")] = picture(144);
        icons.setSite(QStringLiteral("long.example"));
        QTRY_VERIFY(!icons.icon().isEmpty());

        // What isn't a public site is never asked at all.
        site.asked.clear();
        for (const char *bad : {"localhost", "192.168.1.1", "nas.local", "../x"}) {
            icons.setSite(QLatin1String(bad));
            QCOMPARE(icons.site(), QString());
        }
        QTest::qWait(100);
        QCOMPARE(site.asked, QStringList());
    }

    void testACoverInTimeMeansTheSiteIsntAsked()
    {
        QTemporaryDir cache;
        Site site;
        site.pages[QStringLiteral("/favicon.ico")] = picture(32, "ICO");
        LocalSiteIcons icons(site, cache.path(), 150);
        icons.setSite(QStringLiteral("music.example"));
        QTest::qWait(50);
        icons.setSite(QString());
        QTest::qWait(300);
        QCOMPARE(site.asked, QStringList());
        // One that's asked for and no longer wanted doesn't come back later.
        icons.setSite(QStringLiteral("music.example"));
        QTRY_VERIFY(!site.asked.isEmpty());
        icons.setSite(QString());
        QTest::qWait(300);
        QVERIFY(icons.icon().isEmpty());
    }

    void testWithoutAConnectionItsAskedAgain()
    {
        QTemporaryDir cache;
        Site site;
        const quint16 port = site.server.serverPort();
        LocalSiteIcons icons(site, cache.path());
        site.server.close();
        icons.setSite(QStringLiteral("music.example"));
        QTest::qWait(300);
        QVERIFY(icons.icon().isEmpty());
        QVERIFY(site.server.listen(QHostAddress::LocalHost, port));
        site.pages[QStringLiteral("/favicon.ico")] = picture(32, "ICO");
        icons.setSite(QString());
        icons.setSite(QStringLiteral("music.example"));
        QTRY_VERIFY(!icons.icon().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestSiteIcons)
#include "tst_siteicons.moc"
