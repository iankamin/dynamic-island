#include "plasmaclipboard.h"

#include <QDir>
#include <QFile>
#include <QImage>
#include <QMimeData>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlError>
#include <QSqlQuery>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>
#include <memory>

// A stand-in for Plasma: the same tables and data folder, with its connection kept open like Plasma's.
class FakeKlipper
{
public:
    explicit FakeKlipper(const QString &dir, bool starred = true)
        : m_dir(dir)
        , m_starred(starred)
    {
        QDir().mkpath(dir + QStringLiteral("/data"));
        m_db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), QStringLiteral("fake"));
        m_db.setDatabaseName(dir + QStringLiteral("/history3.sqlite"));
        if (!m_db.open())
            qFatal("no database");
        run(QStringLiteral("PRAGMA journal_mode = WAL"));
        run(QStringLiteral("CREATE TABLE main (uuid char(40) PRIMARY KEY, added_time REAL NOT NULL, last_used_time REAL, mimetypes TEXT NOT NULL, text NTEXT%1)")
                .arg(starred ? QStringLiteral(", starred BOOLEAN") : QString()));
        run(QStringLiteral("CREATE TABLE aux (uuid char(40) NOT NULL, mimetype TEXT NOT NULL, data_uuid char(40) NOT NULL, PRIMARY KEY (uuid, mimetype))"));
    }
    ~FakeKlipper()
    {
        m_db.close();
        m_db = QSqlDatabase();
        QSqlDatabase::removeDatabase(QStringLiteral("fake"));
    }

    void run(const QString &sql, const QVariantList &values = {})
    {
        QSqlQuery q(m_db);
        q.prepare(sql);
        for (const QVariant &v : values)
            q.addBindValue(v);
        if (!q.exec())
            qFatal("%s: %s", qPrintable(sql), qPrintable(q.lastError().text()));
    }
    void add(const QString &id, double time, const QString &types, const QString &text, bool star = false, const QVariant &used = QVariant())
    {
        if (m_starred)
            run(QStringLiteral("INSERT INTO main VALUES (?, ?, ?, ?, ?, ?)"), {id, time, used, types, text, star});
        else
            run(QStringLiteral("INSERT INTO main VALUES (?, ?, ?, ?, ?)"), {id, time, used, types, text});
    }
    void addData(const QString &id, const QString &type, const QString &dataId, const QByteArray &bytes)
    {
        run(QStringLiteral("INSERT INTO aux VALUES (?, ?, ?)"), {id, type, dataId});
        QDir().mkpath(m_dir + QStringLiteral("/data/") + id);
        QFile f(m_dir + QStringLiteral("/data/") + id + QLatin1Char('/') + dataId);
        if (!f.open(QIODevice::WriteOnly))
            qFatal("no data file");
        f.write(bytes);
    }

private:
    QString m_dir;
    bool m_starred;
    QSqlDatabase m_db;
};

class TestPlasmaClipboard : public QObject
{
    Q_OBJECT

    static QVariant at(const PlasmaClipboard &c, int i, const char *key) { return c.items().value(i).toMap().value(QLatin1String(key)); }
    static QByteArray contents(const QString &path)
    {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    }

private Q_SLOTS:
    void testReadsNewestFirst()
    {
        QTemporaryDir dir;
        FakeKlipper klipper(dir.path());
        klipper.add(QStringLiteral("a1"), 100, QStringLiteral("text/plain"), QStringLiteral("old"), true);
        klipper.add(QStringLiteral("a2"), 300.5, QStringLiteral("text/plain"), QStringLiteral(" https://example.com/x "));
        // Copied first, but used again last.
        klipper.add(QStringLiteral("a3"), 50, QStringLiteral("text/plain"), QStringLiteral("again"), false, 400);
        klipper.add(QStringLiteral("a4"), 60, QStringLiteral("text/html"), QString());

        PlasmaClipboard c(dir.path());
        QVERIFY(c.available());
        QVERIFY(!c.active());
        QVERIFY(c.items().isEmpty());
        c.setEnabled(true);
        QVERIFY(c.active());
        QVERIFY(c.readOnly());
        // The one with nothing to show is left out.
        QCOMPARE(c.items().size(), 3);
        QCOMPARE(at(c, 0, "text").toString(), QStringLiteral("again"));
        QCOMPARE(at(c, 0, "kind").toString(), QStringLiteral("text"));
        QCOMPARE(at(c, 0, "time").toLongLong(), 400000);
        QCOMPARE(at(c, 1, "text").toString(), QStringLiteral("https://example.com/x"));
        QCOMPARE(at(c, 1, "kind").toString(), QStringLiteral("link"));
        QCOMPARE(at(c, 1, "time").toLongLong(), 300500);
        QCOMPARE(at(c, 1, "pinned").toBool(), false);
        QCOMPARE(at(c, 2, "id").toString(), QStringLiteral("a1"));
        QCOMPARE(at(c, 2, "pinned").toBool(), true);

        c.setEnabled(false);
        QVERIFY(c.items().isEmpty());
    }

    void testFollowsPlasma()
    {
        QTemporaryDir dir;
        FakeKlipper klipper(dir.path());
        klipper.add(QStringLiteral("a1"), 100, QStringLiteral("text/plain"), QStringLiteral("one"));
        PlasmaClipboard c(dir.path());
        c.setEnabled(true);
        QCOMPARE(c.items().size(), 1);
        for (int i = 2; i <= 4; ++i) {
            QTest::qWait(30);
            klipper.add(QStringLiteral("a%1").arg(i), 100 + i, QStringLiteral("text/plain"), QStringLiteral("copy %1").arg(i));
            QTRY_COMPARE(c.items().size(), i);
            QCOMPARE(at(c, 0, "text").toString(), QStringLiteral("copy %1").arg(i));
        }
        klipper.run(QStringLiteral("DELETE FROM main"));
        QTRY_VERIFY(c.items().isEmpty());

        // Reading it doesn't count as a change, or it would be read over and over.
        QTest::qWait(500);
        QSignalSpy spy(&c, &PlasmaClipboard::itemsChanged);
        QTest::qWait(700);
        QCOMPARE(spy.count(), 0);
    }

    void testNeverWrites()
    {
        QTemporaryDir dir;
        FakeKlipper klipper(dir.path());
        klipper.add(QStringLiteral("a1"), 100, QStringLiteral("text/plain"), QStringLiteral("one"));
        klipper.addData(QStringLiteral("a1"), QStringLiteral("text/plain"), QStringLiteral("b1"), "one");
        const QString db = dir.filePath(QStringLiteral("history3.sqlite"));
        const QByteArray before = contents(db), walBefore = contents(db + QStringLiteral("-wal"));
        QVERIFY(!walBefore.isEmpty());
        {
            PlasmaClipboard c(dir.path());
            c.setEnabled(true);
            QCOMPARE(c.items().size(), 1);
            const std::unique_ptr<QMimeData> mime(c.mimeFor(QStringLiteral("a1")));
            QVERIFY(mime);
        }
        QVERIFY(contents(db) == before);
        QVERIFY(contents(db + QStringLiteral("-wal")) == walBefore);
    }

    void testImages()
    {
        QTemporaryDir dir;
        FakeKlipper klipper(dir.path());
        QImage image(12, 7, QImage::Format_RGB32);
        image.fill(Qt::red);
        const QString png = dir.filePath(QStringLiteral("made.png"));
        QVERIFY(image.save(png));
        const QByteArray bytes = contents(png);
        klipper.add(QStringLiteral("c1"), 100, QStringLiteral("image/png"), QString());
        klipper.addData(QStringLiteral("c1"), QStringLiteral("image/png"), QStringLiteral("d1"), bytes);
        // Text with a picture of itself, as office apps copy it, is text.
        klipper.add(QStringLiteral("c2"), 90, QStringLiteral("text/plain,image/png"), QStringLiteral("cells"));
        klipper.addData(QStringLiteral("c2"), QStringLiteral("image/png"), QStringLiteral("d2"), bytes);

        PlasmaClipboard c(dir.path());
        c.setEnabled(true);
        QCOMPARE(c.items().size(), 2);
        QCOMPARE(at(c, 0, "kind").toString(), QStringLiteral("image"));
        QCOMPARE(at(c, 0, "width").toInt(), 12);
        QCOMPARE(at(c, 0, "height").toInt(), 7);
        QCOMPARE(QUrl(at(c, 0, "image").toString()).toLocalFile(), dir.filePath(QStringLiteral("data/c1/d1")));
        QCOMPARE(at(c, 1, "kind").toString(), QStringLiteral("text"));

        const std::unique_ptr<QMimeData> mime(c.mimeFor(QStringLiteral("c1")));
        QVERIFY(mime);
        QCOMPARE(mime->data(QStringLiteral("image/png")), bytes);
    }

    void testCopiesEveryFormat()
    {
        QTemporaryDir dir;
        FakeKlipper klipper(dir.path());
        klipper.add(QStringLiteral("e1"), 100, QStringLiteral("text/plain,text/html"), QStringLiteral("bold"));
        klipper.addData(QStringLiteral("e1"), QStringLiteral("text/plain"), QStringLiteral("f1"), "bold");
        klipper.addData(QStringLiteral("e1"), QStringLiteral("text/html"), QStringLiteral("f2"), "<b>bold</b>");
        klipper.add(QStringLiteral("e2"), 90, QStringLiteral("text/plain"), QStringLiteral("no files"));
        PlasmaClipboard c(dir.path());
        c.setEnabled(true);
        const std::unique_ptr<QMimeData> rich(c.mimeFor(QStringLiteral("e1")));
        QVERIFY(rich);
        QCOMPARE(rich->text(), QStringLiteral("bold"));
        QCOMPARE(rich->data(QStringLiteral("text/html")), QByteArray("<b>bold</b>"));
        const std::unique_ptr<QMimeData> plain(c.mimeFor(QStringLiteral("e2")));
        QVERIFY(plain);
        QCOMPARE(plain->text(), QStringLiteral("no files"));
        QVERIFY(!c.mimeFor(QStringLiteral("gone")));
        QVERIFY(!c.mimeFor(QStringLiteral("' OR 1=1 --")));
    }

    void testStaysInsidePlasmasFolder()
    {
        QTemporaryDir dir;
        QFile secret(dir.filePath(QStringLiteral("secret")));
        QVERIFY(secret.open(QIODevice::WriteOnly));
        secret.write("secret");
        secret.close();
        const QString klipperDir = dir.filePath(QStringLiteral("klipper"));
        FakeKlipper klipper(klipperDir);
        klipper.add(QStringLiteral("a1"), 100, QStringLiteral("text/plain"), QStringLiteral("text"));
        QDir().mkpath(klipperDir + QStringLiteral("/data/a1"));
        klipper.run(QStringLiteral("INSERT INTO aux VALUES ('a1', 'text/x-evil', '../../../secret')"));
        klipper.add(QStringLiteral("../.."), 90, QStringLiteral("image/png"), QString());
        klipper.run(QStringLiteral("INSERT INTO aux VALUES ('../..', 'image/png', 'secret')"));
        // The paths do lead to the file, so only the check stands in the way.
        QVERIFY(QFile::exists(klipperDir + QStringLiteral("/data/a1/../../../secret")));

        PlasmaClipboard c(klipperDir);
        c.setEnabled(true);
        QCOMPARE(c.items().size(), 1);
        const std::unique_ptr<QMimeData> mime(c.mimeFor(QStringLiteral("a1")));
        QVERIFY(mime);
        QVERIFY(!mime->hasFormat(QStringLiteral("text/x-evil")));
        QCOMPARE(mime->text(), QStringLiteral("text"));
    }

    void testOlderAndUnknownLayouts()
    {
        {
            QTemporaryDir dir;
            FakeKlipper klipper(dir.path(), false);
            klipper.add(QStringLiteral("a1"), 100, QStringLiteral("text/plain"), QStringLiteral("no pins"));
            PlasmaClipboard c(dir.path());
            c.setEnabled(true);
            QCOMPARE(c.items().size(), 1);
            QCOMPARE(at(c, 0, "pinned").toBool(), false);
        }
        // Not a database at all. It's still Plasma's, so the island doesn't go back to saving copies itself.
        QTemporaryDir dir;
        QFile file(dir.filePath(QStringLiteral("history3.sqlite")));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write("something else entirely");
        file.close();
        PlasmaClipboard c(dir.path());
        c.setEnabled(true);
        QVERIFY(c.active());
        QVERIFY(c.items().isEmpty());
    }

    void testAppearsLater()
    {
        QTemporaryDir dir;
        const QString klipperDir = dir.filePath(QStringLiteral("klipper"));
        PlasmaClipboard c(klipperDir);
        c.setEnabled(true);
        QVERIFY(!c.available());
        QVERIFY(!c.active());
        FakeKlipper klipper(klipperDir);
        klipper.add(QStringLiteral("a1"), 100, QStringLiteral("text/plain"), QStringLiteral("hello"));
        QTRY_VERIFY(c.active());
        QTRY_COMPARE(c.items().size(), 1);
    }
};

QTEST_MAIN(TestPlasmaClipboard)
#include "tst_plasmaclipboard.moc"
