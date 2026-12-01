#include "islandupdater.h"
#include "islandversion.h"

#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

// A fake GitHub ("remote"), the developer who pushes to it ("dev") and the user's checkout ("source").
class TestIslandUpdater : public QObject
{
    Q_OBJECT

    const QString m_script = QStringLiteral(ISLAND_SOURCE_DIR "/data/update.sh");
    std::unique_ptr<QTemporaryDir> m_dir;
    QString m_built;
    // Whether the island runs as a service.
    bool m_service = false;

    QString path(const char *name) const { return m_dir->filePath(QLatin1String(name)); }

    QString git(const char *repo, const QStringList &args)
    {
        QProcess p;
        p.start(QStringLiteral("git"), QStringList{QStringLiteral("-C"), path(repo), QStringLiteral("-c"), QStringLiteral("user.name=Test"),
                                                   QStringLiteral("-c"), QStringLiteral("user.email=test@example.com"),
                                                   QStringLiteral("-c"), QStringLiteral("commit.gpgsign=false")} + args);
        if (!p.waitForFinished() || p.exitCode() != 0)
            qWarning() << args << p.readAllStandardError();
        return QString::fromUtf8(p.readAllStandardOutput()).trimmed();
    }

    static void write(const QString &file, const QByteArray &text)
    {
        QFile f(file);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(text);
    }

    void commit(const char *repo, const char *file, const QString &subject)
    {
        write(path(repo) + QLatin1Char('/') + QLatin1String(file), subject.toUtf8());
        git(repo, {QStringLiteral("add"), QStringLiteral(".")});
        git(repo, {QStringLiteral("commit"), QStringLiteral("-qm"), subject});
    }

    void push(const QString &subject)
    {
        commit("dev", "file", subject);
        git("dev", {QStringLiteral("push"), QStringLiteral("-q"), QStringLiteral("origin"), QStringLiteral("main")});
    }

    void check(IslandUpdater &u)
    {
        u.check();
        QCOMPARE(u.state(), QStringLiteral("checking"));
        QTRY_VERIFY(u.state() != QLatin1String("checking"));
    }

    // Runs the update with stand-ins for what would build, install and restart; returns the exit code.
    int apply(const QByteArray &cmake, QString *log)
    {
        QDir().mkpath(path("bin"));
        QDir().mkpath(path("build"));
        QFile::remove(path("log"));
        const QByteArray note = "#!/bin/sh\necho \"${0##*/} $*\" >> '" + path("log").toUtf8() + "'\n";
        for (const auto &[name, body] : {std::pair<const char *, QByteArray>{"bin/cmake", cmake}, {"bin/pkill", "exit 0"}, {"bin/pgrep", "exit 1"}, {"bin/systemctl", m_service ? "exit 0" : "exit 1"}, {"bin/systemd-run", "exit 0"}}) {
            write(path(name), note + body + "\n");
            QFile::setPermissions(path(name), QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
        }
        QProcess p;
        auto env = QProcessEnvironment::systemEnvironment();
        env.insert(QStringLiteral("PATH"), path("bin") + QLatin1Char(':') + env.value(QStringLiteral("PATH")));
        p.setProcessEnvironment(env);
        p.start(QStringLiteral("bash"), {m_script, QStringLiteral("apply"), path("source"), path("build"), QStringLiteral("/opt/island")});
        if (!p.waitForFinished())
            return -1;
        QFile f(path("log"));
        *log = f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
        return p.exitCode();
    }

private Q_SLOTS:
    void init()
    {
        m_dir = std::make_unique<QTemporaryDir>();
        QVERIFY(m_dir->isValid());
        git("", {QStringLiteral("init"), QStringLiteral("-q"), QStringLiteral("--bare"), QStringLiteral("-b"), QStringLiteral("main"), path("remote")});
        git("", {QStringLiteral("init"), QStringLiteral("-q"), QStringLiteral("-b"), QStringLiteral("main"), path("dev")});
        git("dev", {QStringLiteral("remote"), QStringLiteral("add"), QStringLiteral("origin"), path("remote")});
        push(QStringLiteral("First"));
        git("", {QStringLiteral("clone"), QStringLiteral("-q"), path("remote"), path("source")});
        m_built = git("source", {QStringLiteral("rev-parse"), QStringLiteral("HEAD")});
        QCOMPARE(m_built.size(), 40);
    }

    void testFindsNewCommits()
    {
        IslandUpdater u(path("source"), m_script, m_built);
        QVERIFY(u.supported());
        QCOMPARE(u.version(), m_built.left(7));
        check(u);
        QCOMPARE(u.state(), QStringLiteral("current"));

        push(QStringLiteral("Second"));
        push(QStringLiteral("Third"));
        check(u);
        QCOMPARE(u.state(), QStringLiteral("available"));
        QCOMPARE(u.changes(), (QStringList{QStringLiteral("Third"), QStringLiteral("Second")}));
        QCOMPARE(u.blocked(), QString());

        // Pulled but not built yet: the running build is still the old one.
        git("source", {QStringLiteral("pull"), QStringLiteral("-q"), QStringLiteral("--ff-only")});
        check(u);
        QCOMPARE(u.state(), QStringLiteral("available"));
    }

    void testBlocked()
    {
        IslandUpdater u(path("source"), m_script, m_built);
        push(QStringLiteral("Second"));
        write(path("source/file"), "edited");
        check(u);
        QCOMPARE(u.state(), QStringLiteral("available"));
        QCOMPARE(u.blocked(), QStringLiteral("changes"));
        // Nothing starts while it's blocked.
        u.update(QString());
        QCOMPARE(u.state(), QStringLiteral("available"));

        git("source", {QStringLiteral("checkout"), QStringLiteral("-q"), QStringLiteral("file")});
        commit("source", "mine", QStringLiteral("Mine"));
        check(u);
        QCOMPARE(u.blocked(), QStringLiteral("diverged"));

        git("source", {QStringLiteral("switch"), QStringLiteral("-qc"), QStringLiteral("other")});
        check(u);
        QCOMPARE(u.blocked(), QStringLiteral("branch"));
    }

    void testFailsWithoutRemoteOrCheckout()
    {
        IslandUpdater u(path("source"), m_script, m_built);
        QVERIFY(QDir(path("remote")).removeRecursively());
        check(u);
        QCOMPARE(u.state(), QStringLiteral("failed"));
        QVERIFY(!IslandUpdater(path("missing"), m_script, m_built).supported());
        QVERIFY(!IslandUpdater(path("source"), m_script, QString()).supported());
    }

    void testApply()
    {
        push(QStringLiteral("Second"));
        const QString newest = git("dev", {QStringLiteral("rev-parse"), QStringLiteral("HEAD")});
        QString log;

        // Uncommitted changes: they're kept, and nothing is built.
        write(path("source/file"), "edited");
        QCOMPARE(apply("exit 0", &log), 1);
        QCOMPARE(log, QString());
        QCOMPARE(git("source", {QStringLiteral("rev-parse"), QStringLiteral("HEAD")}), m_built);
        QCOMPARE(git("source", {QStringLiteral("status"), QStringLiteral("--porcelain")}), QStringLiteral("M file"));
        git("source", {QStringLiteral("checkout"), QStringLiteral("-q"), QStringLiteral("file")});

        // A failed build is never installed, and the island isn't restarted.
        QCOMPARE(apply("[ \"$1\" != --build ]", &log), 1);
        QVERIFY(log.contains(QStringLiteral("cmake --build")));
        QVERIFY(!log.contains(QStringLiteral("--install")));
        QVERIFY(!log.contains(QStringLiteral("pkill")));

        // The source moved on, but it can still be tried again.
        QCOMPARE(apply("exit 0", &log), 0);
        QCOMPARE(git("source", {QStringLiteral("rev-parse"), QStringLiteral("HEAD")}), newest);
        const auto install = log.indexOf(QStringLiteral("cmake --install"));
        const auto stop = log.indexOf(QStringLiteral("pkill -x"));
        const auto start = log.indexOf(QStringLiteral("systemd-run --user"));
        QVERIFY2(install > 0 && install < stop && stop < start, qPrintable(log));
        QVERIFY(log.trimmed().endsWith(QStringLiteral("/opt/island")));

        // As a service, that's restarted, and nothing else is started or stopped.
        m_service = true;
        QCOMPARE(apply("exit 0", &log), 0);
        m_service = false;
        QVERIFY2(log.trimmed().endsWith(QStringLiteral("systemctl --user restart dynamic-island.service")), qPrintable(log));
        QVERIFY(log.contains(QStringLiteral("systemctl --user daemon-reload")));
        QVERIFY(!log.contains(QStringLiteral("pkill")) && !log.contains(QStringLiteral("systemd-run")));
    }

    void testTerminalRunsOutsideTheIslandsUnit()
    {
        const auto command = [](const QString &terminal) {
            return IslandUpdater::updateCommand(terminal, QStringLiteral("s"), QStringLiteral("a b"), QStringLiteral("c"), QStringLiteral("d"));
        };
        const auto cmd = command(QStringLiteral("/usr/bin/alacritty"));
        QCOMPARE(cmd.first(), QStringLiteral("systemd-run"));
        QVERIFY(!cmd.contains(QStringLiteral("--scope")));
        QCOMPARE(cmd.mid(cmd.indexOf(QStringLiteral("/usr/bin/alacritty")), 4),
                 (QStringList{QStringLiteral("/usr/bin/alacritty"), QStringLiteral("-e"), QStringLiteral("bash"), QStringLiteral("-c")}));
        QVERIFY(cmd.last().startsWith(QStringLiteral("'bash' 's' 'apply' 'a b' 'c' 'd'; ")));
        QVERIFY(command(QString()).isEmpty());
    }

    void testNoTerminal()
    {
        push(QStringLiteral("Second"));
        IslandUpdater u(path("source"), m_script, m_built);
        check(u);
        QCOMPARE(u.state(), QStringLiteral("available"));
        const QByteArray before = qgetenv("PATH");
        qputenv("PATH", m_dir->path().toLocal8Bit());
        u.update(QStringLiteral("konsole"));
        qputenv("PATH", before);
        QCOMPARE(u.state(), QStringLiteral("noTerminal"));
    }
};

QTEST_GUILESS_MAIN(TestIslandUpdater)
#include "tst_islandupdater.moc"
