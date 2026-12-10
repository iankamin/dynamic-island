#include "bluetoothwatcher.h"
#include "camerawatcher.h"
#include "capslockwatcher.h"
#include "dodgewatcher.h"
#include "fullscreenwatcher.h"
#include "inputregion.h"
#include <functional>
#include <QDBusConnection>
#include "jobwatcher.h"
#include "notificationwatcher.h"
#include "plasmasettings.h"
#include "printjobs.h"
#include "updateswatcher.h"

#include <QDir>
#include <QSignalSpy>
#include <dbus/dbus.h>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

namespace
{
DBusMessage *jobUpdate()
{
    DBusMessage *m = dbus_message_new_method_call(nullptr, "/org/kde/notificationmanager/jobs/JobView_3", "org.kde.JobViewV3", "update");
    dbus_message_set_sender(m, ":1.131");
    DBusMessageIter it, dict;
    dbus_message_iter_init_append(m, &it);
    dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "{sv}", &dict);
    auto add = [&](const char *key, int type, const char *sig, const void *value) {
        DBusMessageIter entry, variant;
        dbus_message_iter_open_container(&dict, DBUS_TYPE_DICT_ENTRY, nullptr, &entry);
        dbus_message_iter_append_basic(&entry, DBUS_TYPE_STRING, &key);
        dbus_message_iter_open_container(&entry, DBUS_TYPE_VARIANT, sig, &variant);
        dbus_message_iter_append_basic(&variant, type, value);
        dbus_message_iter_close_container(&entry, &variant);
        dbus_message_iter_close_container(&dict, &entry);
    };
    const char *title = "Copying";
    const char *dest = "/home/alnyz/Downloads/big.bin";
    const dbus_uint32_t percent = 64;
    const dbus_uint64_t total = 2147483648ULL;
    add("title", DBUS_TYPE_STRING, "s", &title);
    add("percent", DBUS_TYPE_UINT32, "u", &percent);
    add("totalBytes", DBUS_TYPE_UINT64, "t", &total);
    add("descriptionValue2", DBUS_TYPE_STRING, "s", &dest);
    dbus_message_iter_close_container(&it, &dict);
    return m;
}

DBusMessage *ownerChanged(const char *name, const char *newOwner)
{
    DBusMessage *m = dbus_message_new_signal("/org/freedesktop/DBus", "org.freedesktop.DBus", "NameOwnerChanged");
    dbus_message_set_sender(m, "org.freedesktop.DBus");
    dbus_message_append_args(m, DBUS_TYPE_STRING, &name, DBUS_TYPE_STRING, &name, DBUS_TYPE_STRING, &newOwner, DBUS_TYPE_INVALID);
    return m;
}
}

class TestWatchers : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void testDodgeParsesWindows()
    {
        const QVariantList rects = DodgeWatcher::parse(QStringLiteral("[[-10, 0, 3440, 1400], [5.5, 2, 30, 40]]"));
        QCOMPARE(rects.size(), 2);
        QCOMPARE(rects.at(0).toRectF(), QRectF(-10, 0, 3440, 1400));
        QCOMPARE(rects.at(1).toRectF(), QRectF(5.5, 2, 30, 40));
        QVERIFY(DodgeWatcher::parse(QStringLiteral("[]")).isEmpty());
        QVERIFY(DodgeWatcher::parse(QStringLiteral("nonsense")).isEmpty());
        QVERIFY(DodgeWatcher::parse(QStringLiteral("[[1, 2, 3], {}, 4, [0, 0, 0, 10], [\"a\", 0, -5, 5]]")).isEmpty());
    }

    void testDodgeIgnoresReportsWhileOff()
    {
        DodgeWatcher w;
        QSignalSpy windows(&w, &DodgeWatcher::windowsChanged);
        QSignalSpy edge(&w, &DodgeWatcher::edgeXChanged);
        QSignalSpy pointer(&w, &DodgeWatcher::pointerChanged);
        QSignalSpy switched(&w, &DodgeWatcher::desktopSwitched);
        w.reportSwitch();
        QCOMPARE(switched.count(), 0);
        w.reportWindows(QStringLiteral("[[0, 0, 10, 10]]"));
        w.reportEdge(40);
        w.reportPointer(40, 12);
        QCOMPARE(windows.count() + edge.count() + pointer.count(), 0);
        QVERIFY(w.windows().isEmpty());
        QCOMPARE(w.edgeX(), -1);
        QCOMPARE(w.pointer(), QPointF(-1, -1));
    }

    void testNotificationDescribe()
    {
        const QVariantMap n = NotificationWatcher::describe(QStringLiteral("Discord"), QString(), QStringLiteral(" Rizky "),
                                                            QStringLiteral("jadi <b>besok</b>\njam 10"), {{QStringLiteral("desktop-entry"), QStringLiteral("discord")}});
        QCOMPARE(n.value(QStringLiteral("title")).toString(), QStringLiteral("Rizky"));
        QCOMPARE(n.value(QStringLiteral("body")).toString(), QStringLiteral("jadi besok jam 10"));
        QCOMPARE(n.value(QStringLiteral("icon")).toString(), QStringLiteral("discord"));
        QCOMPARE(n.value(QStringLiteral("desktopEntry")).toString(), QStringLiteral("discord"));

        const QVariantMap path = NotificationWatcher::describe(QStringLiteral("x"), QStringLiteral("/tmp/a.png"), QStringLiteral("t"), QString(), {});
        QCOMPARE(path.value(QStringLiteral("icon")).toString(), QStringLiteral("file:///tmp/a.png"));
        QVERIFY(NotificationWatcher::describe(QStringLiteral("x"), QString(), QStringLiteral(" "), QString(), {}).isEmpty());
    }

    // A call from the portal to its backend; with content, a notification like a chat app's.
    static DBusMessage *portalCall(const char *member, const char *app, const char *id, bool content)
    {
        DBusMessage *m = dbus_message_new_method_call(nullptr, "/org/freedesktop/portal/desktop", "org.freedesktop.impl.portal.Notification", member);
        DBusMessageIter it, dict;
        dbus_message_iter_init_append(m, &it);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &app);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &id);
        if (!content)
            return m;
        const auto entry = [&dict](const char *key, const char *signature, const std::function<void(DBusMessageIter *)> &fill) {
            DBusMessageIter e, v;
            dbus_message_iter_open_container(&dict, DBUS_TYPE_DICT_ENTRY, nullptr, &e);
            dbus_message_iter_append_basic(&e, DBUS_TYPE_STRING, &key);
            dbus_message_iter_open_container(&e, DBUS_TYPE_VARIANT, signature, &v);
            fill(&v);
            dbus_message_iter_close_container(&e, &v);
            dbus_message_iter_close_container(&dict, &e);
        };
        const auto text = [&entry](const char *key, const char *value) {
            entry(key, "s", [value](DBusMessageIter *v) { dbus_message_iter_append_basic(v, DBUS_TYPE_STRING, &value); });
        };
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "{sv}", &dict);
        // Buttons first: what can't be read is skipped without losing the rest.
        entry("buttons", "aa{sv}", [](DBusMessageIter *v) {
            DBusMessageIter buttons;
            dbus_message_iter_open_container(v, DBUS_TYPE_ARRAY, "a{sv}", &buttons);
            dbus_message_iter_close_container(v, &buttons);
        });
        text("title", "Rina");
        entry("icon", "(sv)", [](DBusMessageIter *v) {
            DBusMessageIter icon, names, list;
            const char *kind = "themed", *first = "chat-symbolic", *second = "chat";
            dbus_message_iter_open_container(v, DBUS_TYPE_STRUCT, nullptr, &icon);
            dbus_message_iter_append_basic(&icon, DBUS_TYPE_STRING, &kind);
            dbus_message_iter_open_container(&icon, DBUS_TYPE_VARIANT, "as", &names);
            dbus_message_iter_open_container(&names, DBUS_TYPE_ARRAY, "s", &list);
            dbus_message_iter_append_basic(&list, DBUS_TYPE_STRING, &first);
            dbus_message_iter_append_basic(&list, DBUS_TYPE_STRING, &second);
            dbus_message_iter_close_container(&names, &list);
            dbus_message_iter_close_container(&icon, &names);
            dbus_message_iter_close_container(v, &icon);
        });
        text("body", "1 < 2 & <b>3</b>");
        text("priority", "urgent");
        dbus_message_iter_close_container(&it, &dict);
        return m;
    }

    // A Notify call as Telegram would send it, with the given actions list.
    static DBusMessage *notifyWithActions(const QStringList &actionList)
    {
        DBusMessage *m = dbus_message_new_method_call("org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify");
        dbus_message_set_sender(m, ":1.42");
        dbus_message_set_serial(m, 17);
        const char *app = "Telegram", *icon = "", *summary = "Rina", *body = "hi";
        const dbus_uint32_t replaces = 0;
        const dbus_int32_t timeout = -1;
        DBusMessageIter it, actions, hints;
        dbus_message_iter_init_append(m, &it);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &app);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_UINT32, &replaces);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &icon);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &summary);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &body);
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "s", &actions);
        QList<QByteArray> keep;
        for (const QString &a : actionList) {
            keep << a.toUtf8();
            const char *s = keep.last().constData();
            dbus_message_iter_append_basic(&actions, DBUS_TYPE_STRING, &s);
        }
        dbus_message_iter_close_container(&it, &actions);
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "{sv}", &hints);
        dbus_message_iter_close_container(&it, &hints);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_INT32, &timeout);
        return m;
    }

    void notificationButtons()
    {
        const QVariantList b = NotificationWatcher::buttons({QStringLiteral("default"), QStringLiteral("Open"), QStringLiteral("mark"), QStringLiteral("Mark as read"),
                                                             QStringLiteral("inline-reply"), QStringLiteral("Reply"), QStringLiteral("x"), QStringLiteral(" "),
                                                             QStringLiteral("a"), QStringLiteral("A"), QStringLiteral("b"), QStringLiteral("B"), QStringLiteral("c"), QStringLiteral("C")});
        QCOMPARE(b.size(), 3);
        QCOMPARE(b.at(0).toMap().value(QStringLiteral("key")).toString(), QStringLiteral("mark"));
        QCOMPARE(b.at(0).toMap().value(QStringLiteral("label")).toString(), QStringLiteral("Mark as read"));
        QCOMPARE(b.at(1).toMap().value(QStringLiteral("key")).toString(), QStringLiteral("a"));
        QCOMPARE(b.at(2).toMap().value(QStringLiteral("key")).toString(), QStringLiteral("b"));
        QVERIFY(NotificationWatcher::buttons({}).isEmpty());
        QVERIFY(NotificationWatcher::buttons({QStringLiteral("odd")}).isEmpty());
    }

    void notificationWithActionsWaitsForId()
    {
        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        DBusMessage *call = notifyWithActions({QStringLiteral("default"), QStringLiteral("Open"), QStringLiteral("mark"), QStringLiteral("Mark as read")});
        watcher.handle(call);
        QCOMPARE(notified.count(), 0);

        DBusMessage *reply = dbus_message_new_method_return(call);
        const dbus_uint32_t id = 99;
        dbus_message_append_args(reply, DBUS_TYPE_UINT32, &id, DBUS_TYPE_INVALID);
        watcher.handle(reply);
        QCOMPARE(notified.count(), 1);
        const QVariantMap n = notified.first().first().toMap();
        QCOMPARE(n.value(QStringLiteral("serverId")).toUInt(), 99u);
        QCOMPARE(n.value(QStringLiteral("hasDefault")).toBool(), true);
        QCOMPARE(n.value(QStringLiteral("buttons")).toList().size(), 1);
        QCOMPARE(n.value(QStringLiteral("title")).toString(), QStringLiteral("Rina"));
        // The fallback timer must not send it a second time.
        QTest::qWait(400);
        QCOMPARE(notified.count(), 1);
        dbus_message_unref(reply);
        dbus_message_unref(call);
    }

    void notificationWithActionsShowsWithoutReply()
    {
        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        DBusMessage *call = notifyWithActions({QStringLiteral("mark"), QStringLiteral("Mark as read")});
        watcher.handle(call);
        QCOMPARE(notified.count(), 0);
        QTRY_COMPARE_WITH_TIMEOUT(notified.count(), 1, 1000);
        const QVariantMap n = notified.first().first().toMap();
        QVERIFY(!n.contains(QStringLiteral("serverId")));
        QVERIFY(!n.contains(QStringLiteral("buttons")));
        dbus_message_unref(call);
    }

    void notificationWithoutActionsIsImmediate()
    {
        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        DBusMessage *call = notifyWithActions({});
        watcher.handle(call);
        QCOMPARE(notified.count(), 1);
        // An unrelated reply is ignored.
        DBusMessage *reply = dbus_message_new_method_return(call);
        watcher.handle(reply);
        QCOMPARE(notified.count(), 1);
        dbus_message_unref(reply);
        dbus_message_unref(call);
    }

    void testPortalNotification()
    {
        DBusMessage *add = portalCall("AddNotification", "org.example.NotInstalled", "chat-1", true);
        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        watcher.handlePortal(add);
        QCOMPARE(notified.count(), 1);
        QVariantMap n = notified.takeFirst().first().toMap();
        QCOMPARE(n.value(QStringLiteral("desktopEntry")).toString(), QStringLiteral("org.example.NotInstalled"));
        // Without a desktop file to name it, the id has to do.
        QCOMPARE(n.value(QStringLiteral("app")).toString(), QStringLiteral("org.example.NotInstalled"));
        QCOMPARE(n.value(QStringLiteral("title")).toString(), QStringLiteral("Rina"));
        // Plain text, not markup.
        QCOMPARE(n.value(QStringLiteral("body")).toString(), QStringLiteral("1 < 2 & <b>3</b>"));
        QCOMPARE(n.value(QStringLiteral("icon")).toString(), QStringLiteral("chat-symbolic"));
        QCOMPARE(n.value(QStringLiteral("urgency")).toInt(), 2);
        QCOMPARE(n.value(QStringLiteral("replaces")).toInt(), 0);
        // Its actions can't be run, so it has none.
        QVERIFY(!n.contains(QStringLiteral("serverId")) && !n.contains(QStringLiteral("buttons")) && !n.contains(QStringLiteral("hasDefault")));

        // The same id again is an update, until it's been removed. Another app's is its own.
        watcher.handlePortal(add);
        QCOMPARE(notified.takeFirst().first().toMap().value(QStringLiteral("replaces")).toInt(), 1);
        DBusMessage *other = portalCall("AddNotification", "org.example.Other", "chat-1", true);
        watcher.handlePortal(other);
        QCOMPARE(notified.takeFirst().first().toMap().value(QStringLiteral("replaces")).toInt(), 0);
        DBusMessage *remove = portalCall("RemoveNotification", "org.example.NotInstalled", "chat-1", false);
        watcher.handlePortal(remove);
        QCOMPARE(notified.count(), 0);
        watcher.handlePortal(add);
        QCOMPARE(notified.takeFirst().first().toMap().value(QStringLiteral("replaces")).toInt(), 0);

        for (DBusMessage *message : {add, other, remove})
            dbus_message_unref(message);
    }

    void testPortalNotificationOnlyCountsForPlasma()
    {
        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        // Another backend passes it on with Notify, which is shown instead.
        DBusMessage *other = portalCall("AddNotification", "org.example.App", "1", true);
        dbus_message_set_destination(other, "org.freedesktop.impl.portal.desktop.kde");
        watcher.handle(other);
        dbus_message_set_destination(other, ":1.4294967295");
        watcher.handle(other);
        dbus_message_set_destination(other, nullptr);
        watcher.handle(other);
        QCOMPARE(notified.count(), 0);
        dbus_message_set_destination(other, "org.freedesktop.impl.portal.desktop.plasmanotify");
        watcher.handle(other);
        QCOMPARE(notified.count(), 1);
        dbus_message_unref(other);
    }

    void testDescribePortal()
    {
        const auto describe = [](const QVariantMap &n) { return NotificationWatcher::describePortal(QStringLiteral("org.example.App"), QStringLiteral("Example"), n); };
        const QVariantMap n = describe({{QStringLiteral("title"), QStringLiteral("t")}, {QStringLiteral("body"), QStringLiteral("plain")},
                                        {QStringLiteral("markup-body"), QStringLiteral("<b>bold</b> text")}, {QStringLiteral("priority"), QStringLiteral("low")}});
        QCOMPARE(n.value(QStringLiteral("app")).toString(), QStringLiteral("Example"));
        QCOMPARE(n.value(QStringLiteral("body")).toString(), QStringLiteral("bold text"));
        QCOMPARE(n.value(QStringLiteral("urgency")).toInt(), 0);
        // Without an icon of its own, the app's.
        QCOMPARE(n.value(QStringLiteral("icon")).toString(), QStringLiteral("org.example.App"));
        QCOMPARE(describe({{QStringLiteral("title"), QStringLiteral("t")}, {QStringLiteral("priority"), QStringLiteral("high")}}).value(QStringLiteral("urgency")).toInt(), 1);
        QVERIFY(describe({}).isEmpty());
    }

    void testNotifyReplaces()
    {
        DBusMessage *m = dbus_message_new_method_call(nullptr, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify");
        const char *app = "Telegram", *icon = "", *summary = "Rina", *body = "hi";
        const dbus_uint32_t replaces = 7;
        const dbus_int32_t timeout = -1;
        DBusMessageIter it, actions, hints;
        dbus_message_iter_init_append(m, &it);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &app);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_UINT32, &replaces);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &icon);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &summary);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_STRING, &body);
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "s", &actions);
        dbus_message_iter_close_container(&it, &actions);
        dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "{sv}", &hints);
        {
            DBusMessageIter entry, variant;
            const char *key = "urgency";
            const unsigned char critical = 2;
            dbus_message_iter_open_container(&hints, DBUS_TYPE_DICT_ENTRY, nullptr, &entry);
            dbus_message_iter_append_basic(&entry, DBUS_TYPE_STRING, &key);
            dbus_message_iter_open_container(&entry, DBUS_TYPE_VARIANT, "y", &variant);
            dbus_message_iter_append_basic(&variant, DBUS_TYPE_BYTE, &critical);
            dbus_message_iter_close_container(&entry, &variant);
            dbus_message_iter_close_container(&hints, &entry);
        }
        dbus_message_iter_close_container(&it, &hints);
        dbus_message_iter_append_basic(&it, DBUS_TYPE_INT32, &timeout);

        NotificationWatcher watcher;
        QSignalSpy notified(&watcher, &NotificationWatcher::notified);
        watcher.handle(m);
        QCOMPARE(notified.count(), 1);
        QCOMPARE(notified.first().first().toMap().value(QStringLiteral("replaces")).toInt(), 7);
        QCOMPARE(notified.first().first().toMap().value(QStringLiteral("urgency")).toInt(), 2);
        dbus_message_unref(m);
    }

    void fullScreenWatcher()
    {
        FullScreenWatcher w;
        w.setScreenName(QStringLiteral("eDP-1"));
        QSignalSpy switched(&w, &FullScreenWatcher::switched);
        w.reportActivated(QStringLiteral("eDP-1"), true, QStringLiteral("steam_app_1"));
        QVERIFY(w.active());
        QCOMPARE(switched.count(), 1);
        w.reportActivated(QString(), false, QString());
        QVERIFY(w.active());
        w.reportActivated(QStringLiteral("eDP-1"), false, QStringLiteral("dynamic-island"));
        QVERIFY(w.active());
        QCOMPARE(switched.count(), 1);
        w.reportFullScreen(QStringLiteral("eDP-1"), false);
        QVERIFY(!w.active());
        QCOMPARE(switched.count(), 1);
        w.reportActivated(QStringLiteral("HDMI-A-1"), true, QStringLiteral("mpv"));
        QVERIFY(!w.active());
        QCOMPARE(switched.count(), 2);
    }

    void emptyInputRegionStaysSmall()
    {
        // An empty mask means "no mask" on Wayland: the whole window would take clicks.
        QCOMPARE(InputRegion::maskRect(QRectF(380, 0, 120, 0)), QRect(380, 0, 1, 1));
        QCOMPARE(InputRegion::maskRect(QRectF(300, 0, 300.4, 32)), QRect(300, 0, 301, 32));
    }

    void severalShapesTakeClicksAndBlur()
    {
        const auto shape = [](const QRectF &rect, qreal radius) { return QVariant(QVariantMap{{QStringLiteral("rect"), rect}, {QStringLiteral("radius"), radius}}); };
        const QVariantList shapes{shape(QRectF(100, 0, 100, 40), 10), shape(QRectF(300, 0, 100, 40), 10)};
        const QRegion mask = InputRegion::maskRegion(shapes);
        QVERIFY(mask.contains(QPoint(150, 20)) && mask.contains(QPoint(350, 20)));
        // Clicks between them go to what's behind.
        QVERIFY(!mask.contains(QPoint(250, 20)));
        const QRegion blur = InputRegion::blurRegion(shapes);
        QVERIFY(blur.contains(QPoint(150, 20)) && !blur.contains(QPoint(250, 20)) && !blur.contains(QPoint(100, 39)));
        // One that has folded away adds nothing, but there's always something, or the whole window would take clicks.
        QCOMPARE(InputRegion::maskRegion({shape(QRectF(5, 0, 10, 0), 0), shapes.first()}), QRegion(100, 0, 100, 40));
        QCOMPARE(InputRegion::maskRegion({shape(QRectF(5, 0, 10, 0), 0)}), QRegion(5, 0, 1, 1));
        QVERIFY(!InputRegion::maskRegion({}).isEmpty());
        QVERIFY(InputRegion::blurRegion({}).isEmpty());
    }

    void aShapeCanBeSeenWithoutTakingClicks()
    {
        auto mini = QVariantMap{{QStringLiteral("rect"), QRectF(400, 0, 70, 24)}, {QStringLiteral("radius"), 12}, {QStringLiteral("input"), false}};
        const QVariantMap card{{QStringLiteral("rect"), QRectF(100, 60, 300, 80)}, {QStringLiteral("radius"), 10}};
        // Blurred behind, but clicks there go through.
        QVERIFY(InputRegion::blurRegion({mini}).contains(QPoint(435, 12)));
        QVERIFY(!InputRegion::maskRegion({mini, card}).contains(QPoint(435, 12)));
        QVERIFY(InputRegion::maskRegion({mini, card}).contains(QPoint(200, 100)));
        // Alone it still leaves a pixel, at its corner, or the whole window would take clicks.
        QCOMPARE(InputRegion::maskRegion({mini}), QRegion(400, 0, 1, 1));
        // Faded, nothing behind it is blurred either.
        mini.insert(QStringLiteral("blur"), false);
        QVERIFY(InputRegion::blurRegion({mini, card}) == InputRegion::blurRegion({card}));
    }

    void connectedBluetoothDevices()
    {
        BluezObjects objects;
        BluezInterfaces earbuds;
        earbuds.insert(QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Alias"), QStringLiteral("Noise Earbuds")},
                                                             {QStringLiteral("Icon"), QStringLiteral("audio-headset")},
                                                             {QStringLiteral("Connected"), true}});
        earbuds.insert(QStringLiteral("org.bluez.Battery1"), {{QStringLiteral("Percentage"), QVariant::fromValue<uchar>(12)}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_A")), earbuds);
        BluezInterfaces mouse;
        mouse.insert(QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Alias"), QStringLiteral("Mouse")},
                                                           {QStringLiteral("Icon"), QStringLiteral("input-mouse")},
                                                           {QStringLiteral("Connected"), true}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_B")), mouse);
        BluezInterfaces speaker;
        speaker.insert(QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Alias"), QStringLiteral("JBL Go 3")}, {QStringLiteral("Connected"), false}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_C")), speaker);
        BluezInterfaces adapter;
        adapter.insert(QStringLiteral("org.bluez.Adapter1"), {{QStringLiteral("Alias"), QStringLiteral("anu-pc")}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0")), adapter);

        const QVariantList list = BluetoothWatcher::connectedDevices(objects);
        QCOMPARE(list.size(), 2);
        // By name: Mouse, then Noise Earbuds.
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("Mouse"));
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("battery")).toInt(), -1);
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("Noise Earbuds"));
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("battery")).toInt(), 12);
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("path")).toString(), QStringLiteral("/org/bluez/hci0/dev_A"));
        QVERIFY(!list.at(1).toMap().contains(QStringLiteral("connected")));

        // Paired and not connected; the speaker isn't paired.
        QVERIFY(BluetoothWatcher::pairedDevices(objects).isEmpty());
        BluezInterfaces keyboard;
        keyboard.insert(QStringLiteral("org.bluez.Device1"), {{QStringLiteral("Alias"), QStringLiteral("Keyboard")},
                                                              {QStringLiteral("Icon"), QStringLiteral("input-keyboard")},
                                                              {QStringLiteral("Paired"), true}, {QStringLiteral("Connected"), false}});
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_D")), keyboard);
        earbuds[QStringLiteral("org.bluez.Device1")].insert(QStringLiteral("Paired"), true);
        objects.insert(QDBusObjectPath(QStringLiteral("/org/bluez/hci0/dev_A")), earbuds);
        const QVariantList paired = BluetoothWatcher::pairedDevices(objects);
        QCOMPARE(paired.size(), 1);
        QCOMPARE(paired.at(0).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("Keyboard"));
        QCOMPARE(paired.at(0).toMap().value(QStringLiteral("icon")).toString(), QStringLiteral("input-keyboard"));
        QCOMPARE(paired.at(0).toMap().value(QStringLiteral("path")).toString(), QStringLiteral("/org/bluez/hci0/dev_D"));
        QVERIFY(!paired.at(0).toMap().contains(QStringLiteral("battery")));
        QCOMPARE(BluetoothWatcher::connectedDevices(objects).size(), 2);
    }

    // CUPS's job states: what each is called, and which are done and how.
    void printJobStates()
    {
        QCOMPARE(PrintJobs::stateName(3), QStringLiteral("pending"));
        QCOMPARE(PrintJobs::stateName(4), QStringLiteral("held"));
        QCOMPARE(PrintJobs::stateName(5), QStringLiteral("processing"));
        QCOMPARE(PrintJobs::stateName(6), QStringLiteral("stopped"));
        QVERIFY(!PrintJobs::isDone(5));
        QVERIFY(!PrintJobs::isDone(6));
        QVERIFY(PrintJobs::isDone(7));
        QVERIFY(PrintJobs::isDone(9));
        QVERIFY(PrintJobs::endedWell(9));
        QVERIFY(!PrintJobs::endedWell(7));
        QVERIFY(!PrintJobs::endedWell(8));
        // Off, it asks nothing and has nothing.
        PrintJobs jobs;
        QVERIFY(!jobs.enabled());
        QVERIFY(jobs.jobs().isEmpty());
    }

    void blurRegionIsRounded()
    {
        const QRegion r = InputRegion::roundedRegion(QRectF(10, 0, 200, 40), 20);
        QVERIFY(r.contains(QPoint(110, 20)));
        // The corners are cut away.
        QVERIFY(!r.contains(QPoint(11, 1)));
        QVERIFY(!r.contains(QPoint(208, 38)));
        QVERIFY(r.boundingRect().width() <= 201);
        QVERIFY(InputRegion::roundedRegion(QRectF(0, 0, 0, 0), 10).isEmpty());
    }

    void blurFollowsTheNotchOutline()
    {
        // The notch: square at the top, curving out past its sides there, and round at the bottom.
        const QRectF rect(100, 0, 200, 40);
        const QRegion notch = InputRegion::outlineRegion(rect, 12, 8, 0);
        QVERIFY(notch.contains(QPoint(200, 20)));
        QVERIFY(notch.contains(QPoint(101, 1)) && notch.contains(QPoint(298, 1)));
        // In the curves out, but not past them.
        QVERIFY(notch.contains(QPoint(98, 1)) && notch.contains(QPoint(301, 1)));
        QVERIFY(!notch.contains(QPoint(93, 6)) && !notch.contains(QPoint(306, 6)));
        QVERIFY(!notch.contains(QPoint(101, 38)) && !notch.contains(QPoint(298, 38)));
        // A rounded rect would have cut the top corners away.
        QVERIFY(!InputRegion::roundedRegion(rect, 12).contains(QPoint(101, 1)));
        // The pill: round at the top too.
        const QRegion pill = InputRegion::outlineRegion(rect, 12, 0, 12);
        QVERIFY(pill.contains(QPoint(200, 20)));
        QVERIFY(!pill.contains(QPoint(101, 1)) && !pill.contains(QPoint(98, 1)) && !pill.contains(QPoint(101, 38)));
        QVERIFY(InputRegion::outlineRegion(QRectF(100, 0, 200, 0), 12, 8, 0).isEmpty());
        // A shape with an ear or topR is an outline; a notification card is a rounded rect.
        const QVariantMap island{{QStringLiteral("rect"), rect}, {QStringLiteral("radius"), 12}, {QStringLiteral("ear"), 8}, {QStringLiteral("topR"), 0}};
        QCOMPARE(InputRegion::shapeRegion(island), notch);
        QCOMPARE(InputRegion::shapeRegion({{QStringLiteral("rect"), rect}, {QStringLiteral("radius"), 12}}), InputRegion::roundedRegion(rect, 12));
        QVERIFY(InputRegion::blurRegion({island}).contains(QPoint(98, 1)));
    }

    void fullScreenWatcherWithoutServiceLoadsNothing()
    {
        // Another instance (here: the test) already owns the name, so this one must neither load
        // nor, on destruction, unload the other instance's KWin script.
        // The name is taken on a second connection: on the watcher's own connection D-Bus would
        // answer "already yours" and the watcher would load its script into the real KWin.
        // If a real island is running it already owns the name, which tests the same thing.
        auto other = QDBusConnection::connectToBus(QDBusConnection::SessionBus, QStringLiteral("tst_watchers_other"));
        QVERIFY(other.isConnected());
        const bool mine = other.registerService(QStringLiteral("io.github.alnyz.DynamicIsland"));
        {
            FullScreenWatcher w;
            w.setEnabled(true);
            QVERIFY(!w.loaded());
        }
        if (mine)
            other.unregisterService(QStringLiteral("io.github.alnyz.DynamicIsland"));
        QDBusConnection::disconnectFromBus(QStringLiteral("tst_watchers_other"));
    }

    void notificationUrgency()
    {
        const QVariantMap critical = NotificationWatcher::describe(QStringLiteral("x"), QString(), QStringLiteral("t"), QString(), {{QStringLiteral("urgency"), 2}});
        QCOMPARE(critical.value(QStringLiteral("urgency")).toInt(), 2);
        const QVariantMap plain = NotificationWatcher::describe(QStringLiteral("x"), QString(), QStringLiteral("t"), QString(), {});
        QCOMPARE(plain.value(QStringLiteral("urgency")).toInt(), 1);
    }

    void testBluetoothDescribe()
    {
        const QVariantMap d = BluetoothWatcher::describe({{QStringLiteral("Alias"), QStringLiteral("Galaxy Buds2")}, {QStringLiteral("Icon"), QStringLiteral("audio-headset")}},
                                                         {{QStringLiteral("Percentage"), 82}}, true);
        QCOMPARE(d.value(QStringLiteral("name")).toString(), QStringLiteral("Galaxy Buds2"));
        QCOMPARE(d.value(QStringLiteral("icon")).toString(), QStringLiteral("audio-headset"));
        QCOMPARE(d.value(QStringLiteral("battery")).toInt(), 82);
        QCOMPARE(BluetoothWatcher::describe({{QStringLiteral("Name"), QStringLiteral("Mouse")}}, {}, false).value(QStringLiteral("battery")).toInt(), -1);
    }

    void testPlasmaSettings()
    {
        QTemporaryDir dir;
        QFile rc(dir.filePath(QStringLiteral("plasmanotifyrc")));
        QVERIFY(rc.open(QIODevice::WriteOnly));
        rc.write("[Applications][discord]\nSeen=true\n\n[Applications][brave-browser]\nSeen=true\n");
        rc.close();
        PlasmaSettings s(dir.path());

        s.setOsdEnabled(false);
        QCOMPARE(s.osdEnabled(), false);
        s.setOsdEnabled(true);
        QCOMPARE(s.osdEnabled(), true);

        s.setPopupsEnabled(false);
        QCOMPARE(s.popupsEnabled(QStringLiteral("discord")), false);
        QCOMPARE(s.popupsEnabled(QStringLiteral("brave-browser")), false);
        s.hidePopupsFor(QStringLiteral("org.telegram.desktop"));
        QCOMPARE(s.popupsEnabled(QStringLiteral("org.telegram.desktop")), false);
        s.setPopupsEnabled(true);
        QCOMPARE(s.popupsEnabled(QStringLiteral("discord")), true);
        QCOMPARE(s.popupsEnabled(QStringLiteral("org.telegram.desktop")), true);
    }

    void testJobReadProps()
    {
        DBusMessage *m = jobUpdate();
        const QVariantMap p = JobWatcher::readProps(m);
        QCOMPARE(p.value(QStringLiteral("title")).toString(), QStringLiteral("Copying"));
        QCOMPARE(p.value(QStringLiteral("percent")).toLongLong(), 64);
        QCOMPARE(p.value(QStringLiteral("totalBytes")).toLongLong(), 2147483648LL);
        QCOMPARE(p.value(QStringLiteral("descriptionValue2")).toString(), QStringLiteral("/home/alnyz/Downloads/big.bin"));
        dbus_message_unref(m);
    }

    void testJobKey()
    {
        DBusMessage *m = jobUpdate();
        QCOMPARE(JobWatcher::key(m), QStringLiteral(":1.131 /org/kde/notificationmanager/jobs/JobView_3"));
        dbus_message_unref(m);
    }

    void testOwnerGone()
    {
        JobWatcher w;
        QSignalSpy gone(&w, &JobWatcher::ownerGone);
        DBusMessage *left = ownerChanged(":1.131", "");
        DBusMessage *moved = ownerChanged(":1.140", ":1.140");
        w.handle(left);
        w.handle(moved);
        QCOMPARE(gone.count(), 1);
        QCOMPARE(gone.first().first().toString(), QStringLiteral(":1.131"));
        dbus_message_unref(left);
        dbus_message_unref(moved);
    }

    void testCameraScan()
    {
        QTemporaryDir proc;
        auto fakeProcess = [&](const QString &pid, const QString &comm, const QString &target) {
            QDir(proc.path()).mkpath(pid + QStringLiteral("/fd"));
            QFile f(proc.filePath(pid + QStringLiteral("/comm")));
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(comm.toUtf8() + "\n");
            f.close();
            QVERIFY(QFile::link(target, proc.filePath(pid + QStringLiteral("/fd/3"))));
        };
        fakeProcess(QStringLiteral("100"), QStringLiteral("brave"), QStringLiteral("/dev/video0"));
        fakeProcess(QStringLiteral("200"), QStringLiteral("konsole"), QStringLiteral("/dev/pts/1"));
        QCOMPARE(CameraWatcher::scan(proc.path()), QStringList{QStringLiteral("brave")});
    }

    void testLockAlertsOnlyForKeyPresses()
    {
        QTemporaryDir leds;
        QVERIFY(leds.isValid());
        const auto setLed = [&](const char *value) {
            QDir(leds.path()).mkpath(QStringLiteral("input2::numlock"));
            QFile f(leds.filePath(QStringLiteral("input2::numlock/brightness")));
            QVERIFY(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
            f.write(value);
        };
        setLed("1");
        CapsLockWatcher watcher;
        watcher.setLedRoot(leds.path());
        QSignalSpy pressed(&watcher, &CapsLockWatcher::numLockPressed);
        // Num Lock already on: switching the alerts on or off says nothing about the key.
        watcher.setEnabled(true);
        QCOMPARE(watcher.numLock(), true);
        QCOMPARE(pressed.count(), 0);
        watcher.setEnabled(false);
        QCOMPARE(watcher.numLock(), false);
        QCOMPARE(pressed.count(), 0);
        watcher.setEnabled(true);
        QCOMPARE(pressed.count(), 0);
        setLed("0");
        watcher.pollNow();
        QCOMPARE(pressed.count(), 1);
    }

    void testCapsLockRead()
    {
        QTemporaryDir leds;
        auto fakeLed = [&](const QString &name, const QString &value) {
            QDir(leds.path()).mkpath(name);
            QFile f(leds.filePath(name + QStringLiteral("/brightness")));
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(value.toUtf8() + "\n");
        };
        fakeLed(QStringLiteral("input2::numlock"), QStringLiteral("1"));
        fakeLed(QStringLiteral("input2::capslock"), QStringLiteral("0"));
        QVERIFY(!CapsLockWatcher::read(leds.path()));
        fakeLed(QStringLiteral("input11::capslock"), QStringLiteral("1"));
        QVERIFY(CapsLockWatcher::read(leds.path()));
        QVERIFY(!CapsLockWatcher::read(leds.filePath(QStringLiteral("missing"))));
        // Num Lock reads from its own LED.
        QVERIFY(CapsLockWatcher::read(leds.path(), QStringLiteral("numlock")));
        fakeLed(QStringLiteral("input2::numlock"), QStringLiteral("0"));
        QVERIFY(!CapsLockWatcher::read(leds.path(), QStringLiteral("numlock")));
        QVERIFY(!CapsLockWatcher::read(leds.path(), QStringLiteral("scrolllock")));
    }

    void testUpdatesParse()
    {
        QCOMPARE(UpdatesWatcher::parse(0, "linux 6.1-1 -> 6.2-1\nfoo 1-1 -> 1-2\n"), 2);
        QCOMPARE(UpdatesWatcher::parse(2, ""), 0);
        QCOMPARE(UpdatesWatcher::parse(1, "boom"), -1);
    }

    void testUpdatesList()
    {
        const QVariantList list = UpdatesWatcher::parseList("linux 6.1-1 -> 6.2-1\n  foo  1-1  ->  1-2 \nnot a package line\n\n");
        QCOMPARE(list.size(), 2);
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("linux"));
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("from")).toString(), QStringLiteral("6.1-1"));
        QCOMPARE(list.at(0).toMap().value(QStringLiteral("to")).toString(), QStringLiteral("6.2-1"));
        QCOMPARE(list.at(1).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("foo"));
        QVERIFY(UpdatesWatcher::parseList("").isEmpty());
    }

    void testUpdatesAur()
    {
        // With and without yay's age after the version.
        const auto list = UpdatesWatcher::parseAur(0, "foo-bin 1.0-1 -> 1.1-1 [2d]\nbar-git r5.abc-1 -> r6.def-1\n", "");
        QVERIFY(list);
        QCOMPARE(list->size(), 2);
        QCOMPARE(list->at(0).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("foo-bin"));
        QCOMPARE(list->at(0).toMap().value(QStringLiteral("to")).toString(), QStringLiteral("1.1-1"));
        QCOMPARE(list->at(1).toMap().value(QStringLiteral("to")).toString(), QStringLiteral("r6.def-1"));
        // Nothing to update, then a failed check: both exit 1.
        const auto none = UpdatesWatcher::parseAur(1, "", "\n");
        QVERIFY(none && none->isEmpty());
        QVERIFY(!UpdatesWatcher::parseAur(1, "", " -> request failed: no such host\n"));
        QVERIFY(!UpdatesWatcher::parseAur(2, "", ""));
    }

    void testUpdatesFlatpak()
    {
        const auto list = UpdatesWatcher::parseFlatpaks(0,
            "org.example.App/x86_64/stable\taaa\t1.0\tApp\n"
            "org.example.Same/x86_64/stable\tbbb\t2.0\tSame\n"
            "org.example.Platform.GL/x86_64/25.08\tccc\t26.1\tMesa\n"
            "org.example.Platform.GL/x86_64/26.08\tddd\t26.2\tMesa\n"
            "org.example.Codecs/x86_64/1\teee\t\t\n"
            "org.example.Current/x86_64/stable\tfff\t1.0\tCurrent\n"
            "\n"
            "app/org.example.App/x86_64/stable\taa2\t1.1\tApp\n"
            "app/org.example.Same/x86_64/stable\tbb2\t2.0\tSame\n"
            "runtime/org.example.Platform.GL/x86_64/26.08\tdd2\t26.3\tMesa\n"
            "runtime/org.example.Codecs/x86_64/1\tee2\t\t\n");
        QVERIFY(list);
        QStringList rows;
        for (const QVariant &item : *list) {
            const QVariantMap row = item.toMap();
            QVERIFY(row.value(QStringLiteral("flatpak")).toBool());
            // Nothing to fetch checksums from.
            QVERIFY(!row.contains(QStringLiteral("source")));
            rows.append(QStringList{row.value(QStringLiteral("name")).toString(), row.value(QStringLiteral("from")).toString(),
                                    row.value(QStringLiteral("to")).toString()}.join(QLatin1Char('|')));
        }
        // Commits when there's no version, or it's the same. Runtimes also have their branch.
        QCOMPARE(rows, QStringList({QStringLiteral("App|1.0|1.1"), QStringLiteral("Same|bbb|bb2"), QStringLiteral("Mesa 26.08|26.2|26.3"),
                                    QStringLiteral("org.example.Codecs 1|eee|ee2")}));

        // Installed for everyone and for the user, where only one of them is old.
        for (const QByteArray &installed : {QByteArray("a/x/s\tnew\t2\tA\na/x/s\told\t1\tA\n"), QByteArray("a/x/s\told\t1\tA\na/x/s\tnew\t2\tA\n")}) {
            const auto both = UpdatesWatcher::parseFlatpaks(0, installed + "\napp/a/x/s\tnew\t2\tA\n");
            QVERIFY(both && both->size() == 1);
            QCOMPARE(both->at(0).toMap().value(QStringLiteral("from")).toString(), QStringLiteral("1"));
        }

        // Nothing to update, nothing installed, then a failed check.
        const auto none = UpdatesWatcher::parseFlatpaks(0, "org.example.App/x86_64/stable\taaa\t1.0\tApp\n\n");
        QVERIFY(none && none->isEmpty());
        const auto empty = UpdatesWatcher::parseFlatpaks(0, "\n");
        QVERIFY(empty && empty->isEmpty());
        QVERIFY(!UpdatesWatcher::parseFlatpaks(1, "org.example.App/x86_64/stable\taaa\t1.0\tApp\n\n"));
    }

    // Like Flatpak, this stand-in hides translations without --all. Updating includes them.
    void testUpdatesFlatpakTranslations()
    {
        QTemporaryDir dir;
        QFile f(dir.filePath(QStringLiteral("flatpak")));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("#!/bin/sh\n"
                "case \"$1\" in list) kind=; commit=old;; *) kind=runtime/; commit=new;; esac\n"
                "printf '%sorg.example.Sdk/x86_64/1\\t%s\\t\\tSDK\\n' \"$kind\" $commit\n"
                "case \" $* \" in *' --all '*) printf '%sorg.example.Sdk.Locale/x86_64/1\\t%s\\t\\tSDK translations\\n' \"$kind\" $commit;; esac\n");
        f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
        f.close();
        QProcess p;
        QProcessEnvironment env;
        env.insert(QStringLiteral("PATH"), dir.path());
        p.setProcessEnvironment(env);
        p.start(QStringLiteral("/bin/bash"), {QStringLiteral("-c"), UpdatesWatcher::flatpakCheckScript()});
        QVERIFY(p.waitForFinished(10000));
        const auto list = UpdatesWatcher::parseFlatpaks(p.exitCode(), p.readAllStandardOutput());
        QVERIFY(list);
        QCOMPARE(list->size(), 2);
        QCOMPARE(list->at(1).toMap().value(QStringLiteral("name")).toString(), QStringLiteral("SDK translations 1"));
        QCOMPARE(list->at(1).toMap().value(QStringLiteral("from")).toString(), QStringLiteral("old"));
    }

    void testUpdatesTotal()
    {
        QCOMPARE(UpdatesWatcher::total(2, 3), 5);
        QCOMPARE(UpdatesWatcher::total(0, 0), 0);
        // One that failed doesn't hide the other's, but then it can't be said that all is up to date.
        QCOMPARE(UpdatesWatcher::total(-1, 3), 3);
        QCOMPARE(UpdatesWatcher::total(2, -1), 2);
        QCOMPARE(UpdatesWatcher::total(-1, 0), -1);
        QCOMPARE(UpdatesWatcher::total(0, -1), -1);
        QCOMPARE(UpdatesWatcher::total(-1, -1), -1);
    }

    void testAurLink()
    {
        const QString seen(40, QLatin1Char('a'));
        QCOMPARE(UpdatesWatcher::aurLink(QStringLiteral("foo-bin"), seen),
                 QStringLiteral("https://aur.archlinux.org/cgit/aur.git/diff/?h=foo-bin&id2=") + seen);
        // A plain + would be read as a space.
        QCOMPARE(UpdatesWatcher::aurLink(QStringLiteral("foo++"), seen),
                 QStringLiteral("https://aur.archlinux.org/cgit/aur.git/diff/?h=foo%2B%2B&id2=") + seen);
        // Never reviewed, or not a commit.
        for (const QString &none : {QString(), QStringLiteral("ref: refs/heads/master"), seen + QStringLiteral("&x")})
            QCOMPARE(UpdatesWatcher::aurLink(QStringLiteral("foo-bin"), none), QStringLiteral("https://aur.archlinux.org/cgit/aur.git/log/?h=foo-bin"));
    }

    void testVersionCommit()
    {
        const QString a(40, QLatin1Char('a')), b(40, QLatin1Char('b')), c(40, QLatin1Char('c')), d(40, QLatin1Char('d'));
        const auto info = [](const QString &commit, const QString &text) { return commit + QStringLiteral(":.SRCINFO:\t") + text + QLatin1Char('\n'); };
        const QString versions = info(a, QStringLiteral("epoch = 1")) + info(a, QStringLiteral("pkgver = 2.0")) + info(a, QStringLiteral("pkgrel = 1"))
            + info(b, QStringLiteral("pkgver = 1.0")) + info(b, QStringLiteral("pkgrel = 2")) + info(c, QStringLiteral("pkgver = 1.0"))
            + info(c, QStringLiteral("pkgrel = 2")) + info(d, QStringLiteral("pkgver = 1.0")) + info(d, QStringLiteral("pkgrel = 1"));
        const QStringList commits{a, b, c, d};
        QCOMPARE(UpdatesWatcher::versionCommit(commits, versions, QStringLiteral("1:2.0-1")), a);
        QCOMPARE(UpdatesWatcher::versionCommit(commits, versions, QStringLiteral("2.0-1")), QString());
        // Changed without a new version: the oldest shows every change.
        QCOMPARE(UpdatesWatcher::versionCommit(commits, versions, QStringLiteral("1.0-2")), c);
        QCOMPARE(UpdatesWatcher::versionCommit(commits, versions, QStringLiteral("1.0-1")), d);
        QCOMPARE(UpdatesWatcher::versionCommit(commits, QString(), QStringLiteral("1.0-1")), QString());
    }

    void testUpdateSources()
    {
        QCOMPARE(UpdatesWatcher::aurSource(QStringLiteral("foo++")), QStringLiteral("https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=foo%2B%2B"));
        const QString arch = QStringLiteral("https://gitlab.archlinux.org/archlinux/packaging/packages/");
        // Tags have no : or ~, and a + is safest encoded.
        QCOMPARE(UpdatesWatcher::officialLink(QStringLiteral("mesa"), QStringLiteral("1:26.2.5-1"), QStringLiteral("1:26.3~rc1+r2-1")),
                 arch + QStringLiteral("mesa/-/compare/1-26.2.5-1...1-26.3.rc1%2Br2-1"));
        QCOMPARE(UpdatesWatcher::officialSource(QStringLiteral("mesa"), QStringLiteral("1:26.2.6-1")), arch + QStringLiteral("mesa/-/raw/1-26.2.6-1/.SRCINFO"));
        for (const auto &[base, project] : {std::pair("libsigc++", "libsigcplusplus"), {"gtk2+extra", "gtk2-extra"}, {"tree", "unix-tree"}, {"python-sentry_sdk", "python-sentry_sdk"}})
            QCOMPARE(UpdatesWatcher::officialSource(QLatin1String(base), QStringLiteral("1-1")), arch + QLatin1String(project) + QStringLiteral("/-/raw/1-1/.SRCINFO"));
    }

    void testUpgradeScripts()
    {
        const QString yay = UpdatesWatcher::upgradeScript(QStringLiteral("yay"));
        QVERIFY(yay.startsWith(QStringLiteral("if ! { sudo -k && sudo -v && yay -Syu --repo --sudoloop --noconfirm; }; then\n")));
        // Only Enter runs it again, and then it asks.
        QVERIFY(yay.contains(QStringLiteral(" &&\n        { sudo -k && sudo -v && yay -Syu --repo || { read ")));
        const QString pacman = UpdatesWatcher::upgradeScript(QString());
        QVERIFY(pacman.startsWith(QStringLiteral("if ! { sudo -k && sudo -v && sudo pacman -Syu --noconfirm; }; then\n")));
        QVERIFY(pacman.contains(QStringLiteral(" &&\n        { sudo -k && sudo -v && sudo pacman -Syu || { read ")));

        // It's asked for at the start here too, but not kept going for the build scripts.
        const QString aur = UpdatesWatcher::aurUpgradeScript(QStringLiteral("paru"));
        QVERIFY(aur.startsWith(QStringLiteral("if ! { sudo -k && sudo -v && paru -Sua --noconfirm; }; then\n")));
        QVERIFY(aur.contains(QStringLiteral(" &&\n        { sudo -k && sudo -v && paru -Sua || { read ")));
        QVERIFY(!aur.contains(QStringLiteral("sudoloop")));

        // Flatpaks on their own need no sudo.
        const QString flatpaks = UpdatesWatcher::officialScript(false, true, QStringLiteral("yay"));
        QVERIFY(flatpaks.contains(QStringLiteral("flatpak update -y")) && !flatpaks.contains(QStringLiteral("sudo")));
        QCOMPARE(UpdatesWatcher::officialScript(true, false, QStringLiteral("yay")), yay);
        QCOMPARE(UpdatesWatcher::officialScript(false, false, QStringLiteral("yay")), yay);
        const QString both = UpdatesWatcher::officialScript(true, true, QStringLiteral("yay"));
        QCOMPARE(both, yay + QStringLiteral(" && ") + flatpaks);

        // Konsole and systemd-run would fill in variables, and nothing forces a conflict.
        for (const QString &script : {yay, pacman, aur, flatpaks, both}) {
            QVERIFY(!script.contains(QLatin1Char('$')));
            QVERIFY(!script.contains(QStringLiteral("--ask")) && !script.contains(QStringLiteral("--overwrite")));
        }
    }

    // Runs the script for real, where the only programs it can find are stand-ins.
    void testFlatpaksComeAfterPackages_data()
    {
        QTest::addColumn<bool>("packages");
        QTest::addColumn<QString>("works");
        QTest::addColumn<QByteArray>("input");
        QTest::addColumn<QString>("ran");
        const QString quiet = QStringLiteral("yay -Syu --repo --sudoloop --noconfirm"), ask = QStringLiteral("yay -Syu --repo"),
                      flatpak = QStringLiteral("flatpak update -y");
        const auto list = [](const QStringList &lines) { return lines.join(QLatin1Char('\n')); };
        QTest::newRow("only flatpaks") << false << QString() << QByteArray() << flatpak;
        QTest::newRow("both work") << true << quiet << QByteArray() << list({quiet, flatpak});
        QTest::newRow("works with questions") << true << ask << QByteArray("\n") << list({quiet, ask, flatpak});
        // Enter for the questions, then to close the window.
        QTest::newRow("stops twice") << true << QString() << QByteArray("\n\n\n") << list({quiet, ask});
        QTest::newRow("closed") << true << QString() << QByteArray() << quiet;
    }
    void testFlatpaksComeAfterPackages()
    {
        QFETCH(bool, packages);
        QFETCH(QString, works);
        QFETCH(QByteArray, input);
        QFETCH(QString, ran);
        QTemporaryDir dir;
        const auto program = [&dir](const QString &name, const QByteArray &text) {
            QFile f(dir.filePath(name));
            return f.open(QIODevice::WriteOnly) && f.write("#!/bin/sh\n" + text) > 0 && f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
        };
        QVERIFY(program(QStringLiteral("sudo"), "exit 0\n"));
        QVERIFY(program(QStringLiteral("yay"), "echo \"yay $*\" >> \"$LOG\"\n[ \"yay $*\" = \"$WORKS\" ]\n"));
        QVERIFY(program(QStringLiteral("flatpak"), "echo \"flatpak $*\" >> \"$LOG\"\n"));
        QProcess p;
        QProcessEnvironment env;
        env.insert(QStringLiteral("PATH"), dir.path());
        env.insert(QStringLiteral("LOG"), dir.filePath(QStringLiteral("log")));
        env.insert(QStringLiteral("WORKS"), works);
        p.setProcessEnvironment(env);
        p.start(QStringLiteral("/bin/bash"), {QStringLiteral("-c"), UpdatesWatcher::officialScript(packages, true, QStringLiteral("yay"))});
        p.write(input);
        p.closeWriteChannel();
        QVERIFY(p.waitForFinished(10000));
        QFile log(dir.filePath(QStringLiteral("log")));
        QVERIFY(log.open(QIODevice::ReadOnly));
        QCOMPARE(QString::fromUtf8(log.readAll()).trimmed(), ran);
    }

    void testUpgradeTerminal()
    {
        const QString path = QStringLiteral("/usr/bin/alacritty");
        const QStringList terminal = UpdatesWatcher::terminalCommand(path, QStringLiteral("a b"), false);
        QCOMPARE(terminal, QStringList({path, QStringLiteral("-e"), QStringLiteral("bash"), QStringLiteral("-c"), QStringLiteral("a b")}));
        const QStringList unit = UpdatesWatcher::terminalCommand(path, QStringLiteral("a b"), true);
        QCOMPARE(unit.first(), QStringLiteral("systemd-run"));
        QVERIFY(!unit.contains(QStringLiteral("--scope")));
        QCOMPARE(unit.mid(unit.indexOf(path)), terminal);
        // Without a terminal there's nothing to start, so the island can say so.
        QVERIFY(UpdatesWatcher::terminalCommand(QString(), QStringLiteral("a b"), true).isEmpty());
        QVERIFY(UpdatesWatcher::terminalCommand(QString(), QStringLiteral("a b"), false).isEmpty());
    }
};

QTEST_MAIN(TestWatchers)
#include "tst_watchers.moc"
