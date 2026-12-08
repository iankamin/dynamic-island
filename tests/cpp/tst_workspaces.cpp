#include "activitywatcher.h"
#include "desktopwatcher.h"

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QSignalSpy>
#include <QTest>

class FakeDesktops : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.KWin.VirtualDesktopManager")
    Q_PROPERTY(DesktopRows desktops READ desktops)
    Q_PROPERTY(QString current READ current WRITE setCurrent)
public:
    explicit FakeDesktops(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    DesktopRows rows{{0, QStringLiteral("a"), QStringLiteral("Desktop 1")},
                     {1, QStringLiteral("b"), QStringLiteral("Desktop 2")},
                     {2, QStringLiteral("c"), QStringLiteral("Desktop 3")}};
    int sets = 0;
    DesktopRows desktops() const { return rows; }
    QString current() const { return m_current; }
    void setCurrent(const QString &id)
    {
        ++sets;
        m_current = id;
        Q_EMIT currentChanged(id);
    }

Q_SIGNALS:
    void currentChanged(const QString &id);
    void desktopRemoved(const QString &id);
    void desktopCreated(const QString &id, const DesktopRow &row);
    void desktopDataChanged(const QString &id, const DesktopRow &row);

private:
    QString m_current = QStringLiteral("b");
};

class FakeActivities : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.ActivityManager.Activities")
public:
    explicit FakeActivities(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    QString current = QStringLiteral("1");
    QMap<QString, QString> names{{QStringLiteral("1"), QStringLiteral("Gaming")}, {QStringLiteral("2"), QStringLiteral("Work")}};

public Q_SLOTS:
    QString CurrentActivity() { return current; }
    QString ActivityName(const QString &id) { return names.value(id); }
    QString ActivityIcon(const QString &id) { return id == QLatin1String("1") ? QStringLiteral("input-gaming") : QString(); }
    QStringList ListActivities() { return names.keys(); }

Q_SIGNALS:
    void CurrentActivityChanged(const QString &id);
    void ActivityNameChanged(const QString &id, const QString &name);
    void ActivityAdded(const QString &id);
    void ActivityRemoved(const QString &id);
};

class FakeShell : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.PlasmaShell")
public:
    explicit FakeShell(QObject *parent) : QDBusAbstractAdaptor(parent) {}
    int toggles = 0;

public Q_SLOTS:
    void toggleActivityManager() { ++toggles; }
};

// Each fake service sits on its own bus connection, as the real ones do.
class TestWorkspaces : public QObject
{
    Q_OBJECT

    static QVariantMap at(const DesktopWatcher &w, int i) { return w.desktops().value(i).toMap(); }
    static int currentNumber(const DesktopWatcher &w)
    {
        for (const QVariant &v : w.desktops())
            if (v.toMap().value(QStringLiteral("current")).toBool())
                return v.toMap().value(QStringLiteral("number")).toInt();
        return 0;
    }

private Q_SLOTS:
    void initTestCase()
    {
        qDBusRegisterMetaType<DesktopRow>();
        qDBusRegisterMetaType<DesktopRows>();
    }

    void testDescribeOrdersAndNumbers()
    {
        const QVariantList list = DesktopWatcher::describe({{5, QStringLiteral("z"), QStringLiteral("Last")}, {0, QStringLiteral("a"), QStringLiteral("First")}},
                                                           QStringLiteral("z"));
        QCOMPARE(list.size(), 2);
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("id")).toString(), QStringLiteral("a"));
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("number")).toInt(), 1);
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("current")).toBool(), false);
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("number")).toInt(), 2);
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("current")).toBool(), true);
        QVERIFY(DesktopWatcher::describe({}, QStringLiteral("z")).isEmpty());
    }

    void testDesktops()
    {
        DesktopWatcher watcher;
        watcher.setEnabled(true);
        // No KWin yet: nothing to show. It's picked up when it appears.
        QTest::qWait(50);
        QVERIFY(watcher.desktops().isEmpty());

        QObject object;
        auto *kwin = new FakeDesktops(&object);
        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("kwin"));
        QVERIFY(bus.registerObject(QStringLiteral("/VirtualDesktopManager"), &object));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.KWin")));
        QTRY_COMPARE(watcher.desktops().size(), 3);
        QCOMPARE(currentNumber(watcher), 2);
        QCOMPARE(at(watcher, 2).value(QStringLiteral("name")).toString(), QStringLiteral("Desktop 3"));

        // Switched elsewhere (a shortcut, Plasma's own pager).
        kwin->setCurrent(QStringLiteral("c"));
        QTRY_COMPARE(currentNumber(watcher), 3);

        // Switched from the island.
        kwin->sets = 0;
        watcher.switchTo(QStringLiteral("a"));
        QTRY_COMPARE(currentNumber(watcher), 1);
        QCOMPARE(kwin->sets, 1);
        // The current one and unknown ones are left alone.
        watcher.switchTo(QStringLiteral("a"));
        watcher.switchTo(QStringLiteral("nope"));
        watcher.switchTo(QString());
        QTest::qWait(100);
        QCOMPARE(kwin->sets, 1);

        // Added, renamed and removed.
        kwin->rows.append({3, QStringLiteral("d"), QStringLiteral("Desktop 4")});
        Q_EMIT kwin->desktopCreated(QStringLiteral("d"), kwin->rows.last());
        QTRY_COMPARE(watcher.desktops().size(), 4);
        kwin->rows[0].name = QStringLiteral("Mail");
        Q_EMIT kwin->desktopDataChanged(QStringLiteral("a"), kwin->rows.first());
        QTRY_COMPARE(at(watcher, 0).value(QStringLiteral("name")).toString(), QStringLiteral("Mail"));
        kwin->rows.removeAt(1);
        Q_EMIT kwin->desktopRemoved(QStringLiteral("b"));
        QTRY_COMPARE(watcher.desktops().size(), 3);

        // Off: empty, and changes are ignored. On again: up to date.
        watcher.setEnabled(false);
        QVERIFY(watcher.desktops().isEmpty());
        kwin->setCurrent(QStringLiteral("d"));
        QTest::qWait(100);
        QVERIFY(watcher.desktops().isEmpty());
        watcher.setEnabled(true);
        QTRY_COMPARE(watcher.desktops().size(), 3);
        QCOMPARE(at(watcher, 2).value(QStringLiteral("current")).toBool(), true);
    }

    void testActivitySwitcher()
    {
        QObject object;
        auto *shell = new FakeShell(&object);
        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("shell"));
        QVERIFY(bus.registerObject(QStringLiteral("/PlasmaShell"), &object));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.plasmashell")));
        ActivityWatcher watcher;
        watcher.openSwitcher();
        QTRY_COMPARE(shell->toggles, 1);
    }

    void testActivity()
    {
        ActivityWatcher watcher;
        watcher.setEnabled(true);
        QTest::qWait(50);
        QVERIFY(watcher.activity().isEmpty());

        QObject object;
        auto *manager = new FakeActivities(&object);
        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("activities"));
        QVERIFY(bus.registerObject(QStringLiteral("/ActivityManager/Activities"), &object));
        QVERIFY(bus.registerService(QStringLiteral("org.kde.ActivityManager")));
        auto value = [&watcher](const char *key) { return watcher.activity().value(QLatin1String(key)).toString(); };
        QTRY_COMPARE(value("name"), QStringLiteral("Gaming"));
        QCOMPARE(value("icon"), QStringLiteral("input-gaming"));

        // Quick switches end on the last one.
        for (const char *id : {"2", "1", "2"}) {
            manager->current = QLatin1String(id);
            Q_EMIT manager->CurrentActivityChanged(manager->current);
        }
        QTRY_COMPARE(value("name"), QStringLiteral("Work"));
        QTest::qWait(100);
        QCOMPARE(value("id"), QStringLiteral("2"));
        QCOMPARE(value("icon"), QString());

        manager->names[QStringLiteral("2")] = QStringLiteral("Office");
        Q_EMIT manager->ActivityNameChanged(QStringLiteral("2"), QStringLiteral("Office"));
        QTRY_COMPARE(value("name"), QStringLiteral("Office"));

        // Every one's name, as they come, go and are renamed.
        QTRY_COMPARE(watcher.names(), (QStringList{QStringLiteral("Gaming"), QStringLiteral("Office")}));
        manager->names[QStringLiteral("3")] = QStringLiteral("A long name for studying");
        Q_EMIT manager->ActivityAdded(QStringLiteral("3"));
        QTRY_COMPARE(watcher.names().size(), 3);
        QCOMPARE(watcher.names().first(), QStringLiteral("A long name for studying"));
        manager->names.remove(QStringLiteral("1"));
        Q_EMIT manager->ActivityRemoved(QStringLiteral("1"));
        QTRY_COMPARE(watcher.names(), (QStringList{QStringLiteral("A long name for studying"), QStringLiteral("Office")}));

        watcher.setEnabled(false);
        QVERIFY(watcher.activity().isEmpty());
        QVERIFY(watcher.names().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestWorkspaces)
#include "tst_workspaces.moc"
