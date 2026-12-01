# Stands in for KWin's shortcut service: remembers what's registered, and presses it on request.
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib
xml = """<node>
<interface name="org.kde.KGlobalAccel">
 <method name="doRegister"><arg type="as" direction="in"/></method>
 <method name="setShortcutKeys"><arg type="as" direction="in"/><arg type="a(ai)" direction="in"/><arg type="u" direction="in"/><arg type="a(ai)" direction="out"/></method>
 <method name="shortcutKeys"><arg type="as" direction="in"/><arg type="a(ai)" direction="out"/></method>
 <method name="defaultShortcutKeys"><arg type="as" direction="in"/><arg type="a(ai)" direction="out"/></method>
 <method name="setInactive"><arg type="as" direction="in"/></method>
 <method name="getComponent"><arg type="s" direction="in"/><arg type="o" direction="out"/></method>
 <signal name="yourShortcutsChanged"><arg type="as"/><arg type="a(ai)"/></signal>
</interface>
<interface name="org.kde.kglobalaccel.Component"><signal name="globalShortcutPressed"><arg type="s"/><arg type="s"/><arg type="x"/></signal></interface>
<interface name="test.Fake"><method name="Registered"><arg type="aas" direction="out"/></method><method name="Press"><arg type="s" direction="in"/><arg type="s" direction="in"/></method></interface>
</node>"""
node = Gio.DBusNodeInfo.new_for_xml(xml)
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
seen = []
def call(conn, sender, path, iface, method, params, inv):
    a = params.unpack()
    if method == "doRegister":
        seen.append(a[0]); inv.return_value(None)
    elif method in ("setShortcutKeys", "shortcutKeys", "defaultShortcutKeys"):
        inv.return_value(GLib.Variant("(a(ai))", ([],)))
    elif method == "getComponent":
        inv.return_value(GLib.Variant("(o)", ("/component/" + a[0],)))
    elif method == "Registered":
        inv.return_value(GLib.Variant("(aas)", (seen,)))
    elif method == "Press":
        conn.emit_signal(None, "/component/" + a[0], "org.kde.kglobalaccel.Component", "globalShortcutPressed", GLib.Variant("(ssx)", (a[0], a[1], 0)))
        inv.return_value(None)
    else:
        inv.return_value(None)
bus.register_object("/kglobalaccel", node.interfaces[0], call, None, None)
bus.register_object("/component/plasmashell", node.interfaces[1], call, None, None)
bus.register_object("/fake", node.interfaces[2], call, None, None)
Gio.bus_own_name_on_connection(bus, "org.kde.kglobalaccel", 0, None, None)
GLib.MainLoop().run()
