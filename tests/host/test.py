"""The island's real host and helper widget, with KDE's real library and desktop portal. Run with run.sh."""
import json, os, subprocess, sys, time, traceback
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

here, only = sys.argv[1], sys.argv[2:]
work = os.environ["HOSTTEST_WORK"]
address = os.environ["DBUS_SESSION_BUS_ADDRESS"]
if not address or address == os.environ["HOSTTEST_REAL_BUS"] or "/run/user/" in address or "WAYLAND_DISPLAY" in os.environ or "DISPLAY" in os.environ:
    sys.exit("This isn't a separate session: " + address)

bus = Gio.bus_get_sync(Gio.BusType.SESSION)
context = GLib.MainContext.default()
NOTIFY = ("org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications")
PORTAL = "org.freedesktop.impl.portal.desktop.plasmanotify"
PORTAL_IFACE = "org.freedesktop.impl.portal.Notification"
signals, results, procs = [], [], {}

def pump(seconds=0.0):
    end = time.monotonic() + seconds
    while True:
        while context.iteration(False): pass
        if time.monotonic() >= end: return
        time.sleep(0.01)
def wait(condition, seconds=6):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        pump()
        try:
            got = condition()
        except GLib.Error:
            got = None
        if got: return got
        time.sleep(0.03)
    return None
def check(name, ok, detail=""):
    results.append((name, bool(ok)))
    print(("PASS  " if ok else "FAIL  ") + name + (f"  [{detail}]" if detail != "" else ""), flush=True)
    return bool(ok)
def call(dest, path, iface, method, args=None, reply=None, timeout=5000):
    return bus.call_sync(dest, path, iface, method, args, GLib.VariantType(reply) if reply else None, 0, timeout, None)
def owner(name):
    try:
        return call("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetNameOwner", GLib.Variant("(s)", (name,))).unpack()[0]
    except GLib.Error:
        return None
def control(who, name, **args):
    out = call("test." + who, "/Control", "test.Control", "call", GLib.Variant("(ss)", (name, json.dumps(args) if args else ""))).unpack()[0]
    return json.loads(out) if out[:1] in "[{" else out
def raw(who, method):
    r = call("test." + who, "/Control", "test.Control", method).unpack()
    return r[0] if r else None
def start(who, file, *flags):
    log = open(f"{work}/{who}.log", "a")
    procs[who] = subprocess.Popen([os.environ["HOSTTEST_BINARY"], f"{here}/{file}", "test." + who, *flags], stdout=log, stderr=log)
    return wait(lambda: owner("test." + who), 12)
def stop(who):
    p = procs.pop(who, None)
    if p:
        p.kill(); p.wait()
        wait(lambda: not owner("test." + who))
def stop_all():
    for who in list(procs): stop(who)
    pump(0.2)
def notify(summary, body="", actions=(), hints=None, app="Example", replaces=0, timeout=0, entry="org.example.direct"):
    h = {"desktop-entry": GLib.Variant("s", entry)} if entry else {}
    h.update(hints or {})
    return call(*NOTIFY, "Notify", GLib.Variant("(susssasa{sv}i)", (app, replaces, "", summary, body, list(actions), h, timeout))).unpack()[0]
def row(summary, model="popups"):
    return next((r for r in reversed(control("host", model)) if r["summary"] == summary), None)
def got(member, *args):
    return any(m == member and all(a == b for a, b in zip(v, args)) for m, v in signals)
def config(group, key, value):
    cmd = ["kwriteconfig6", "--notify", "--file", "plasmanotifyrc"]
    for g in group: cmd += ["--group", g]
    subprocess.run(cmd + ["--key", key] + (["--delete", ""] if value is None else ["--type", "bool", value]), check=True, capture_output=True)

def on_signal(conn, sender, path, iface, member, params, *_):
    signals.append((member, params.unpack()))
bus.signal_subscribe(None, "org.freedesktop.Notifications", None, None, None, 0, on_signal)
bus.signal_subscribe(None, PORTAL_IFACE, "ActionInvoked", None, None, 0, lambda c, s, p, i, m, v, *_: signals.append(("PortalAction", v.unpack())))
bus.signal_subscribe(None, "org.kde.JobViewV3", None, None, None, 0, lambda c, s, p, i, m, v, *_: signals.append((m, (p,))))

# A Flatpak-like app that exports its actions.
app_calls = []
def app_method(conn, sender, path, iface, method, params, inv):
    app_calls.append((method, params.unpack())); inv.return_value(None)
app_xml = """<node><interface name="org.freedesktop.Application"><method name="ActivateAction">
<arg type="s" direction="in"/><arg type="av" direction="in"/><arg type="a{sv}" direction="in"/></method></interface></node>"""
bus.register_object("/org/example/portal", Gio.DBusNodeInfo.new_for_xml(app_xml).interfaces[0], app_method, None, None)
Gio.bus_own_name_on_connection(bus, "org.example.portal", 0, None, None)

def portal_add(ident, title, **extra):
    props = {"title": GLib.Variant("s", title), "body": GLib.Variant("s", "1 < 2")}
    props.update(extra)
    call(PORTAL, "/org/freedesktop/portal/desktop", PORTAL_IFACE, "AddNotification", GLib.Variant("(ssa{sv})", ("org.example.portal", ident, props)))

def test_claims():
    start("host", "Host.qml")
    n, p = wait(lambda: owner(NOTIFY[0])), wait(lambda: owner(PORTAL))
    check("the host gets direct notifications", n and n == owner("test.host"))
    check("the host gets portal notifications", p and p == owner("test.host"))
    check("it leaves the job service alone", not owner("org.kde.kuiserver") and not owner("org.kde.JobViewServer"))
    info = call(*NOTIFY, "GetServerInformation").unpack()
    check("it's called Plasma by KDE", info[:2] == ("Plasma", "KDE"), info)
    check("the host knows it has both", wait(lambda: control("host", "state")["state"] == "active"))
    start("info", "Info.qml")
    r = wait(lambda: (lambda s: s if s["available"] else None)(control("info", "state")))
    check("KDE's settings page would enable its controls (checked from another process)", r, r or control("info", "state"))

def test_direct():
    start("host", "Host.qml")
    wait(lambda: owner(NOTIFY[0]))
    pixels = GLib.Variant("(iiibiiay)", (1, 1, 4, True, 8, 4, b"\xff\x00\x00\xff"))
    n = notify("Hello", "<b>Bold</b> &amp; <a href=\"https://example.org\">link</a>", ["default", "Open", "mark", "Mark as read"],
               {"image-data": pixels, "x-kde-urls": GLib.Variant("as", ["file:///tmp/example.png"])})
    r = wait(lambda: row("Hello"))
    check("a direct notification arrives, with formatting", r and r["body"].startswith("<b>Bold</b>") and "href" in r["body"], r and r["body"])
    check("with its app's name, picture and file", r and r["entry"] == "org.example.direct" and r["hasImage"] and r["urls"] == ["file:///tmp/example.png"], r and (r["app"], r["hasImage"], r["urls"]))
    check("with its buttons and click action", r and r["actions"] == ["mark"] and r["labels"] == ["Mark as read"] and r["hasDefault"])
    control("host", "action", summary="Hello", action="mark")
    check("a button reaches the app", wait(lambda: got("ActionInvoked", n, "mark")))
    check("which closes it", wait(lambda: not row("Hello")))
    n = notify("Clicked", actions=["default", "Open"])
    wait(lambda: row("Clicked"))
    control("host", "default", summary="Clicked")
    check("a click reaches the app", wait(lambda: got("ActionInvoked", n, "default")))
    wait(lambda: not row("Clicked"))
    n = notify("First words")
    wait(lambda: row("First words"))
    m = notify("Hello again", replaces=n)
    check("an update replaces it", m == n and wait(lambda: row("Hello again")) and not row("First words"))
    control("host", "close", summary="Hello again")
    closed = wait(lambda: got("NotificationClosed", n, 2))
    check("closing it tells the app it was dismissed", closed, [v for m, v in signals if m == "NotificationClosed"])
    check("and it's gone", wait(lambda: not row("Hello again")))
    n = notify("Chat", "hi", ["inline-reply", "Reply"])
    check("a typed reply is offered", wait(lambda: (row("Chat") or {}).get("hasReply")))
    control("host", "reply", summary="Chat", text="on my way")
    check("a typed reply reaches the app", wait(lambda: got("NotificationReplied", n, "on my way")))
    n = notify("Brief")
    wait(lambda: row("Brief"))
    control("host", "expire", summary="Brief")
    check("one whose time runs out tells the app, and is in the history", wait(lambda: got("NotificationClosed", n, 1)) and row("Brief", "recorded"))
    check("it's gone from the popups", wait(lambda: not row("Brief")))
    n = notify("Kept", actions=["ok", "OK"])
    wait(lambda: row("Kept"))
    control("host", "expire", summary="Kept")
    check("one with a button leaves the screen but still works, as in Plasma", wait(lambda: not row("Kept")) and row("Kept", "live") and not got("NotificationClosed", n))
    control("host", "action", summary="Kept", action="ok")
    check("and its button reaches the app from the history", wait(lambda: got("ActionInvoked", n, "ok")))
    check("which is then done with", wait(lambda: not row("Kept", "live")))
    notify("Passing", actions=["ok", "OK"], hints={"transient": GLib.Variant("b", True)})
    wait(lambda: row("Passing"))
    control("host", "expire", summary="Passing")
    check("a passing one isn't kept", wait(lambda: not row("Passing") and not row("Passing", "live")) and not row("Passing", "recorded"))
    notify("Urgent", hints={"urgency": GLib.Variant("y", 2)}, timeout=-1)
    r = wait(lambda: row("Urgent"))
    check("an urgent one stays until it's closed", r and r["timeout"] == 0 and r["urgency"] == 2 and r["front"], r and r["timeout"])
    notify("Usual", timeout=-1)
    check("one without a time gets KDE's", wait(lambda: (row("Usual") or {}).get("timeout") == -1) and control("host", "state")["timeout"] == 5000, control("host", "state")["timeout"])
    # A resident one isn't closed by its buttons, but an update is recorded once.
    n = notify("Player", actions=["next", "Next"], hints={"resident": GLib.Variant("b", True)})
    wait(lambda: row("Player"))
    control("host", "action", summary="Player", action="next")
    wait(lambda: got("ActionInvoked", n, "next"))
    pump(0.5)
    check("a lasting one isn't closed by its buttons", row("Player"))
    notify("Player 2", replaces=n)
    wait(lambda: row("Player 2", "recorded"))
    check("an update is recorded as one", [r["replaces"] for r in control("host", "recorded") if r["summary"] in ("Player", "Player 2")] == [0, 1])
    n = notify("Withdrawn")
    wait(lambda: row("Withdrawn"))
    call(*NOTIFY, "CloseNotification", GLib.Variant("(u)", (n,)))
    check("the app can take one back", wait(lambda: not row("Withdrawn")))

def test_portal():
    start("host", "Host.qml")
    wait(lambda: owner(PORTAL))
    buttons = GLib.Variant("aa{sv}", [{"label": GLib.Variant("s", "Mark"), "action": GLib.Variant("s", "app.mark"), "target": GLib.Variant("s", "chat-1")},
                                      {"label": GLib.Variant("s", "Other"), "action": GLib.Variant("s", "other")}])
    portal_add("one", "From a Flatpak", buttons=buttons, **{"default-action": GLib.Variant("s", "app.open")})
    r = wait(lambda: row("From a Flatpak"))
    check("a portal notification arrives, as plain text", r and r["body"] == "1 &lt; 2" and r["entry"] == "org.example.portal", r and r["body"])
    check("with its buttons and click action", r and len(r["actions"]) == 2 and r["hasDefault"], r and (r["actions"], r["labels"]))
    if r and r["actions"]:
        control("host", "action", summary="From a Flatpak", action=r["actions"][0])
        check("a button runs the app's own action, with its target", wait(lambda: any(m == "ActivateAction" and v[0] == "mark" for m, v in app_calls)), app_calls[-1:] )
        check("its target is right", any(v[0] == "mark" and "chat-1" in v[1] for m, v in app_calls))
        portal_add("one", "From a Flatpak", buttons=buttons, **{"default-action": GLib.Variant("s", "app.open")})
        wait(lambda: (row("From a Flatpak") or {}).get("actions"))
        control("host", "action", summary="From a Flatpak", action=r["actions"][1])
        check("other buttons go back through the portal", wait(lambda: any(m == "PortalAction" and v[:3] == ("org.example.portal", "one", "other") for m, v in signals)))
    portal_add("two", "Another", **{"default-action": GLib.Variant("s", "app.open")})
    wait(lambda: row("Another"))
    control("host", "default", summary="Another")
    check("a click runs the app's click action", wait(lambda: any(v[0] == "open" for m, v in app_calls)))
    portal_add("one", "From a Flatpak")
    wait(lambda: row("From a Flatpak"))
    portal_add("one", "Updated")
    check("the same id again is an update", wait(lambda: row("Updated")) and not row("From a Flatpak"))
    call(PORTAL, "/org/freedesktop/portal/desktop", PORTAL_IFACE, "RemoveNotification", GLib.Variant("(ss)", ("org.example.portal", "one")))
    check("the app can take it back", wait(lambda: not row("Updated")))

def real_portal():
    log = open(f"{work}/portal.log", "a")
    procs["portal"] = subprocess.Popen(["/usr/lib/xdg-desktop-portal", "-v"], stdout=log, stderr=log)
    return wait(lambda: owner("org.freedesktop.portal.Desktop"), 15)
def through_portal(ident, title):
    call("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.Notification", "AddNotification",
         GLib.Variant("(sa{sv})", (ident, {"title": GLib.Variant("s", title), "body": GLib.Variant("s", "x")})), timeout=20000)

def test_real_portal():
    start("host", "Host.qml")
    wait(lambda: owner(PORTAL))
    check("the real desktop portal starts", real_portal())
    through_portal("r1", "Through the portal")
    check("it delivers to the host", wait(lambda: row("Through the portal")))
    # The host restarts while the portal keeps running.
    stop("host")
    start("host", "Host.qml")
    wait(lambda: owner(PORTAL))
    through_portal("r2", "After a restart")
    check("it finds the host again after a restart", wait(lambda: row("After a restart")))

def test_settings():
    start("host", "Host.qml")
    wait(lambda: owner(NOTIFY[0]))
    notify("Before", entry="org.example.quiet")
    check("an app's popups show by default", wait(lambda: row("Before")))
    config(["Applications", "org.example.quiet"], "ShowPopups", "false")
    check("turning its popups off in KDE's settings works at once", wait(lambda: not row("Before")))
    notify("Quiet", entry="org.example.quiet")
    check("and its next one only goes to the history", wait(lambda: row("Quiet", "recorded")) and not row("Quiet"))
    config(["Applications", "org.example.quiet"], "ShowInHistory", "false")
    pump(1)
    notify("Unkept", entry="org.example.quiet")
    pump(1)
    check("turning off its history works too", not row("Unkept", "recorded") and not row("Unkept"))
    config(["Applications", "org.example.quiet"], "ShowPopups", None)
    config(["Applications", "org.example.quiet"], "ShowInHistory", None)
    pump(1)
    notify("Heard", entry="org.example.quiet")
    check("and turning them back on", wait(lambda: row("Heard", "recorded") and row("Heard")))
    notify("From a new app")
    text = wait(lambda: (lambda t: t if "[Applications][org.example.direct]" in t and "Seen=true" in t else None)(open(f"{work}/config/plasmanotifyrc").read()))
    check("a new app is added to KDE's settings page", text)

def test_menu():
    """The island's own menu for KDE's settings, in the same process as the host."""
    start("host", "Host.qml")
    wait(lambda: control("host", "state")["state"] == "active")
    put = lambda option, on, entry="org.example.quiet", service="": control("host", "setApp", entry=entry, service=service, option=option, on=on)
    load = lambda entry="org.example.quiet", service="": control("host", "appSettings", entry=entry, service=service)
    shown = lambda name, **k: (notify(name, **k), wait(lambda: row(name), 2))[1]
    quiet = dict(entry="org.example.quiet")
    check("its popups show", shown("Menu 1", **quiet))
    put("popups", False)
    check("turning them off in the menu clears the one that's up", wait(lambda: not row("Menu 1")))
    check("and the next doesn't show", not shown("Menu 2", **quiet))
    put("popups", True)
    check("turning them back on works at once", shown("Menu 3", **quiet))
    put("history", False); pump(0.5)
    notify("Menu 4", **quiet); pump(1)
    check("turning off its history does too", row("Menu 4") and not row("Menu 4", "recorded"))
    put("history", True)
    put("dnd", True)
    control("host", "silence", minutes=0); wait(lambda: control("host", "state")["inhibited"])
    check("it can show during do not disturb", shown("Menu 5", **quiet))
    put("dnd", False)
    check("or not", not shown("Menu 6", **quiet))
    control("host", "clearDnd"); wait(lambda: not control("host", "state")["inhibited"])

    service = dict(entry="", hints={"x-kde-appname": GLib.Variant("s", "exampleservice")})
    r = shown("Service 1", **service)
    check("a service's notifications say which it is", r and r["service"] == "exampleservice" and not r["entry"], r and (r["service"], r["entry"]))
    check("and, if they don't say it, not which kind they are", r and r["event"] == "", r and r["event"])
    kind = dict(entry="", hints={"x-kde-appname": GLib.Variant("s", "exampleservice"), "x-kde-eventId": GLib.Variant("s", "one")})
    r = shown("Service kind", **kind)
    check("KDE's library passes on which kind one is", r and r["event"] == "one" and r["service"] == "exampleservice", r and (r["event"], r["service"]))
    check("in the history too", (row("Service kind", "live") or r or {}).get("event") == "one")
    found = load("", "exampleservice")
    check("and its events are found", [e["id"] for e in found["events"]] == ["one"] and found["name"] == "Example service" and not found["other"])
    put("popups", False, "", "exampleservice")
    check("turning off a service's popups works", not shown("Service 2", **service))
    check("only for that service", shown("Unknown 1", entry=""))
    put("popups", True, "", "exampleservice")
    check("and turning them back on", shown("Service 3", **service))
    put("popups", False, "", "")
    check("and for apps that can't be told apart", not shown("Unknown 2", entry="") and shown("Service 4", **service))
    put("popups", True, "", "")
    check("nothing is left behind", "ShowPopups" not in open(f"{work}/config/plasmanotifyrc").read())

def dnd_until(seconds):
    cmd = ["kwriteconfig6", "--notify", "--file", "plasmanotifyrc", "--group", "DoNotDisturb", "--key", "Until"]
    # KDE's own format: year,month,day,hour,minute,second.
    until = time.localtime(time.time() + (seconds or 0))
    value = ["--delete"] if seconds is None else [",".join(str(n) for n in until[:6])]
    subprocess.run(cmd + value, check=True, capture_output=True)

def test_dnd():
    start("host", "Host.qml")
    wait(lambda: owner(NOTIFY[0]))
    inhibited = lambda: call(NOTIFY[0], NOTIFY[1], "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (NOTIFY[2], "Inhibited"))).unpack()[0]
    check("do not disturb starts off", not control("host", "state")["inhibited"])
    dnd_until(3600)
    check("it turns on with KDE's own setting", wait(lambda: control("host", "state")["inhibited"]))
    check("and other apps can see that", wait(inhibited))
    notify("Normal one")
    notify("Urgent one", hints={"urgency": GLib.Variant("y", 2)})
    check("an urgent one still shows", wait(lambda: row("Urgent one")))
    check("a normal one waits in the history", wait(lambda: row("Normal one", "recorded")) and not row("Normal one"))
    before = {r["id"] for r in control("host", "popups")}
    dnd_until(None)
    check("it turns off again", wait(lambda: not control("host", "state")["inhibited"]))
    summary = wait(lambda: [r for r in control("host", "popups") if r["id"] not in before and r["summary"] != "Normal one"])
    check("then a summary of what was missed shows", summary, summary and summary[0]["summary"])
    if summary:
        control("host", "default", summary=summary[0]["summary"])
        check("clicking it asks for the history", wait(lambda: control("host", "state")["asked"] == 1))
    cookie = call(*NOTIFY, "Inhibit", GLib.Variant("(ssa{sv})", ("org.example.direct", "Presenting", {}))).unpack()[0]
    check("an app can turn it on", wait(lambda: control("host", "state")["inhibited"]))
    call(*NOTIFY, "UnInhibit", GLib.Variant("(u)", (cookie,)))
    check("and off again", wait(lambda: not control("host", "state")["inhibited"]))
    call(*NOTIFY, "Inhibit", GLib.Variant("(ssa{sv})", ("org.example.direct", "Presenting", {})))
    wait(lambda: control("host", "state")["inhibited"])
    control("host", "clearDnd")
    check("turning it off by hand ends apps' too", wait(lambda: not control("host", "state")["inhibited"]))
    dnd_until(3)
    check("it turns on for a while", wait(lambda: control("host", "state")["inhibited"]))
    check("and off by itself when that's over", wait(lambda: not control("host", "state")["inhibited"], 8))
    control("host", "silence", minutes=0)
    check("the island can turn it on", wait(lambda: control("host", "state")["inhibited"]) and wait(inhibited))
    saved = lambda: next((l[6:].strip().split(",") for l in open(f"{work}/config/plasmanotifyrc") if l.startswith("Until=")), [])
    check("saved the way KDE saves it, for a year", wait(lambda: len(saved()) >= 6 and int(saved()[0]) == time.localtime().tm_year + 1), saved())
    control("host", "clearDnd")
    check("and off", wait(lambda: not control("host", "state")["inhibited"]))
    control("host", "silence", minutes=0.05)
    check("or on for a while, after which it's off", wait(lambda: control("host", "state")["inhibited"]) and wait(lambda: not control("host", "state")["inhibited"], 8))

def test_shortcut():
    procs["accel"] = subprocess.Popen(["python3", "-I", f"{here}/fake_kglobalaccel.py"])
    wait(lambda: owner("org.kde.kglobalaccel"))
    start("host", "Host.qml", "shortcut")
    reg = wait(lambda: [r for r in call("org.kde.kglobalaccel", "/fake", "test.Fake", "Registered").unpack()[0] if r[:2] == ["plasmashell", "toggle do not disturb"]])
    check("the host registers KDE's do-not-disturb shortcut", reg, reg and reg[0])
    pump(0.5)
    call("org.kde.kglobalaccel", "/fake", "test.Fake", "Press", GLib.Variant("(ss)", ("plasmashell", "toggle do not disturb")))
    check("pressing it reaches the host", wait(lambda: control("host", "state")["dnd"] == 1))
    call("org.kde.kglobalaccel", "/fake", "test.Fake", "Press", GLib.Variant("(ss)", ("plasmashell", "clear history")))
    check("and so does the one to clear the history", wait(lambda: control("host", "state")["cleared"] == 1) and control("host", "state")["dnd"] == 1)

def test_restart():
    # Nothing hosts notifications: D-Bus starts KDE's helper, which waits for a host.
    replies = []
    bus.call(*NOTIFY, "Notify", GLib.Variant("(susssasa{sv}i)", ("Example", 0, "", "Sent while away", "", [], {}, 0)), None, 0, 25000, None,
             lambda c, res: replies.append(c.call_finish(res)) if not replies else None)
    pump(2)
    check("a direct one waits while there's no host", not replies and not owner("test.host"))
    start("host", "Host.qml")
    check("and arrives once there is", wait(lambda: row("Sent while away"), 10) and wait(lambda: replies))
    stop("host")
    try:
        portal_add("p", "Portal while away"); failed = False
    except GLib.Error as e:
        failed = str(e.message)
    check("without a start file, a portal one is lost (why we'd add one)", failed, str(failed)[:90])
    with open(f"{work}/services/portal.service", "w") as f:
        f.write(f"[D-BUS Service]\nName={PORTAL}\nExec=/usr/bin/plasma_waitforname {PORTAL}\n")
    call("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ReloadConfig")
    done = []
    bus.call(PORTAL, "/org/freedesktop/portal/desktop", PORTAL_IFACE, "AddNotification",
             GLib.Variant("(ssa{sv})", ("org.example.portal", "q", {"title": GLib.Variant("s", "Portal waited")})), None, 0, 25000, None,
             lambda c, res: done.append(c.call_finish(res)))
    pump(2)
    check("with one, it waits too", not done)
    start("host", "Host.qml")
    check("and arrives", wait(lambda: row("Portal waited"), 10))
    os.remove(f"{work}/services/portal.service")
    call("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ReloadConfig")

def test_handover():
    start("plasma", "Plasma.qml", "master")
    check("with its widget off, Plasma and the helper widget leave notifications free", wait(lambda: owner("org.kde.kuiserver")) and not owner(NOTIFY[0]) and not owner(PORTAL))
    start("host", "Host.qml")
    check("so the host takes both", wait(lambda: control("host", "state")["state"] == "active"))
    notify("On screen")
    wait(lambda: control("host", "cards") == ["On screen"])
    control("plasma", "widget")
    check("turning the widget back on gives Plasma the direct ones", wait(lambda: owner(NOTIFY[0]) == owner("test.plasma")))
    check("the host notices", wait(lambda: control("host", "state")["state"] == "lost"))
    check("lets go of the portal, so they aren't split", wait(lambda: owner(PORTAL) != owner("test.host")))
    check("takes its cards away", wait(lambda: control("host", "cards") == []))
    pump(1)
    check("and doesn't try again", control("host", "state")["state"] == "lost" and owner(NOTIFY[0]) == owner("test.plasma"))
    stop("host"); stop("plasma")
    start("plasma", "Plasma.qml", "master")
    control("plasma", "widget")
    check("after restarting, Plasma has both", wait(lambda: owner(NOTIFY[0]) == owner("test.plasma") and owner(PORTAL) == owner("test.plasma")))
    start("host", "Host.qml")
    pump(1)
    check("a host that starts then claims neither", owner(NOTIFY[0]) == owner("test.plasma") and owner(PORTAL) == owner("test.plasma") and control("host", "state")["state"] == "waiting")

def test_cards():
    start("host", "Host.qml")
    wait(lambda: control("host", "state")["state"] == "active")
    ids = {}
    for name in "ABCDE":
        ids[name] = notify(name)
        wait(lambda: row(name))
    check("three show, in the order they came", wait(lambda: control("host", "cards") == ["A", "B", "C"]), control("host", "cards"))
    call(*NOTIFY, "CloseNotification", GLib.Variant("(u)", (ids["B"],)))
    check("when one goes, the next is added on the right", wait(lambda: control("host", "cards") == ["A", "C", "D"]), control("host", "cards"))
    notify("C changed", replaces=ids["C"])
    check("an update stays where it is", wait(lambda: control("host", "cards") == ["A", "C changed", "D"]), control("host", "cards"))
    notify("Short", timeout=300)
    pump(1.5)
    check("one that's waiting for room doesn't run out", row("Short") and "Short" not in control("host", "cards"))
    for name in ("A", "D"): call(*NOTIFY, "CloseNotification", GLib.Variant("(u)", (ids[name],)))
    check("it's shown when there's room", wait(lambda: "Short" in control("host", "cards")), control("host", "cards"))
    check("and then does", wait(lambda: "Short" not in control("host", "cards")))
    dnd_until(3600)
    check("do not disturb clears the screen", wait(lambda: control("host", "cards") == []), control("host", "cards"))

def test_trap():
    # The same two properties can claim notifications or not: why the helper turns jobs on last.
    def claims(body):
        with open(f"{work}/Trap.qml", "w") as f:
            f.write("import QtQuick\nimport org.kde.notificationmanager as NM\nItem { function command(n, j) { return '' }\n" + body + "}")
        log = open(f"{work}/trap.log", "a")
        procs["trap"] = subprocess.Popen([os.environ["HOSTTEST_BINARY"], f"{work}/Trap.qml", "test.trap", "master"], stdout=log, stderr=log)
        wait(lambda: owner("test.trap"), 12)
        pump(0.8)
        out = bool(owner(NOTIFY[0]) or owner(PORTAL))
        stop_all()
        wait(lambda: not owner(NOTIFY[0]))
        return out
    check("a jobs-only model can claim notifications (the trap)", claims("NM.Notifications { showNotifications: false; showJobs: true }"))
    check("turning jobs on last never does", not claims("NM.Notifications { showNotifications: false; Component.onCompleted: showJobs = true }"))
    check("whichever is written first", not claims("NM.Notifications { Component.onCompleted: showJobs = true; showNotifications: false }"))

def test_helper():
    for order in ("", "late"):
        helper_works(order)
        stop_all()

def helper_works(order):
    flags = ["island"] + ([order] if order else [])
    start("plasma", "Plasma.qml", "master")
    wait(lambda: owner("org.kde.kuiserver"))
    # KJob::Killable | KJob::Suspendable
    request = lambda caps: call("org.kde.kuiserver", "/JobViewServer", "org.kde.JobViewServerV2", "requestView",
                                GLib.Variant("(sia{sv})", ("org.example.direct", caps, {"immediate": GLib.Variant("b", True)}))).unpack()[0]
    path = request(3)
    ident = path.rsplit("_", 1)[1]
    update = lambda p, **v: call("org.kde.kuiserver", p, "org.kde.JobViewV3", "update", GLib.Variant("(a{sv})", (v,)))
    update(path, title=GLib.Variant("s", "Copying"), percent=GLib.Variant("u", 10))
    pump(0.5)
    start("host", "Host.qml", *flags)
    when = " (its name comes last)" if order else ""
    job = lambda i=ident: control("host", "jobs")["jobs"].get(i)
    check("an island that starts later is told about a running copy, by the number in its path" + when, wait(job, 8) == {"canPause": True, "canCancel": True, "paused": False}, control("host", "jobs"))
    if not job(): return
    control("host", "job", id=ident, action="pause")
    check("Pause reaches the copy" + when, wait(lambda: got("suspendRequested", path)))
    update(path, suspended=GLib.Variant("b", True))
    check("and the island sees it's paused" + when, wait(lambda: (job() or {}).get("paused")))
    control("host", "job", id=ident, action="resume")
    check("Resume reaches it" + when, wait(lambda: got("resumeRequested", path)))
    update(path, suspended=GLib.Variant("b", False))
    other = request(0)
    update(other, title=GLib.Variant("s", "Fixed"), percent=GLib.Variant("u", 1))
    check("a job that can't be stopped has no buttons" + when, wait(lambda: job(other.rsplit("_", 1)[1]) == {"canPause": False, "canCancel": False, "paused": False}))
    stop("host")
    start("host", "Host.qml", *flags)
    check("a restarted island is told again" + when, wait(job, 8))
    control("host", "job", id=ident, action="cancel")
    check("Cancel reaches it" + when, wait(lambda: got("cancelRequested", path)))
    call("org.kde.kuiserver", path, "org.kde.JobViewV3", "terminate", GLib.Variant("(usa{sv})", (1, "", {})))
    check("a finished job is gone" + when, wait(lambda: not job()))
    check("the host keeps notifications throughout" + when, control("host", "state")["state"] == "active")
    stop("plasma")
    check("without Plasma there are no buttons left" + when, wait(lambda: control("host", "jobs") == {"connected": False, "jobs": {}}))
    signals.clear()

def test_app():
    """The whole app, as it's installed: what it does as it starts."""
    app = os.environ["HOSTTEST_APP"]
    if not check("the island is built", os.path.exists(app)): return
    rc, conf = f"{work}/config/plasmanotifyrc", f"{work}/config/dynamic-island.conf"
    old = open(rc).read() if os.path.exists(rc) else None
    popups = "[Applications][@other]\nSeen=true\n\n[Applications][org.example.direct]\nSeen=true\n\n[Applications][org.kept]\nShowPopups=true\n"
    def run(hosting):
        open(rc, "w").write(popups)
        open(conf, "w").write(f"[host]\nenabled={'true' if hosting else 'false'}\n")
        log = open(f"{work}/app.log", "a")
        procs["app"] = subprocess.Popen([app], stdout=log, stderr=log)
    try:
        run(True)
        check("as the host it takes both", wait(lambda: owner(NOTIFY[0]) and owner(NOTIFY[0]) == owner(PORTAL), 12))
        pump(3)
        # It follows these itself now: turned off, it would show nothing.
        check("and leaves every app's popups as they are", open(rc).read() == popups, open(rc).read() if open(rc).read() != popups else "")
        notify("From an app that isn't known", entry="")
        pump(1)
        check("also once one has arrived", "ShowPopups=false" not in open(rc).read())
        stop("app")
        run(False)
        check("with Plasma as the host it turns Plasma's popups off, as before", wait(lambda: "ShowPopups=false" in open(rc).read(), 12))
        check("and claims nothing", not owner(NOTIFY[0]) and not owner(PORTAL))
        stop("app")
        bad = [l for l in open(f"{work}/app.log", errors="replace") if any(w in l for w in ("Binding loop", "TypeError", "ReferenceError"))]
        check("nothing in it fails", not bad, bad[:2] or "")
    finally:
        stop("app")
        os.remove(conf)
        if old is None: os.remove(rc)
        else: open(rc, "w").write(old)

subprocess.run(["kbuildsycoca6"], capture_output=True)
for name, test in [(k[5:], v) for k, v in list(globals().items()) if k.startswith("test_")]:
    if only and name not in only: continue
    print(f"\n== {name}", flush=True)
    signals.clear(); app_calls.clear()
    try:
        test()
    except Exception as e:
        check(f"{name} finished", False, f"{type(e).__name__}: {e}")
        traceback.print_exc(limit=2)
    stop_all()
failed = [n for n, ok in results if not ok]
print(f"\n{len(results) - len(failed)} of {len(results)} passed")
for n in failed: print("  failed:", n)
if failed or os.environ.get("HOSTTEST_LOGS"):
    for who in ("host", "plasma", "info", "app"):
        f = f"{work}/{who}.log"
        if os.path.exists(f):
            lines = sorted(set(open(f, errors="replace").read().splitlines()))
            print(f"-- {who} log"); print("\n".join("   " + l[:200] for l in lines[:12]))
sys.exit(bool(failed))
