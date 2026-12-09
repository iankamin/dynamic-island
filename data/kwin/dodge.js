// Loaded into KWin by the island (src/dodgewatcher.cpp) while it's set to hide behind windows.
// Reports the windows near the top of the island's surface, where the pointer is along the screen
// edge there, and where it is just below the edge (for the small island shown while it hides). KWin sees the pointer wherever it is, so the island needs no strip of its own
// along the edge, which would swallow clicks meant for the window behind it.
//
// Positions are relative to the island's surface. The island works out what they mean for its pill.
const SERVICE = "io.github.alnyz.DynamicIsland";
const PATH = "/Dodge";
const IFACE = "io.github.alnyz.DynamicIsland.Dodge";
// Deep enough for any closed pill.
const BAND = 80;
// How close to the edge counts as at it.
const EDGE = 2;
// How far down the pointer is followed, for the small island shown while it hides: deep enough for
// it and the zone around it that keeps it away once pointed at (Island.qml, miniZoneMargin).
const POINTER_BAND = 160;

let island = null;
let windows = "[]";
let edge = -1;
let pointer = [-1, -1];
let tracking = false;

function isIsland(w) {
    return !!w && w.dock && w.resourceClass === "dynamic-island";
}

function onThisDesktop(w) {
    const here = typeof workspace.currentDesktopForScreen === "function" && island.output
        ? workspace.currentDesktopForScreen(island.output) : workspace.currentDesktop;
    // None listed means every one.
    return (w.desktops.length === 0 || w.desktops.some(d => d.id === here.id))
        && (w.activities.length === 0 || w.activities.indexOf(workspace.currentActivity) >= 0);
}

function counts(w) {
    return !w.deleted && !w.minimized && (w.normalWindow || w.dialog || w.utility)
        // The island's own network popup sits right under the pill.
        && !(w.resourceClass === "org.kde.plasmawindowed" && w.skipTaskbar)
        && onThisDesktop(w);
}

function windowsNow() {
    if (!island || workspace.showingDesktop)
        return "[]";
    const g = island.frameGeometry;
    const out = [];
    for (const w of workspace.windowList()) {
        if (!counts(w))
            continue;
        const f = w.frameGeometry;
        if (f.x < g.x + g.width && f.x + f.width > g.x && f.y < g.y + BAND && f.y + f.height > g.y)
            out.push([Math.round(f.x - g.x), Math.round(f.y - g.y), Math.round(f.width), Math.round(f.height)]);
    }
    return JSON.stringify(out);
}

function edgeNow() {
    if (!tracking || !island)
        return -1;
    const p = workspace.cursorPos;
    const g = island.frameGeometry;
    if (p.y >= g.y + EDGE || p.y < g.y || p.x < g.x || p.x >= g.x + g.width)
        return -1;
    // | 0 keeps it a whole number on D-Bus, not a double.
    return (p.x - g.x) | 0;
}

// Where the pointer is near the top of the island's surface, or [-1, -1].
function pointerNow() {
    if (!tracking || !island)
        return [-1, -1];
    const p = workspace.cursorPos;
    const g = island.frameGeometry;
    if (p.y < g.y || p.y >= g.y + POINTER_BAND || p.x < g.x || p.x >= g.x + g.width)
        return [-1, -1];
    return [(p.x - g.x) | 0, (p.y - g.y) | 0];
}

function samePoint(a, b) {
    return a[0] === b[0] && a[1] === b[1];
}

function sendPointer() {
    const now = pointerNow();
    if (samePoint(now, pointer))
        return;
    pointer = now;
    callDBus(SERVICE, PATH, IFACE, "reportPointer", pointer[0], pointer[1]);
}

function sendEdge() {
    const now = edgeNow();
    if (now === edge)
        return;
    edge = now;
    callDBus(SERVICE, PATH, IFACE, "reportEdge", edge);
}

// Reaching or leaving the edge is reported at once, moving along it a few times a second.
const edgeTimer = new QTimer();
edgeTimer.interval = 50;
edgeTimer.singleShot = true;
edgeTimer.timeout.connect(sendEdge);

const pointerTimer = new QTimer();
pointerTimer.interval = 50;
pointerTimer.singleShot = true;
pointerTimer.timeout.connect(sendPointer);

function onCursor() {
    const now = edgeNow();
    if (now !== edge) {
        if (now < 0 || edge < 0)
            sendEdge();
        else if (!edgeTimer.active)
            edgeTimer.start();
    }
    const at = pointerNow();
    if (!samePoint(at, pointer)) {
        if (at[0] < 0 || pointer[0] < 0)
            sendPointer();
        else if (!pointerTimer.active)
            pointerTimer.start();
    }
}

// The pointer only matters while something is behind the island.
function track(on) {
    if (on === tracking)
        return;
    tracking = on;
    if (on)
        workspace.cursorPosChanged.connect(onCursor);
    else
        workspace.cursorPosChanged.disconnect(onCursor);
    sendEdge();
    sendPointer();
}

function update() {
    const now = windowsNow();
    if (now !== windows) {
        windows = now;
        callDBus(SERVICE, PATH, IFACE, "reportWindows", windows);
    }
    track(windows !== "[]");
}

// Dragging a window changes its geometry on every frame; a few reports a second are plenty.
const updateTimer = new QTimer();
updateTimer.interval = 80;
updateTimer.singleShot = true;
updateTimer.timeout.connect(update);
function updateSoon() {
    if (!updateTimer.active)
        updateTimer.start();
}

function watch(w) {
    if (!w)
        return;
    if (isIsland(w)) {
        island = w;
        w.frameGeometryChanged.connect(updateSoon);
    } else if (w.normalWindow || w.dialog || w.utility) {
        w.frameGeometryChanged.connect(updateSoon);
        w.minimizedChanged.connect(updateSoon);
        w.desktopsChanged.connect(updateSoon);
        w.activitiesChanged.connect(updateSoon);
        w.skipTaskbarChanged.connect(updateSoon);
    } else {
        return;
    }
    updateSoon();
}

workspace.windowAdded.connect(watch);
workspace.windowRemoved.connect(function (w) {
    // Without the island (closed, or crashed) there's nobody to report to, so this goes quiet.
    if (w === island) {
        island = null;
        update();
    } else {
        updateSoon();
    }
});
// Sent ahead of the new windows, so the island knows they came with a switch.
function onSwitched() {
    if (island)
        callDBus(SERVICE, PATH, IFACE, "reportSwitch");
    updateSoon();
}

workspace.currentDesktopChanged.connect(onSwitched);
workspace.currentActivityChanged.connect(onSwitched);
workspace.screensChanged.connect(updateSoon);
if (workspace.showingDesktopChanged)
    workspace.showingDesktopChanged.connect(updateSoon);

workspace.windowList().forEach(watch);
update();
