#include "networkpopup.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QTest>

class TestNetworkPopup : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testOwnsOnlyItsOwnWhileOpen()
    {
        // Prints nothing and waits, like the widget.
        NetworkPopup popup(QStringLiteral("sleep"), {QStringLiteral("30")});
        QDBusInterface asked(QDBusConnection::sessionBus().baseService(), QStringLiteral("/NetworkPopup"),
                             QStringLiteral("io.github.alnyz.DynamicIsland.NetworkPopup"));
        QVERIFY(asked.isValid());
        QVERIFY(!popup.owns(0));
        QVERIFY(!popup.owns(int(QCoreApplication::applicationPid())));

        popup.toggle();
        int pid = 0;
        // The child's pid isn't public, so it's looked up the way the KWin script learns it: from outside.
        QTRY_VERIFY([&] {
            QProcess pgrep;
            pgrep.start(QStringLiteral("pgrep"), {QStringLiteral("-P"), QString::number(QCoreApplication::applicationPid()), QStringLiteral("-x"), QStringLiteral("sleep")});
            pgrep.waitForFinished();
            pid = pgrep.readAllStandardOutput().trimmed().toInt();
            return pid > 0;
        }());
        QVERIFY(popup.owns(pid));
        QCOMPARE(QDBusReply<bool>(asked.call(QStringLiteral("owns"), pid)).value(), true);
        QCOMPARE(QDBusReply<bool>(asked.call(QStringLiteral("owns"), pid + 1)).value(), false);

        // A second press closes it.
        popup.toggle();
        QTRY_VERIFY(!popup.owns(pid));
        QCOMPARE(QDBusReply<bool>(asked.call(QStringLiteral("owns"), pid)).value(), false);
    }
};

QTEST_GUILESS_MAIN(TestNetworkPopup)
#include "tst_networkpopup.moc"
