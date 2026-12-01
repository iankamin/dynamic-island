#!/usr/bin/env bash
# Builds and runs the tests of hosting notifications on a D-Bus session of its own, with its own home and no display, so
# nothing reaches the real desktop. The bus can only start the services listed here.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
build=$here/../../build/host-test
cmake -S "$here" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release > /dev/null && cmake --build "$build" > /dev/null
work=$(mktemp -d "${TMPDIR:-/tmp}/islandhost.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work"/{home,config,data/applications,cache,state,run,services,portals}
chmod 700 "$work/run"
# Like Plasma's: while nothing hosts notifications, wait for a host instead of failing.
cat > "$work/services/notifications.service" <<EOS
[D-BUS Service]
Name=org.freedesktop.Notifications
Exec=/usr/bin/plasma_waitforname org.freedesktop.Notifications
EOS
for id in direct portal quiet; do
    printf '[Desktop Entry]\nType=Application\nName=Example %s\nExec=true\nIcon=applications-other\n' "$id" > "$work/data/applications/org.example.$id.desktop"
done
mkdir -p "$work/data/knotifications6"
printf '[Global]\nName=Example service\n\n[Event/one]\nName=One\nAction=Popup\n' > "$work/data/knotifications6/exampleservice.notifyrc"
cp /usr/share/xdg-desktop-portal/portals/plasmanotify.portal "$work/portals/"
cat > "$work/bus.conf" <<EOS
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>session</type>
  <listen>unix:tmpdir=/tmp</listen>
  <servicedir>$work/services</servicedir>
  <policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy>
</busconfig>
EOS
env -i PATH=/usr/bin LANG=C.UTF-8 HOME="$work/home" XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" XDG_DATA_DIRS=/usr/share \
    XDG_CONFIG_DIRS=/etc/xdg XDG_CACHE_HOME="$work/cache" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/run" XDG_CURRENT_DESKTOP=KDE \
    QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen XDG_DESKTOP_PORTAL_DIR="$work/portals" HOSTTEST_WORK="$work" HOSTTEST_BINARY="$build/hosttest" HOSTTEST_APP="$here/../../build/dynamic-island" HOSTTEST_REAL_BUS="${DBUS_SESSION_BUS_ADDRESS:-}" \
    dbus-run-session --config-file="$work/bus.conf" -- python3 -I "$here/test.py" "$here" "$@"
