#include "appnotifysettings.h"

#include <KConfig>
#include <QDBusConnection>
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

// On a session bus of its own (see CMakeLists.txt), as changes are announced on it, and with
// folders of its own, so that the real settings are never read or changed.
class TestAppNotifySettings : public QObject
{
    Q_OBJECT

    std::unique_ptr<QTemporaryDir> m_dir;
    QStringList m_reparsed;

    void write(const QString &name, const QByteArray &text)
    {
        const QString path = m_dir->filePath(name);
        QDir().mkpath(QFileInfo(path).path());
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(text);
    }
    QString read(const QString &name)
    {
        QFile f(m_dir->filePath(QStringLiteral("config/") + name));
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
    }
    static QVariantMap event(const QVariantMap &values, const char *id)
    {
        for (const QVariant &e : values.value(QStringLiteral("events")).toList()) {
            if (e.toMap().value(QStringLiteral("id")) == QLatin1String(id))
                return e.toMap();
        }
        return {};
    }
    static bool on(const QVariantMap &values, const char *what) { return values.value(QLatin1String(what)).toBool(); }

public Q_SLOTS:
    void reparsed(const QString &name) { m_reparsed << name; }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY2(!qEnvironmentVariable("DBUS_SESSION_BUS_ADDRESS").contains(QStringLiteral("/run/user/")), "this is the real session bus");
        QVERIFY(QDBusConnection::sessionBus().connect(QString(), QStringLiteral("/Config"), QStringLiteral("org.kde.knotification"),
                                                      QStringLiteral("reparseConfiguration"), this, SLOT(reparsed(QString))));
    }
    void init()
    {
        m_dir = std::make_unique<QTemporaryDir>();
        QVERIFY(m_dir->isValid());
        m_reparsed.clear();
        qputenv("XDG_CONFIG_HOME", m_dir->filePath(QStringLiteral("config")).toUtf8());
        qputenv("XDG_CONFIG_DIRS", m_dir->filePath(QStringLiteral("etc")).toUtf8());
        qputenv("XDG_DATA_HOME", m_dir->filePath(QStringLiteral("data")).toUtf8());
        qputenv("XDG_DATA_DIRS", m_dir->filePath(QStringLiteral("usr")).toUtf8());
        QVERIFY(QDir().mkpath(m_dir->filePath(QStringLiteral("config"))));
        // Like the ones that come with Plasma.
        write(QStringLiteral("etc/plasmanotifyrc"), "[Applications][@other]\nShowInHistory=false\nShowBadges=false\n\n[Applications][org.example.power]\nShowPopupsInDndMode=true\n");
        write(QStringLiteral("usr/applications/org.example.app.desktop"), "[Desktop Entry]\nType=Application\nName=App\n");
        write(QStringLiteral("usr/knotifications6/app.notifyrc"),
              "[Global]\nName=The App\nDesktopEntry=org.example.app\n\n[Event/zz]\nName=A first\nAction=Popup\n\n"
              "[Event/aa]\nName=B second\nAction=Sound|Popup\nSound=dialog-error-serious\n\n[Event/none]\nName=C third\nAction=None\n\n[Event/task]\nName=D fourth\nAction=Popup|Taskbar\n\n[Context/x]\nName=no\n");
        write(QStringLiteral("usr/knotifications6/power.notifyrc"), "[Global]\nName=Power\n\n[Event/low]\nName=Low\nAction=Popup\n");
        write(QStringLiteral("usr/knotifications6/plasma_workspace.notifyrc"), "[Global]\nName=Plasma\n\n[Event/notification]\nName=Any\nAction=Popup\n");
        write(QStringLiteral("usr/sounds/ocean/index.theme"), "[Sound Theme]\nName=Ocean\nInherits=base\n");
        write(QStringLiteral("usr/sounds/ocean/stereo/bell.oga"), "x");
        write(QStringLiteral("usr/sounds/ocean/stereo/bell.oga.license"), "x");
        write(QStringLiteral("usr/sounds/base/stereo/dialog-error.ogg"), "x");
        write(QStringLiteral("usr/sounds/freedesktop/stereo/bell.oga"), "x");
        write(QStringLiteral("usr/sounds/Old-Sound.ogg"), "x");
    }

    void testAnApp()
    {
        AppNotifySettings s;
        const QString app = QStringLiteral("org.example.app");
        QSignalSpy changed(&s, &AppNotifySettings::changed);
        // The same whether it says where its events are or not.
        for (const QString &service : {QStringLiteral("app"), QString()}) {
            const QVariantMap v = s.load(app, service);
            QVERIFY(on(v, "known") && on(v, "popups") && !on(v, "dnd") && on(v, "history") && on(v, "badges") && on(v, "hasBadges") && !on(v, "other"));
            QCOMPARE(v.value(QStringLiteral("name")).toString(), QStringLiteral("The App"));
            QCOMPARE(v.value(QStringLiteral("service")).toString(), QStringLiteral("app"));
            // By name, and only events.
            QStringList names;
            for (const QVariant &e : v.value(QStringLiteral("events")).toList())
                names << e.toMap().value(QStringLiteral("name")).toString();
            QCOMPARE(names, QStringList({QStringLiteral("A first"), QStringLiteral("B second"), QStringLiteral("C third"), QStringLiteral("D fourth")}));
        }
        // Reading changes nothing.
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QString());

        s.set(app, QString(), QStringLiteral("popups"), false);
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QStringLiteral("[Applications][org.example.app]\nShowPopups=false"));
        QVERIFY(!on(s.load(app, QString()), "popups"));
        s.set(app, QString(), QStringLiteral("dnd"), true);
        s.set(app, QString(), QStringLiteral("badges"), false);
        s.set(app, QString(), QStringLiteral("history"), false);
        const QVariantMap v = s.load(app, QStringLiteral("app"));
        QVERIFY(on(v, "dnd") && !on(v, "badges") && !on(v, "history"));
        QCOMPARE(changed.count(), 4);
        // Back to how it was: nothing is left behind.
        s.set(app, QString(), QStringLiteral("popups"), true);
        s.set(app, QString(), QStringLiteral("dnd"), false);
        s.set(app, QString(), QStringLiteral("badges"), true);
        s.set(app, QString(), QStringLiteral("history"), true);
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QString());
        s.set(app, QString(), QStringLiteral("Seen"), true);
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QString());
    }

    void testSystemDefaultsCount()
    {
        AppNotifySettings s;
        // Apps KDE can't tell apart share theirs, and aren't kept unless that's turned on.
        QVariantMap v = s.load(QString(), QString());
        QVERIFY(on(v, "known") && on(v, "other") && on(v, "popups") && !on(v, "history") && !on(v, "hasBadges"));
        QVERIFY(v.value(QStringLiteral("events")).toList().isEmpty());
        s.set(QString(), QString(), QStringLiteral("history"), true);
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QStringLiteral("[Applications][@other]\nShowInHistory=true"));
        s.set(QString(), QString(), QStringLiteral("badges"), true);
        s.set(QString(), QString(), QStringLiteral("history"), false);
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QString());
    }

    void testAService()
    {
        AppNotifySettings s;
        const QString entry = QStringLiteral("org.example.power"), service = QStringLiteral("power");
        QVERIFY(on(s.load(entry, service), "dnd"));
        // System Settings has it as a service.
        s.set(entry, service, QStringLiteral("popups"), false);
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QStringLiteral("[Services][power]\nShowPopups=false"));
        // Off in either is off, so turning it on takes both.
        write(QStringLiteral("config/plasmanotifyrc"), "[Applications][org.example.power]\nShowPopups=false\n");
        QVERIFY(!on(s.load(entry, service), "popups"));
        s.set(entry, service, QStringLiteral("popups"), true);
        QVERIFY(on(s.load(entry, service), "popups"));
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QString());
        // And on in either is on during do not disturb, so turning it off takes both.
        s.set(entry, service, QStringLiteral("dnd"), false);
        QVERIFY(!on(s.load(entry, service), "dnd"));
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QStringLiteral("[Applications][org.example.power]\nShowPopupsInDndMode=false"));
        // Without an app, there's only the service.
        QVERIFY(!on(s.load(QString(), service), "other") && !on(s.load(QString(), service), "hasBadges"));
    }

    void testSharedEventsArentAnApps()
    {
        AppNotifySettings s;
        const QString app = QStringLiteral("org.example.app"), shared = QStringLiteral("plasma_workspace");
        QCOMPARE(s.load(app, shared).value(QStringLiteral("service")).toString(), QStringLiteral("app"));
        s.set(app, shared, QStringLiteral("popups"), false);
        QCOMPARE(read(QStringLiteral("plasmanotifyrc")), QStringLiteral("[Applications][org.example.app]\nShowPopups=false"));
        QCOMPARE(s.load(QStringLiteral("org.kde.plasmashell"), shared).value(QStringLiteral("service")).toString(), shared);
    }

    void testEvents()
    {
        AppNotifySettings s;
        const QString app = QStringLiteral("org.example.app"), rc = QStringLiteral("app"), popup = QStringLiteral("Popup"), sound = QStringLiteral("Sound");
        QVariantMap e = event(s.load(app, rc), "aa");
        QVERIFY(on(e, "popup") && on(e, "sound") && !on(e, "soundChanged"));
        QCOMPARE(e.value(QStringLiteral("soundName")).toString(), QStringLiteral("dialog-error-serious"));

        s.setAction(rc, QStringLiteral("aa"), sound, false);
        QCOMPARE(read(QStringLiteral("app.notifyrc")), QStringLiteral("[Event/aa]\nAction=Popup"));
        QTRY_COMPARE(m_reparsed, QStringList{rc});
        s.setAction(rc, QStringLiteral("aa"), popup, false);
        QCOMPARE(read(QStringLiteral("app.notifyrc")), QStringLiteral("[Event/aa]\nAction=None"));
        e = event(s.load(app, rc), "aa");
        QVERIFY(!on(e, "popup") && !on(e, "sound"));
        // As it was, though not in the same order: nothing is left.
        s.setAction(rc, QStringLiteral("aa"), popup, true);
        s.setAction(rc, QStringLiteral("aa"), sound, true);
        QCOMPARE(read(QStringLiteral("app.notifyrc")), QString());
        // From nothing, and what it doesn't know stays.
        s.setAction(rc, QStringLiteral("none"), popup, true);
        s.setAction(rc, QStringLiteral("task"), sound, true);
        QVERIFY(read(QStringLiteral("app.notifyrc")).contains(QStringLiteral("[Event/none]\nAction=Popup")));
        QVERIFY(read(QStringLiteral("app.notifyrc")).contains(QStringLiteral("[Event/task]\nAction=Popup|Sound|Taskbar")));
        s.setAction(rc, QStringLiteral("none"), popup, false);
        s.setAction(rc, QStringLiteral("task"), sound, false);
        QCOMPARE(read(QStringLiteral("app.notifyrc")), QString());

        s.setSound(rc, QStringLiteral("aa"), QStringLiteral("file:///tmp/a b.ogg"));
        e = event(s.load(app, rc), "aa");
        QVERIFY(on(e, "soundChanged"));
        QCOMPARE(e.value(QStringLiteral("soundName")).toString(), QStringLiteral("file:///tmp/a b.ogg"));
        s.setSound(rc, QStringLiteral("aa"), QString());
        QCOMPARE(read(QStringLiteral("app.notifyrc")), QString());
        s.setSound(rc, QStringLiteral("aa"), QStringLiteral("bell"));
        s.setSound(rc, QStringLiteral("aa"), QStringLiteral("dialog-error-serious"));
        QCOMPARE(read(QStringLiteral("app.notifyrc")), QString());
    }

    void testOnlyWhatThereIsCanBeChanged()
    {
        AppNotifySettings s;
        write(QStringLiteral("usr/secret.notifyrc"), "[Global]\nName=x\n\n[Event/e]\nAction=Popup\n");
        QSignalSpy changed(&s, &AppNotifySettings::changed);
        // Apps choose these names.
        for (const char *bad : {"../secret", "/etc/x", "..", ".hidden", "a/b", "missing", ""}) {
            const QString service = QLatin1String(bad);
            QVERIFY2(s.load(QString(), service).value(QStringLiteral("service")).toString().isEmpty(), bad);
            s.setAction(service, QStringLiteral("e"), QStringLiteral("Popup"), false);
            s.setSound(service, QStringLiteral("e"), QStringLiteral("bell"));
        }
        s.setAction(QStringLiteral("app"), QStringLiteral("missing"), QStringLiteral("Popup"), true);
        s.setAction(QStringLiteral("app"), QStringLiteral("aa"), QStringLiteral("Execute"), true);
        s.setSound(QStringLiteral("app"), QStringLiteral("missing"), QStringLiteral("bell"));
        QCOMPARE(changed.count(), 0);
        QVERIFY(QDir(m_dir->filePath(QStringLiteral("config"))).entryList(QDir::Files).isEmpty());
        // One that isn't installed, or that KDE hasn't seen.
        QVERIFY(!on(s.load(QStringLiteral("org.example.gone"), QString()), "known"));
        QVERIFY(!on(s.load(QStringLiteral("../applications/org.example.app"), QString()), "known"));
        write(QStringLiteral("config/plasmanotifyrc"), "[Applications][org.example.gone]\nSeen=true\n");
        QVERIFY(on(s.load(QStringLiteral("org.example.gone"), QString()), "known"));
    }

    void testSounds()
    {
        AppNotifySettings s;
        QCOMPARE(s.sounds(), QStringList({QStringLiteral("bell"), QStringLiteral("dialog-error")}));
        const auto usr = [this](const char *name) { return m_dir->filePath(QStringLiteral("usr/sounds/") + QLatin1String(name)); };
        QCOMPARE(AppNotifySettings::soundFile(QStringLiteral("bell")), usr("ocean/stereo/bell.oga"));
        QCOMPARE(AppNotifySettings::soundFile(QStringLiteral("dialog-error-serious")), usr("base/stereo/dialog-error.ogg"));
        QCOMPARE(AppNotifySettings::soundFile(QStringLiteral("Old-Sound.ogg")), usr("Old-Sound.ogg"));
        QCOMPARE(AppNotifySettings::soundFile(QStringLiteral("file://") + usr("Old-Sound.ogg")), usr("Old-Sound.ogg"));
        QCOMPARE(AppNotifySettings::soundFile(usr("Old-Sound.ogg")), usr("Old-Sound.ogg"));
        for (const char *none : {"", "missing", "/missing.ogg", "../secret", "https://example.org/a.ogg"})
            QVERIFY2(AppNotifySettings::soundFile(QLatin1String(none)).isEmpty(), none);
        write(QStringLiteral("config/kdeglobals"), "[Sounds]\nTheme=freedesktop\n");
        QCOMPARE(AppNotifySettings::soundFile(QStringLiteral("bell")), usr("freedesktop/stereo/bell.oga"));
    }
};

QTEST_GUILESS_MAIN(TestAppNotifySettings)
#include "tst_appnotifysettings.moc"
