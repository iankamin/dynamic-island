#include "powerprofiles.h"

#include <QDBusConnection>
#include <QDBusContext>
#include <QSignalSpy>
#include <QTest>

class FakePower : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.Solid.PowerManagement.Actions.PowerProfile")
public:
    QString current = QStringLiteral("power-saver");
    QStringList choices{QStringLiteral("power-saver"), QStringLiteral("balanced"), QStringLiteral("performance")};
    QStringList asked;
    bool refuse = false;

public Q_SLOTS:
    QString currentProfile() { return current; }
    QStringList profileChoices() { return choices; }
    void setProfile(const QString &profile)
    {
        asked << profile;
        if (refuse) {
            sendErrorReply(QDBusError::AccessDenied, QStringLiteral("no"));
            return;
        }
        current = profile;
        Q_EMIT currentProfileChanged(profile);
    }

Q_SIGNALS:
    void currentProfileChanged(const QString &profile);
    void profileChoicesChanged(const QStringList &choices);
};

class TestPowerProfiles : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testNext()
    {
        const QStringList all{QStringLiteral("power-saver"), QStringLiteral("balanced"), QStringLiteral("performance")};
        QCOMPARE(PowerProfiles::next(all, all[0]), all[1]);
        QCOMPARE(PowerProfiles::next(all, all[1]), all[2]);
        QCOMPARE(PowerProfiles::next(all, all[2]), all[0]);
        // Some computers have no performance profile.
        QCOMPARE(PowerProfiles::next(all.mid(0, 2), all[1]), all[0]);
        QCOMPARE(PowerProfiles::next(all, QStringLiteral("other")), all[0]);
        QCOMPARE(PowerProfiles::next({}, QString()), QString());
        QCOMPARE(PowerProfiles::next(all.mid(0, 1), all[0]), QString());
    }

    void testFollowsAndSwitches()
    {
        PowerProfiles profiles;
        QSignalSpy failed(&profiles, &PowerProfiles::failed);
        QTest::qWait(50);
        // Nothing to ask yet: a click does nothing.
        QVERIFY(!profiles.available());
        profiles.cycle();
        QCOMPARE(profiles.profile(), QString());

        FakePower power;
        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("power"));
        QVERIFY(bus.registerObject(QStringLiteral("/org/kde/Solid/PowerManagement/Actions/PowerProfile"), &power,
                                   QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.Solid.PowerManagement")));
        QTRY_COMPARE(profiles.profile(), QStringLiteral("power-saver"));
        QTRY_VERIFY(profiles.available());

        // Once around, in order.
        for (const char *expected : {"balanced", "performance", "power-saver"}) {
            profiles.cycle();
            QCOMPARE(profiles.profile(), QLatin1String(expected));
            QTRY_COMPARE(power.current, QLatin1String(expected));
        }
        QCOMPARE(power.asked.size(), 3);

        // Changed elsewhere in Plasma.
        power.setProfile(QStringLiteral("performance"));
        QTRY_COMPARE(profiles.profile(), QStringLiteral("performance"));

        // Refused: back to the one that's really on.
        power.refuse = true;
        profiles.cycle();
        QTRY_COMPARE(failed.count(), 1);
        QTRY_COMPARE(profiles.profile(), QStringLiteral("performance"));

        // Plasma's power service goes away.
        QVERIFY(bus.unregisterService(QStringLiteral("org.kde.Solid.PowerManagement")));
        QTRY_VERIFY(!profiles.available());
        QCOMPARE(profiles.profile(), QString());
    }
};

QTEST_GUILESS_MAIN(TestPowerProfiles)
#include "tst_powerprofiles.moc"
