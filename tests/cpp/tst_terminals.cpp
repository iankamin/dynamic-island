#include "terminals.h"

#include <QFile>
#include <QProcess>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

// The terminals are stand-ins in a folder of their own, so it doesn't matter which are installed.
class TestTerminals : public QObject
{
    Q_OBJECT

    std::unique_ptr<QTemporaryDir> m_dir;

    QString path(const char *name) const { return m_dir->filePath(QLatin1String(name)); }
    QStringList folders() const { return {m_dir->path()}; }
    void install(const char *name)
    {
        QFile f(path(name));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("#!/bin/sh\n");
        f.close();
        QVERIFY(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
    }

private Q_SLOTS:
    void init() { m_dir = std::make_unique<QTemporaryDir>(); }

    void testNone()
    {
        QCOMPARE(Terminals::find(QString(), folders()), QString());
        QCOMPARE(Terminals::find(QStringLiteral("konsole"), folders()), QString());
        QVERIFY(Terminals::installedIn(folders()).isEmpty());
        // Nothing to run, rather than systemd-run without a program.
        QVERIFY(Terminals::command(QString(), {QStringLiteral("a")}).isEmpty());
        QVERIFY(Terminals::inUnit({}).isEmpty());
        QVERIFY(!Terminals::start({}));
    }

    void testFind()
    {
        // Flatpak's name for Konsole doesn't count.
        install("org.kde.konsole");
        QCOMPARE(Terminals::find(QString(), folders()), QString());
        install("kitty");
        install("alacritty");
        QCOMPARE(Terminals::find(QString(), folders()), path("alacritty"));
        QCOMPARE(Terminals::find(QStringLiteral("kitty"), folders()), path("kitty"));
        // Gone, or not a terminal it knows.
        QCOMPARE(Terminals::find(QStringLiteral("konsole"), folders()), path("alacritty"));
        install("rm");
        QCOMPARE(Terminals::find(QStringLiteral("rm"), folders()), path("alacritty"));
        install("xdg-terminal-exec");
        QCOMPARE(Terminals::find(QString(), folders()), path("xdg-terminal-exec"));

        const QVariantList list = Terminals::installedIn(folders());
        QCOMPARE(list.size(), 3);
        // The first is the one find picks.
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("key")).toString(), QStringLiteral("xdg-terminal-exec"));
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("label")).toString(), QStringLiteral("Alacritty"));
    }

    void testCommands()
    {
        const auto line = [](const char *terminal) {
            return Terminals::command(QLatin1String("/bin/") + QLatin1String(terminal), {QStringLiteral("bash"), QStringLiteral("x")}).join(QLatin1Char(' '));
        };
        QCOMPARE(line("xdg-terminal-exec"), QStringLiteral("/bin/xdg-terminal-exec bash x"));
        QCOMPARE(line("konsole"), QStringLiteral("/bin/konsole --separate -e bash x"));
        QCOMPARE(line("alacritty"), QStringLiteral("/bin/alacritty -e bash x"));
        QCOMPARE(line("kitty"), QStringLiteral("/bin/kitty bash x"));
        QCOMPARE(line("foot"), QStringLiteral("/bin/foot bash x"));
        QCOMPARE(line("ghostty"), QStringLiteral("/bin/ghostty -e bash x"));
        QCOMPARE(line("wezterm"), QStringLiteral("/bin/wezterm start --always-new-process -- bash x"));
        QCOMPARE(line("gnome-terminal"), QStringLiteral("/bin/gnome-terminal -- bash x"));
        QCOMPARE(line("xterm"), QStringLiteral("/bin/xterm -e bash x"));
        QCOMPARE(line("something"), QString());
    }

    void testUnit()
    {
        const QStringList unit = Terminals::inUnit({QStringLiteral("/bin/foot"), QStringLiteral("a b")});
        QCOMPARE(unit.first(), QStringLiteral("systemd-run"));
        // A scope would be started from the island's own unit.
        QVERIFY(!unit.contains(QStringLiteral("--scope")));
        // What ignores the window closing can finish.
        QVERIFY(unit.contains(QStringLiteral("--property=TimeoutStopSec=infinity")));
        QCOMPARE(unit.mid(unit.size() - 2), QStringList({QStringLiteral("/bin/foot"), QStringLiteral("a b")}));
    }

    void testThenWait()
    {
        const QString odd = QStringLiteral("it's a \"b\"; echo no `echo no` \\ *");
        QStringList run = Terminals::thenWait({QStringLiteral("printf"), QStringLiteral("<%s>"), odd, QStringLiteral("two")});
        QVERIFY(!run.join(QString()).contains(QLatin1Char('$')));
        QProcess p;
        const QString program = run.takeFirst();
        p.start(program, run);
        QVERIFY(p.waitForReadyRead());
        // It stays until Enter, also after the program is done.
        QVERIFY(!p.waitForFinished(300));
        p.write("\n");
        QVERIFY(p.waitForFinished());
        QCOMPARE(QString::fromUtf8(p.readAllStandardOutput()).trimmed(), QStringLiteral("<%1><two>").arg(odd));
    }

    void testRefresh()
    {
        const QByteArray before = qgetenv("PATH");
        qputenv("PATH", m_dir->path().toLocal8Bit());
        Terminals t;
        QSignalSpy spy(&t, &Terminals::changed);
        QVERIFY(t.installed().isEmpty());
        t.refresh();
        QCOMPARE(spy.count(), 0);
        install("foot");
        t.refresh();
        qputenv("PATH", before);
        QCOMPARE(spy.count(), 1);
        QCOMPARE(t.installed().size(), 1);
    }
};

QTEST_GUILESS_MAIN(TestTerminals)
#include "tst_terminals.moc"
