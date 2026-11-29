#include "appconfig.h"

#include <QFile>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

class TestAppConfig : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
    }

    void testCreatesPrivateFile()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath(QStringLiteral("island.conf"));
        AppConfig config(path);
        QCOMPARE(config.path(), path);
        QVERIFY(QFile::exists(path));
        QCOMPARE(QFile::permissions(path) & (QFileDevice::ReadGroup | QFileDevice::ReadOther), QFileDevice::Permissions());
    }

    void testAutostartToggle()
    {
        QTemporaryDir dir;
        AppConfig config(dir.filePath(QStringLiteral("island.conf")));
        const QString entry = AppConfig::autostartPath();
        QFile::remove(entry);
        QCOMPARE(config.autostart(), false);

        config.setAutostart(true);
        QCOMPARE(config.autostart(), true);
        QFile file(entry);
        QVERIFY(file.open(QIODevice::ReadOnly));
        QVERIFY(file.readAll().contains("Exec="));
        file.close();

        config.setAutostart(false);
        QCOMPARE(config.autostart(), false);
        QVERIFY(!QFile::exists(entry));
    }

    void testIconFollowsAccent()
    {
        QFile source(QStringLiteral(":/icons/dynamic-island.svg"));
        QVERIFY(source.open(QIODevice::ReadOnly));
        const QByteArray svg = source.readAll();
        // Only the pill is in the accent; the rest follows KDE's text colour.
        QCOMPARE(svg.count("#0a84ff"), 1);
        QCOMPARE(svg.count("class=\"ColorScheme-Text\""), 2);
        const QByteArray red = AppConfig::tintIcon(svg, QColor(QStringLiteral("#AA0000")));
        QCOMPARE(red.count("#aa0000"), 1);
        QVERIFY(!red.contains("#0a84ff"));
        QCOMPARE(AppConfig::tintIcon(svg, QColor()), svg);

        QTemporaryDir dir;
        AppConfig config(dir.filePath(QStringLiteral("island.conf")));
        QFile::remove(AppConfig::iconPath());
        QVERIFY(config.writeIcon(QColor(QStringLiteral("#aa0000"))));
        // The same colour again leaves the file alone.
        QVERIFY(!config.writeIcon(QColor(QStringLiteral("#aa0000"))));
        QFile written(AppConfig::iconPath());
        QVERIFY(written.open(QIODevice::ReadOnly));
        QCOMPARE(written.readAll(), red);
        written.close();
        QVERIFY(config.writeIcon(QColor(QStringLiteral("#55ffff"))));
        QFile::remove(AppConfig::iconPath());
    }
};

QTEST_GUILESS_MAIN(TestAppConfig)
#include "tst_appconfig.moc"
