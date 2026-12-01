#include "mpriseeks.h"

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QSignalSpy>
#include <QTest>

class FakeRoot : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(QString Identity MEMBER identity)
public:
    explicit FakeRoot(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    QString identity = QStringLiteral("mpv");
};

class FakePlayer : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(qlonglong Position MEMBER position)
    Q_PROPERTY(QVariantMap Metadata MEMBER metadata)
public:
    explicit FakePlayer(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    qlonglong position = 0;
    QVariantMap metadata;
};

// One player on its own bus connection, as two running instances would be.
struct Fake {
    QObject object;
    QDBusConnection bus;
    FakePlayer *player;

    Fake(const QString &name, const QString &title, qlonglong position)
        : bus(QDBusConnection::connectToBus(QDBusConnection::SessionBus, name))
    {
        new FakeRoot(&object);
        player = new FakePlayer(&object);
        player->position = position;
        player->metadata = {{QStringLiteral("xesam:title"), title}};
        bus.registerObject(QStringLiteral("/org/mpris/MediaPlayer2"), &object);
        bus.registerService(QStringLiteral("org.mpris.MediaPlayer2.") + name);
    }
};

class TestMprisSeeks : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testSameNameToldApartByTitle()
    {
        Fake one(QStringLiteral("mpv.instance1"), QStringLiteral("One"), 1000000);
        Fake two(QStringLiteral("mpv.instance2"), QStringLiteral("Two"), 2000000);
        MprisSeeks seeks;
        QSignalSpy read(&seeks, &MprisSeeks::positionRead);

        for (const auto &[title, position] : {std::pair{"Two", 2000000}, std::pair{"One", 1000000}}) {
            read.clear();
            seeks.askPosition(QStringLiteral("mpv"), QString::fromLatin1(title));
            QVERIFY(read.wait(2000));
            QCOMPARE(read.first().at(1).toString(), QString::fromLatin1(title));
            QCOMPARE(read.first().at(2).toLongLong(), position);
        }

        // The player found for a title moves on to another song: the other one now has it.
        one.player->metadata = {{QStringLiteral("xesam:title"), QStringLiteral("Three")}};
        two.player->metadata = {{QStringLiteral("xesam:title"), QStringLiteral("One")}};
        // The first ask drops the old one, the next (2 s later in the app) finds the new one.
        read.clear();
        seeks.askPosition(QStringLiteral("mpv"), QStringLiteral("One"));
        QVERIFY(!read.wait(300));
        seeks.askPosition(QStringLiteral("mpv"), QStringLiteral("One"));
        QVERIFY(read.wait(2000));
        QCOMPARE(read.first().at(2).toLongLong(), 2000000);
    }

    void testSite()
    {
        Fake one(QStringLiteral("zen.instance1"), QStringLiteral("A video"), 0);
        one.player->metadata.insert(QStringLiteral("xesam:url"), QStringLiteral("https://www.YouTube.com/watch?v=private"));
        MprisSeeks seeks;
        QSignalSpy site(&seeks, &MprisSeeks::siteRead), position(&seeks, &MprisSeeks::positionRead);
        // Both at once, before the player is known: each has its answer.
        seeks.askPosition(QStringLiteral("mpv"), QStringLiteral("A video"));
        seeks.askSite(QStringLiteral("mpv"), QStringLiteral("A video"));
        QTRY_COMPARE(site.count(), 1);
        QTRY_COMPARE(position.count(), 1);
        // Only where, not what.
        QCOMPARE(site.first(), QVariantList({QStringLiteral("mpv"), QStringLiteral("A video"), QStringLiteral("www.youtube.com"), QString()}));
        one.player->metadata.remove(QStringLiteral("xesam:url"));
        seeks.askSite(QStringLiteral("mpv"), QStringLiteral("A video"));
        QTRY_COMPARE(site.count(), 2);
        QCOMPARE(site.last().at(2).toString(), QString());
        // Not another song's.
        one.player->metadata.insert(QStringLiteral("xesam:title"), QStringLiteral("Another"));
        seeks.askSite(QStringLiteral("mpv"), QStringLiteral("A video"));
        QVERIFY(!site.wait(300));

        QCOMPARE(MprisSeeks::siteOf(QStringLiteral("http://user:pass@example.org:8080/a?b#c")), QStringLiteral("example.org"));
        for (const char *none : {"", "file:///home/me/song.ogg", "ftp://example.org/a", "not a url", "spotify:track:1"})
            QVERIFY2(MprisSeeks::siteOf(QLatin1String(none)).isEmpty(), none);
    }

    void testThumbnail_data()
    {
        QTest::addColumn<QString>("url");
        QTest::addColumn<QString>("id");
        const QString id = QStringLiteral("aB3_-xyz789");
        for (const char *url : {"https://www.youtube.com/watch?v=%1", "https://www.youtube.com/watch?list=PL1&v=%1&t=90s", "https://music.youtube.com/watch?v=%1&feature=share",
                                "https://m.youtube.com/watch?v=%1#x", "https://youtube.com/shorts/%1", "https://www.youtube.com/live/%1?feature=share", "https://youtu.be/%1?t=3",
                                "https://www.youtube-nocookie.com/embed/%1", "http://www.YouTube.com/v/%1"})
            QTest::newRow(url) << QString::fromLatin1(url).arg(id) << id;
        for (const char *url : {"", "https://www.youtube.com/", "https://www.youtube.com/watch", "https://www.youtube.com/watch?v=short", "https://www.youtube.com/watch?v=aB3_-xyz7890",
                                "https://www.youtube.com/watch?v=..%2F..%2Fabcde", "https://www.youtube.com/embed/videoseries?list=PL1", "https://www.youtube.com/embed/live_stream?channel=UC1",
                                "https://www.youtube.com/channel/aB3_-xyz789", "https://www.youtube.com/@aB3_-xyz789", "https://notyoutube.com/watch?v=aB3_-xyz789",
                                "https://youtube.com.example.org/watch?v=aB3_-xyz789", "https://example.org/watch?v=aB3_-xyz789", "https://example.org/?u=https://youtu.be/aB3_-xyz789",
                                "ftp://youtu.be/aB3_-xyz789", "file:///youtu.be/aB3_-xyz789"})
            QTest::newRow(url) << QString::fromLatin1(url) << QString();
    }
    void testThumbnail()
    {
        QFETCH(QString, url);
        QFETCH(QString, id);
        QCOMPARE(MprisSeeks::thumbnailOf(url), id.isEmpty() ? QString() : QStringLiteral("https://i.ytimg.com/vi/%1/mqdefault.jpg").arg(id));
    }

    void testThumbnailComesWithTheSite()
    {
        Fake one(QStringLiteral("zen.instance2"), QStringLiteral("A video"), 0);
        one.player->metadata.insert(QStringLiteral("xesam:url"), QStringLiteral("https://www.youtube.com/watch?v=aB3_-xyz789"));
        MprisSeeks seeks;
        QSignalSpy site(&seeks, &MprisSeeks::siteRead);
        seeks.askSite(QStringLiteral("mpv"), QStringLiteral("A video"));
        QTRY_COMPARE(site.count(), 1);
        QCOMPARE(site.first().at(2).toString(), QStringLiteral("www.youtube.com"));
        QCOMPARE(site.first().at(3).toString(), QStringLiteral("https://i.ytimg.com/vi/aB3_-xyz789/mqdefault.jpg"));
    }

    void testSeekedNamesTheSong()
    {
        Fake two(QStringLiteral("mpv.instance3"), QStringLiteral("Two"), 0);
        MprisSeeks seeks;
        QSignalSpy seeked(&seeks, &MprisSeeks::seeked);
        QDBusMessage m = QDBusMessage::createSignal(QStringLiteral("/org/mpris/MediaPlayer2"),
                                                    QStringLiteral("org.mpris.MediaPlayer2.Player"), QStringLiteral("Seeked"));
        m << qlonglong(5000000);
        two.bus.send(m);
        QVERIFY(seeked.wait(2000));
        QCOMPARE(seeked.first().at(0).toString(), QStringLiteral("mpv"));
        QCOMPARE(seeked.first().at(1).toString(), QStringLiteral("Two"));
        QCOMPARE(seeked.first().at(2).toLongLong(), 5000000);
    }
};

QTEST_GUILESS_MAIN(TestMprisSeeks)
#include "tst_mpriseeks.moc"
