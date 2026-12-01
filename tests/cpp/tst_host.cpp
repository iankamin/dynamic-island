#include "hostservice.h"
#include "plasmahelper.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QSignalSpy>
#include <QTest>

// Runs on a session bus of its own (see CMakeLists.txt).
class TestHost : public QObject
{
    Q_OBJECT

    const QString m_direct = QStringLiteral("org.freedesktop.Notifications");
    const QString m_portal = QStringLiteral("org.freedesktop.impl.portal.desktop.plasmanotify");

private Q_SLOTS:
    void initTestCase()
    {
        const auto owner = QDBusConnection::sessionBus().interface()->serviceOwner(m_direct);
        QVERIFY2(!owner.isValid(), "this isn't a session bus of its own");
    }

    void testSwitchCommand()
    {
        const auto command = [](const QString &terminal, bool toIsland) {
            return HostService::switchCommand(terminal, QStringLiteral("/a b/s.sh"), toIsland, QStringLiteral("/bin/island"));
        };
        const auto cmd = command(QStringLiteral("/usr/bin/foot"), true);
        QCOMPARE(cmd.first(), QStringLiteral("systemd-run"));
        QVERIFY(cmd.contains(QStringLiteral("/usr/bin/foot")));
        QVERIFY(cmd.last().startsWith(QStringLiteral("'bash' '/a b/s.sh' 'enable' '/bin/island'; ")));
        QVERIFY(command(QStringLiteral("/usr/bin/foot"), false).last().contains(QStringLiteral(" 'disable' ")));
        QVERIFY(command(QString(), true).isEmpty());
    }

    void testStates()
    {
        const QString none, island = QStringLiteral("island"), plasma = QStringLiteral("plasma"), other = QStringLiteral("other");
        const auto state = &HostService::stateFor;
        QCOMPARE(state(false, false, plasma, plasma), QStringLiteral("off"));
        QCOMPARE(state(false, true, none, none), QStringLiteral("off"));
        QCOMPARE(state(true, false, none, none), QStringLiteral("ready"));
        QCOMPARE(state(true, false, island, island), QStringLiteral("active"));
        // Never half of them.
        QCOMPARE(state(true, false, plasma, none), QStringLiteral("waiting"));
        QCOMPARE(state(true, false, none, plasma), QStringLiteral("waiting"));
        QCOMPARE(state(true, false, other, other), QStringLiteral("waiting"));
        // Plasma took the direct ones; the portal's stay with the island until it lets go.
        QCOMPARE(state(true, true, plasma, island), QStringLiteral("lost"));
        QCOMPARE(state(true, true, none, none), QStringLiteral("lost"));
        QCOMPARE(state(true, true, island, island), QStringLiteral("active"));
    }

    void testFollowsTheBus()
    {
        HostService host;
        QCOMPARE(host.state(), QStringLiteral("off"));
        host.setWanted(true);
        QCOMPARE(host.state(), QStringLiteral("ready"));

        auto elsewhere = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("elsewhere"));
        QVERIFY(elsewhere.registerService(m_direct));
        QTRY_COMPARE(host.state(), QStringLiteral("waiting"));
        QCOMPARE(host.direct(), QStringLiteral("other"));
        QVERIFY(elsewhere.unregisterService(m_direct));
        QTRY_COMPARE(host.state(), QStringLiteral("ready"));

        // As the library does: one that Plasma may take, one that it can't.
        auto *bus = QDBusConnection::sessionBus().interface();
        bus->registerService(m_direct, QDBusConnectionInterface::DontQueueService, QDBusConnectionInterface::AllowReplacement);
        bus->registerService(m_portal);
        QTRY_COMPARE(host.state(), QStringLiteral("active"));
        elsewhere.interface()->registerService(m_direct, QDBusConnectionInterface::ReplaceExistingService, QDBusConnectionInterface::DontAllowReplacement);
        QTRY_COMPARE(host.state(), QStringLiteral("lost"));
        QCOMPARE(host.portal(), QStringLiteral("island"));
        host.release();
        QTRY_COMPARE(host.portal(), QString());
        QVERIFY(elsewhere.registerService(m_portal));
        QTRY_COMPARE(host.portal(), QStringLiteral("other"));
        // It doesn't give up what isn't its own.
        host.release();
        QCOMPARE(host.direct(), QStringLiteral("other"));
        elsewhere = QDBusConnection(QString());
        QDBusConnection::disconnectFromBus(QStringLiteral("elsewhere"));
        QTRY_COMPARE(host.direct(), QString());
        // Not claimed again by itself: the library can't be started twice.
        QCOMPARE(host.state(), QStringLiteral("lost"));
    }

    void testSystemSettingsPage()
    {
        const auto arguments = [](const char *entry, const char *service, const char *event) {
            return HostService::kdeSettingsArguments(QLatin1String(entry), QLatin1String(service), QLatin1String(event)).join(QLatin1Char('|'));
        };
        // As KDE's library starts it.
        QCOMPARE(arguments("org.kde.spectacle", "spectacle", "newScreenshotSaved"),
                 QStringLiteral("kcm_notifications|--args|--desktop-entry org.kde.spectacle --notifyrc spectacle --event-id newScreenshotSaved"));
        QCOMPARE(arguments("app.zen_browser.zen", "", ""), QStringLiteral("kcm_notifications|--args|--desktop-entry app.zen_browser.zen"));
        QCOMPARE(arguments("", "networkmanagement", "ConnectionActivated"), QStringLiteral("kcm_notifications|--args|--notifyrc networkmanagement --event-id ConnectionActivated"));
        QCOMPARE(arguments("", "", ""), QStringLiteral("kcm_notifications"));
        // Apps choose these, so they can't be more than a name: no other options, variables or paths.
        for (const char *bad : {"--other", "-x", "a b", "a --other", "\"a\"", "$HOME", "%h", "../a", "a/b", "a;b", "a\nb", "`a`"})
            QVERIFY2(arguments(bad, bad, bad) == QStringLiteral("kcm_notifications"), bad);
        QCOMPARE(arguments("org.kde.spectacle", "a b", "ok"), QStringLiteral("kcm_notifications|--args|--desktop-entry org.kde.spectacle --event-id ok"));
    }

    void testHelperMessages()
    {
        const auto jobs = PlasmaHelper::parse(QStringLiteral(R"({"protocol":1,"jobs":[{"id":"3","canPause":true,"canCancel":true,"paused":false},{"id":"4","canCancel":true},{"canPause":true}]})"));
        QVERIFY(jobs);
        QCOMPARE(jobs->size(), 2);
        QCOMPARE(jobs->value(QStringLiteral("3")).toMap().value(QStringLiteral("canPause")).toBool(), true);
        QCOMPARE(jobs->value(QStringLiteral("4")).toMap().value(QStringLiteral("canPause")).toBool(), false);
        QVERIFY(PlasmaHelper::parse(QStringLiteral(R"({"protocol":1,"jobs":[]})")));
        // Another version's, or not a message at all.
        for (const char *bad : {R"({"protocol":2,"jobs":[]})", R"({"jobs":[]})", R"({"protocol":1})", "[]", "", "nonsense"})
            QVERIFY2(!PlasmaHelper::parse(QLatin1String(bad)), bad);
    }

    void testHelper()
    {
        const QString service = QStringLiteral("test.island"), path = QStringLiteral("/PlasmaHelper"), iface = QStringLiteral("io.github.alnyz.DynamicIsland.PlasmaHelper");
        QVERIFY(QDBusConnection::sessionBus().registerService(service));
        PlasmaHelper helper;
        QSignalSpy asked(&helper, &PlasmaHelper::jobAction);
        QVERIFY(!helper.connected());
        helper.control(QStringLiteral("3"), QStringLiteral("cancel"));
        QCOMPARE(asked.count(), 0);

        auto widget = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("widget"));
        const auto send = [&](const char *json) {
            auto message = QDBusMessage::createMethodCall(service, path, iface, QStringLiteral("update"));
            message << QString::fromLatin1(json);
            widget.send(message);
        };
        send(R"({"protocol":1,"jobs":[{"id":"3","canPause":true,"canCancel":false,"paused":false}]})");
        QTRY_VERIFY(helper.connected());
        QCOMPARE(helper.jobs().keys(), QStringList{QStringLiteral("3")});
        // Only what the job allows, and only jobs there are.
        helper.control(QStringLiteral("3"), QStringLiteral("pause"));
        helper.control(QStringLiteral("3"), QStringLiteral("cancel"));
        helper.control(QStringLiteral("3"), QStringLiteral("other"));
        helper.control(QStringLiteral("9"), QStringLiteral("pause"));
        QCOMPARE(asked.count(), 1);
        QCOMPARE(asked.first().at(0).toString(), QStringLiteral("3"));
        QCOMPARE(asked.first().at(1).toString(), QStringLiteral("pause"));

        // A message it can't use, and Plasma closing: no buttons that do nothing.
        send(R"({"protocol":2,"jobs":[]})");
        QTRY_VERIFY(!helper.connected() && helper.jobs().isEmpty());
        send(R"({"protocol":1,"jobs":[{"id":"5","canCancel":true}]})");
        QTRY_VERIFY(helper.connected());
        widget = QDBusConnection(QString());
        QDBusConnection::disconnectFromBus(QStringLiteral("widget"));
        QTRY_VERIFY(!helper.connected() && helper.jobs().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestHost)
#include "tst_host.moc"
