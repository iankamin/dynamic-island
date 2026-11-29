#include "systemstatus.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

class TestSystemStatus : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testParseWpctl()
    {
        QCOMPARE(SystemStatus::parseWpctlVolume(QStringLiteral("Volume: 0.45\n")), std::make_optional(std::pair{45, false}));
        QCOMPARE(SystemStatus::parseWpctlVolume(QStringLiteral("Volume: 0.30 [MUTED]\n")), std::make_optional(std::pair{30, true}));
        QCOMPARE(SystemStatus::parseWpctlVolume(QStringLiteral("garbage")), std::nullopt);
    }

    void testChargerChangeIgnoresRoutineReadings()
    {
        // What a battery sends every few seconds, from a real laptop.
        QVERIFY(!SystemStatus::isChargerChange({{QStringLiteral("UpdateTime"), 1}, {QStringLiteral("EnergyRate"), 1.0}, {QStringLiteral("TimeToEmpty"), 1}, {QStringLiteral("Voltage"), 1.0}}));
        QVERIFY(SystemStatus::isChargerChange({{QStringLiteral("Online"), true}}));
        QVERIFY(SystemStatus::isChargerChange({{QStringLiteral("State"), 1}, {QStringLiteral("UpdateTime"), 1}}));
        QVERIFY(SystemStatus::isChargerChange({{QStringLiteral("OnBattery"), false}}));
    }

    void testParseNmcli()
    {
        QCOMPARE(SystemStatus::parseNmcliRadio(QStringLiteral("enabled\n")), true);
        QCOMPARE(SystemStatus::parseNmcliRadio(QStringLiteral("disabled\n")), false);
    }

    void testParseBluetooth()
    {
        const auto on = QStringLiteral("Controller 00:11:22:33:44:55 (public)\n\tName: laptop\n\tPowered: yes\n\tDiscoverable: no\n");
        const auto off = QStringLiteral("Controller 00:11:22:33:44:55 (public)\n\tPowered: no\n");
        QCOMPARE(SystemStatus::parseBluetoothPowered(on), true);
        QCOMPARE(SystemStatus::parseBluetoothPowered(off), false);
        QCOMPARE(SystemStatus::parseBluetoothPowered(QString()), false);
    }

    void testParseBattery()
    {
        QCOMPARE(SystemStatus::parseBattery(QStringLiteral("80\n"), QStringLiteral("Charging\n")), (std::pair{80, true}));
        QCOMPARE(SystemStatus::parseBattery(QStringLiteral("100\n"), QStringLiteral("Full\n")), (std::pair{100, true}));
        QCOMPARE(SystemStatus::parseBattery(QStringLiteral("37\n"), QStringLiteral("Discharging\n")), (std::pair{37, false}));
        QCOMPARE(SystemStatus::parseBattery(QStringLiteral("80\n"), QStringLiteral("Not charging\n")), (std::pair{80, true}));
    }

    void testMinutesLeft()
    {
        // 30 Wh left at 15 W: two hours.
        QCOMPARE(SystemStatus::minutesLeft(QStringLiteral("Discharging"), 30000000, 57000000, 15000000), 120);
        // 27 Wh to go at 54 W: half an hour.
        QCOMPARE(SystemStatus::minutesLeft(QStringLiteral("Charging\n"), 30000000, 57000000, 54000000), 30);
        // Some batteries report the current as negative while discharging.
        QCOMPARE(SystemStatus::minutesLeft(QStringLiteral("Discharging"), 4000000, 5000000, -2000000), 120);
        QCOMPARE(SystemStatus::minutesLeft(QStringLiteral("Full"), 57180000, 57180000, 0), -1);
        QCOMPARE(SystemStatus::minutesLeft(QStringLiteral("Not charging"), 50000000, 57000000, 1000000), -1);
        QCOMPARE(SystemStatus::minutesLeft(QStringLiteral("Discharging"), 30000000, 57000000, 0), -1);
        // A trickle that would take days isn't an estimate.
        QCOMPARE(SystemStatus::minutesLeft(QStringLiteral("Discharging"), 50000000, 57000000, 100000), -1);
    }

    void testReadBatteries()
    {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        auto supply = [&tmp](const QString &name, const QMap<QString, QString> &files) {
            QVERIFY(QDir(tmp.path()).mkpath(name));
            for (auto it = files.begin(); it != files.end(); ++it) {
                QFile f(tmp.filePath(name + QLatin1Char('/') + it.key()));
                QVERIFY(f.open(QIODevice::WriteOnly));
                f.write(it.value().toUtf8() + '\n');
            }
        };
        QCOMPARE(SystemStatus::readBatteries(tmp.path()).size(), 0);
        supply(QStringLiteral("AC"), {{QStringLiteral("type"), QStringLiteral("Mains")}, {QStringLiteral("online"), QStringLiteral("0")}});
        supply(QStringLiteral("BAT1"), {{QStringLiteral("type"), QStringLiteral("Battery")}, {QStringLiteral("present"), QStringLiteral("1")},
                                        {QStringLiteral("capacity"), QStringLiteral("77")}, {QStringLiteral("status"), QStringLiteral("Discharging")},
                                        {QStringLiteral("energy_now"), QStringLiteral("36760000")}, {QStringLiteral("energy_full"), QStringLiteral("47520000")},
                                        {QStringLiteral("power_now"), QStringLiteral("-10121000")}});
        // Only reports charge: 2 of 4 Ah at 1 A and 10 V is 20 of 40 Wh at 10 W.
        supply(QStringLiteral("BAT0"), {{QStringLiteral("type"), QStringLiteral("Battery")}, {QStringLiteral("capacity"), QStringLiteral("50")},
                                        {QStringLiteral("status"), QStringLiteral("Not charging")}, {QStringLiteral("charge_now"), QStringLiteral("2000000")},
                                        {QStringLiteral("charge_full"), QStringLiteral("4000000")}, {QStringLiteral("current_now"), QStringLiteral("1000000")},
                                        {QStringLiteral("voltage_min_design"), QStringLiteral("10000000")}, {QStringLiteral("voltage_now"), QStringLiteral("12000000")}});
        // A mouse's battery and an empty bay don't power the computer.
        supply(QStringLiteral("hidpp_battery_0"), {{QStringLiteral("type"), QStringLiteral("Battery")}, {QStringLiteral("scope"), QStringLiteral("Device")},
                                                   {QStringLiteral("capacity"), QStringLiteral("5")}});
        supply(QStringLiteral("BAT2"), {{QStringLiteral("type"), QStringLiteral("Battery")}, {QStringLiteral("present"), QStringLiteral("0")},
                                        {QStringLiteral("capacity"), QStringLiteral("0")}});

        const auto found = SystemStatus::readBatteries(tmp.path());
        QCOMPARE(found.size(), 2);
        QCOMPARE(found[0].percent, 50);
        QCOMPARE(found[0].status, QStringLiteral("Not charging"));
        QCOMPARE(found[0].now, 20000000);
        QCOMPARE(found[0].full, 40000000);
        QCOMPARE(found[0].rate, 10000000);
        QCOMPARE(found[1].percent, 77);
        QCOMPARE(found[1].now, 36760000);
        QCOMPARE(found[1].rate, 10121000);
    }

    void testCombineBatteries()
    {
        using B = SystemStatus::Battery;
        const QString charging = QStringLiteral("Charging");
        const QString discharging = QStringLiteral("Discharging");
        const QString full = QStringLiteral("Full");
        const QString idle = QStringLiteral("Not charging");

        QCOMPARE(SystemStatus::combine({}).percent, -1);
        QCOMPARE(SystemStatus::combine({}).minutes, -1);

        // One battery keeps its own reading, even if the energy would round differently.
        auto t = SystemStatus::combine({B{79, discharging, 30000000, 37500000, 15000000}});
        QCOMPARE(t.percent, 79);
        QCOMPARE(t.status, discharging);
        QCOMPARE(t.minutes, 120);

        // From a real laptop: a small full battery idle while the big one drains. The average
        // would be 89%, and the full one still counts towards the time.
        t = SystemStatus::combine({B{100, full, 18080000, 18080000, 0}, B{77, discharging, 36760000, 47520000, 10121000}});
        QCOMPARE(t.percent, 84);
        QCOMPARE(t.status, discharging);
        QCOMPARE(t.minutes, 325);

        // Both draining: their draws add up.
        t = SystemStatus::combine({B{50, discharging, 10000000, 20000000, 5000000}, B{50, discharging, 20000000, 40000000, 10000000}});
        QCOMPARE(t.percent, 50);
        QCOMPARE(t.minutes, 120);

        // One charging, the other waiting: both have to fill up, whichever comes first.
        t = SystemStatus::combine({B{50, idle, 10000000, 20000000, 0}, B{50, charging, 20000000, 40000000, 15000000}});
        QCOMPARE(t.status, charging);
        QCOMPARE(t.minutes, 120);
        t = SystemStatus::combine({B{50, charging, 20000000, 40000000, 15000000}, B{50, idle, 10000000, 20000000, 0}});
        QCOMPARE(t.status, charging);
        QCOMPARE(t.minutes, 120);

        t = SystemStatus::combine({B{100, full, 20000000, 20000000, 0}, B{100, full, 40000000, 40000000, 0}});
        QCOMPARE(t.percent, 100);
        QCOMPARE(t.status, full);
        QCOMPARE(t.minutes, -1);
        // Held below full by a charge limit.
        t = SystemStatus::combine({B{100, full, 20000000, 20000000, 0}, B{80, idle, 32000000, 40000000, 0}});
        QCOMPARE(t.percent, 87);
        QCOMPARE(t.status, idle);

        // A battery that doesn't say how much it holds can't be weighed.
        t = SystemStatus::combine({B{100, full, 0, 0, 0}, B{50, discharging, 20000000, 40000000, 10000000}});
        QCOMPARE(t.percent, 75);
        QCOMPARE(t.minutes, -1);
    }

    void testPluggedIn()
    {
        using S = QList<std::pair<QString, bool>>;
        // Charger pulled while the battery still says "Charging": unplugged.
        QVERIFY(!SystemStatus::pluggedIn(S{{QStringLiteral("Mains"), false}, {QStringLiteral("Battery"), false}}, QStringLiteral("Charging")));
        // Plugged in while the battery still says "Discharging": plugged.
        QVERIFY(SystemStatus::pluggedIn(S{{QStringLiteral("Mains"), true}, {QStringLiteral("Battery"), false}}, QStringLiteral("Discharging")));
        // A USB-C charger counts.
        QVERIFY(SystemStatus::pluggedIn(S{{QStringLiteral("Mains"), false}, {QStringLiteral("USB"), true}}, QStringLiteral("Discharging")));
        // No charger listed at all: the battery's status decides.
        QVERIFY(SystemStatus::pluggedIn(S{{QStringLiteral("Battery"), false}}, QStringLiteral("Full")));
        QVERIFY(!SystemStatus::pluggedIn(S{}, QStringLiteral("Discharging\n")));
    }

    void testSilenced()
    {
        // Plasma holds notifications while a full-screen app is active; the island can look past
        // those holds, never past do not disturb the user switched on.
        QVERIFY(SystemStatus::silenced(false, false, true, false));
        QVERIFY(!SystemStatus::silenced(false, false, true, true));
        QVERIFY(SystemStatus::silenced(false, true, false, true));
        QVERIFY(SystemStatus::silenced(true, false, false, true));
        QVERIFY(!SystemStatus::silenced(false, false, false, false));
    }

    void testDndUntil()
    {
        const QDateTime now(QDate(2026, 10, 23), QTime(15, 0));
        QCOMPARE(SystemStatus::dndUntilActive(QStringLiteral("2026-10-23T16:00:00"), now), true);
        QCOMPARE(SystemStatus::dndUntilActive(QStringLiteral("2026-10-23T14:00:00"), now), false);
        QCOMPARE(SystemStatus::dndUntilActive(QString(), now), false);
    }
};

QTEST_GUILESS_MAIN(TestSystemStatus)
#include "tst_systemstatus.moc"
