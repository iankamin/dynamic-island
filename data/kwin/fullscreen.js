// Loaded into KWin by the island (src/fullscreenwatcher.cpp). Reports the active window's
// screen and full-screen state, so the island knows when a game or film covers it, and keeps the
// island above Plasma's panels. It also turns the network widget's window into a popup, and opens
// Plasma's clipboard popup where the island's panel opens.
const SERVICE = "io.github.alnyz.DynamicIsland";
const PATH = "/FullScreen";
const IFACE = "io.github.alnyz.DynamicIsland.FullScreen";

let watched = null;

function outputOf(w) {
    return w && w.output ? w.output.name : "";
}

function reportFullScreen() {
    if (watched)
        callDBus(SERVICE, PATH, IFACE, "reportFullScreen", outputOf(watched), !!watched.fullScreen);
}

// A full-screen game that closes may leave no window active, so its closing clears the state.
function onClosed() {
    watched = null;
    callDBus(SERVICE, PATH, IFACE, "reportFullScreen", "", false);
}

// The network widget opened from the Wi-Fi button (src/networkpopup.cpp). Plasma runs it as a plain
// window, so here it's made to act like a tray popup: no frame, just under the island, and closed
// when another window is picked. The island is asked whether the window is its own first, so a
// widget the user runs the same way is left alone.
const POPUP_TOP = 44;
let popup = null;

function adoptPopup(w) {
    if (!w || !w.normalWindow || w.resourceClass !== "org.kde.plasmawindowed")
        return;
    callDBus(SERVICE, "/NetworkPopup", "io.github.alnyz.DynamicIsland.NetworkPopup", "owns", w.pid, function (own) {
        if (own !== true || w.deleted)
            return;
        w.noBorder = true;
        w.skipTaskbar = true;
        w.skipPager = true;
        w.skipSwitcher = true;
        w.keepAbove = true;
        const island = workspace.stackingOrder.find(o => o.dock && o.resourceClass === "dynamic-island");
        const area = island ? island.frameGeometry : workspace.clientArea(KWin.PlacementArea, w);
        const size = w.frameGeometry;
        w.frameGeometry = { x: Math.round(area.x + (area.width - size.width) / 2), y: area.y + POPUP_TOP, width: size.width, height: size.height };
        w.closed.connect(function () {
            if (popup === w)
                popup = null;
        });
        popup = w;
        workspace.activeWindow = w;
    });
}

function closePopupFor(w) {
    if (!popup || !w || w === popup || w.transientFor === popup)
        return;
    const old = popup;
    popup = null;
    old.closeWindow();
}

workspace.windowAdded.connect(adoptPopup);

// Plasma's clipboard popup (Meta+V, or Manage in Plasma in the island) opens at the pointer. Here it
// opens where the island's panel does, as wide but taller. Only its title tells it apart from
// Plasma's other popups, so this works with Plasma in English.
const PANEL_WIDTH = 860;
const PANEL_TOP = 6;
const CLIPBOARD_HEIGHT = 0.6;

function placeClipboard(w) {
    if (!w || !w.appletPopup || w.caption !== "Clipboard Popup" || !String(w.resourceClass).endsWith("plasmashell"))
        return;
    const island = workspace.stackingOrder.find(o => o.dock && o.resourceClass === "dynamic-island");
    if (!island || !island.output)
        return;
    const screen = island.output.geometry;
    const width = Math.min(PANEL_WIDTH, screen.width);
    w.frameGeometry = { x: Math.round(screen.x + (screen.width - width) / 2), y: screen.y + PANEL_TOP,
                        width: width, height: Math.round(screen.height * CLIPBOARD_HEIGHT) };
}

workspace.windowAdded.connect(placeClipboard);

function onActivated(w) {
    closePopupFor(w);
    if (watched) {
        watched.fullScreenChanged.disconnect(reportFullScreen);
        watched.outputChanged.disconnect(reportFullScreen);
        watched.closed.disconnect(onClosed);
    }
    watched = w;
    if (w) {
        w.fullScreenChanged.connect(reportFullScreen);
        w.outputChanged.connect(reportFullScreen);
        w.closed.connect(onClosed);
    }
    callDBus(SERVICE, PATH, IFACE, "reportActivated", outputOf(w), !!(w && w.fullScreen), w ? String(w.resourceClass) : "");
}

workspace.windowActivated.connect(onActivated);
onActivated(workspace.activeWindow);

// The island and Plasma's panels share KWin's dock layer, where the last one shown sits on top.
// Panels created or shown after the island (at login, after unlocking, when Plasma restarts or a
// panel add-on reloads) would cover it until it's activated. Whenever a panel or the island
// restacks, a panel above the island in the same layer puts the island back on top. Raising the
// island restacks it again, but then nothing is above it, so this settles at once.
function keepIslandOnTop() {
    const order = workspace.stackingOrder;
    let at = -1;
    for (let i = 0; i < order.length; ++i) {
        if (order[i].resourceClass === "dynamic-island")
            at = i;
    }
    if (at < 0)
        return;
    const island = order[at];
    for (let i = at + 1; i < order.length; ++i) {
        if (order[i].dock && order[i].resourceClass !== "dynamic-island" && order[i].layer === island.layer) {
            workspace.raiseWindow(island);
            return;
        }
    }
}

function watchStacking(w) {
    if (!w || !(w.dock || w.resourceClass === "dynamic-island"))
        return;
    w.stackingOrderChanged.connect(keepIslandOnTop);
    w.hiddenChanged.connect(keepIslandOnTop);
    keepIslandOnTop();
}

workspace.windowAdded.connect(watchStacking);
workspace.windowList().forEach(watchStacking);
