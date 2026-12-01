#!/usr/bin/env bash
# Moves notifications between Plasma and the island, and keeps a record of every change it makes.
#   host-switch.sh enable BINARY [--yes]   the island hosts them
#   host-switch.sh disable BINARY [--yes]  Plasma hosts them again
#   host-switch.sh status                  who does now
# Each run has a folder of its own in ~/.local/share/dynamic-island/host-switch, with CHANGES.md
# (each step and how to undo it, written before it's done) and copies of the files from before.
# If a step of enable fails, the ones before it are undone.
set -uo pipefail

config=${XDG_CONFIG_HOME:-$HOME/.config}
data=${XDG_DATA_HOME:-$HOME/.local/share}
home=$data/dynamic-island/host-switch
tray=$config/plasma-org.kde.plasma.desktop-appletsrc
notify=$config/plasmanotifyrc
island=$config/dynamic-island.conf
login=$config/autostart/dynamic-island.desktop
helper=io.github.alnyz.dynamicisland.helper
widget=org.kde.plasma.notifications
direct=org.freedesktop.Notifications
portal=org.freedesktop.impl.portal.desktop.plasmanotify
start=$data/dbus-1/services/$portal.service
unit=dynamic-island.service
cgroup=${HOST_SWITCH_CGROUP:-/proc/self/cgroup}
# How long to wait for a service, in tenths of a second.
patience=${HOST_SWITCH_PATIENCE:-300}

say() { printf '%s\n' "$*"; }
fail() {
    printf '\nStopped: %s\n' "$*" >&2
    return 1
}

# ---- what's on the bus

# The process that has a name, or nothing.
owner() {
    local pid
    pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s "$1" 2>/dev/null) || return 0
    ps -o comm= -p "${pid##* }" 2>/dev/null || true
}
wait_for() { # NAME PROCESS ("" for nobody)
    local i
    for ((i = 0; i < patience; ++i)); do
        [[ $(owner "$1") == "$2" ]] && return 0
        sleep 0.1
    done
    return 1
}

# ---- editing the files, a line at a time

# The groups ([a][b]) of the lists of widgets that are on in a system tray.
trays() { awk '/^\[/ { group = $0 } /^extraItems=/ { print group }' "$tray"; }
in_list() { # GROUP KEY ITEM
    awk -v group="$1" -v key="$2" -v item="$3" '
        /^\[/ { here = $0 == group }
        here && index($0, key "=") == 1 { n = split(substr($0, length(key) + 2), all, ","); for (i = 1; i <= n; i++) if (all[i] == item) found = 1 }
        END { exit !found }' "$tray"
}
# Adds an item to a comma-separated setting, or takes it out; nothing else in the file changes.
edit_list() { # add|remove GROUP KEY ITEM
    WHAT=$1 GROUP=$2 KEY=$3 ITEM=$4 rewrite "$tray" '
        /^\[/ { here = $0 == ENVIRON["GROUP"] }
        here && index($0, ENVIRON["KEY"] "=") == 1 {
            n = split(substr($0, length(ENVIRON["KEY"]) + 2), all, ",")
            out = ""
            for (i = 1; i <= n; i++) if (all[i] != ENVIRON["ITEM"] && all[i] != "") out = out (out == "" ? "" : ",") all[i]
            if (ENVIRON["WHAT"] == "add") out = out (out == "" ? "" : ",") ENVIRON["ITEM"]
            print ENVIRON["KEY"] "=" out
            next
        }
        { print }'
}
list_value() { # GROUP KEY
    GROUP=$1 KEY=$2 awk '/^\[/ { here = $0 == ENVIRON["GROUP"] } here && index($0, ENVIRON["KEY"] "=") == 1 { print substr($0, length(ENVIRON["KEY"]) + 2); exit }' "$tray"
}
# The apps whose popups are off.
quiet_apps() {
    [[ -f $notify ]] || return 0
    awk '/^\[/ { group = $0 } group ~ /^\[Applications\]\[/ && /^ShowPopups=false$/ { app = group; sub(/^\[Applications\]\[/, "", app); sub(/\]$/, "", app); print app }' "$notify"
}
show_popups() {
    [[ -f $notify ]] || return 0
    rewrite "$notify" '/^\[/ { apps = /^\[Applications\]\[/ } apps && /^ShowPopups=false$/ { next } { print }'
}
hide_popups() { # APP... (only where nothing has been set since)
    local app
    [[ -f $notify ]] || : > "$notify" || return 1
    for app in "$@"; do
        GROUP="[Applications][$app]" rewrite "$notify" '
            function finish() { if (here && !set) { print "ShowPopups=false"; set = 1 } }
            /^\[/ { finish(); here = $0 == ENVIRON["GROUP"]; if (here) { seen = 1; set = 0 } }
            here && /^ShowPopups=/ { set = 1 }
            here && /^$/ { finish() }
            { print }
            END { finish(); if (!seen) printf "\n%s\nShowPopups=false\n", ENVIRON["GROUP"] }' || return 1
    done
}
host_value() {
    [[ -f $island ]] || return 0
    awk '/^\[/ { here = $0 == "[host]" } here && /^enabled=/ { print substr($0, 9); exit }' "$island"
}
set_host() { # true|false
    [[ -f $island ]] || (umask 077 && : > "$island") || return 1
    VALUE=$1 rewrite "$island" '
        function finish() { if (here && !set) { print "enabled=" ENVIRON["VALUE"]; set = 1 } }
        /^\[/ { finish(); here = $0 == "[host]"; if (here) { seen = 1; set = 0 } }
        here && /^enabled=/ { if (!set) print "enabled=" ENVIRON["VALUE"]; set = 1; next }
        here && /^$/ { finish() }
        { print }
        END { finish(); if (!seen) printf "\n[host]\nenabled=%s\n", ENVIRON["VALUE"] }' && [[ $(host_value) == "$1" ]]
}
# Puts what awk makes of a file in its place, with the same permissions. If anything goes wrong,
# awk included, the file stays as it was.
rewrite() { # FILE PROGRAM
    local file new
    # The file itself, if this is a link to it.
    file=$(readlink -f "$1") || return 1
    new=$(mktemp "$file.XXXXXX") || return 1
    if awk "$2" "$file" > "$new" && { [[ -s $new ]] || [[ ! -s $file ]]; } && chmod --reference="$file" "$new" && mv "$new" "$file"; then
        return 0
    fi
    rm -f "$new"
    return 1
}

# ---- the record

begin() { # enable|disable
    record=$home/$(date +%Y%m%d-%H%M%S)-$1
    (umask 077 && mkdir -p "$record/before") || return 1
    log=$record/CHANGES.md
    local file
    for file in "$tray" "$notify" "$island" "$login" "$start"; do
        [[ ! -f $file ]] || cp -p "$file" "$record/before/" || return 1
    done
    # So that undoing it doesn't need the source folder.
    cp "$script" "$record/host-switch.sh" || return 1
    local pid running="not running"
    pid=$(pgrep -x -u "$(id -u)" dynamic-island | head -n 1)
    [[ -n $pid ]] && running="running in \`$(sed 's|.*/||' "/proc/$pid/cgroup" 2>/dev/null)\`"
    {
        say "# Notifications: $1, $(date '+%Y-%m-%d %H:%M:%S')"
        say
        say "Every change made to this computer's settings, in order. Each step was written here before it was"
        say "done, and its result afterwards: one without a result may not have been finished."
        say
        say "- The files as they were before: \`$record/before/\`. They're to look things up in. Copying a whole"
        say "  one back would also undo anything else that has changed in it since."
        say "- To undo all of it: \`bash $(printf '%q' "$record/host-switch.sh") $([[ $1 == enable ]] && say disable || say enable) $(printf '%q' "$binary")\`"
        say "- To undo it by hand, follow each step's **Undo**, from the last to the first."
        say
        say "## Before"
        say
        say "- Direct notifications were handled by **$(owner $direct)**, and the desktop portal's by **$(owner $portal)**."
        say "- The island was $running."
        say "- \`$unit\` was: $(systemctl --user is-enabled "$unit" 2>/dev/null || true)"
        say "- The island's start-at-login entry (\`$login\`): $([[ -f $login ]] && say there || say none)"
        say "- \`enabled\` under \`[host]\` in \`$island\`: $(host_value | grep . || say "not set")"
        say "- \`$start\`: $([[ -f $start ]] && say there || say none)"
    } > "$log"
    step_number=0
}
# Says what's about to be done and how to undo it.
step() { # TITLE CHANGE UNDO
    ((++step_number))
    printf '\n## %s. %s\n\n**Change:** %s\n\n**Undo:** %s\n' "$step_number" "$1" "$2" "$3" >> "$log"
    say "$step_number. $1"
}
# Commands that undo the step by hand, from standard input.
by_hand() { printf '\n```sh\n%s\n```\n' "$(cat)" >> "$log"; }
# The command that sets a value in one of KDE's files. [a][b] becomes --group a --group b.
kwrite() { # FILE GROUP KEY VALUE
    local groups=${2#[} part line
    groups=${groups%]}
    line="kwriteconfig6 --file $(printf '%q' "$1")"
    while IFS= read -r part; do line+=" --group $(printf '%q' "$part")"; done < <(printf '%s\n' "${groups//][/$'\n'}")
    say "$line --key $3 $(printf '%q' "$4")"
}
result() { printf '\n**Result:** %s\n' "$*" >> "$log"; }
# The lines that differ from the copy made before, for the record.
difference() { # FILE
    local before=$record/before/${1##*/}
    printf '\n```diff\n%s\n```\n' "$(diff -U0 "$([[ -f $before ]] && say "$before" || say /dev/null)" "$1" | tail -n +3)" >> "$log"
}
remember() { printf '%s\n' "$1" >> "$home/$2"; }

# ---- the steps

stop_both() {
    step "Stop the island and Plasma's panels" \
        "\`systemctl --user stop $unit app-dynamic-island.service\`, \`pkill -x dynamic-island\`, and \`systemctl --user stop plasma-plasmashell.service\`. Both write their settings when they close, which would undo changes made while they run. Windows and programs aren't affected." \
        "\`systemctl --user start plasma-plasmashell.service\`, then start the island (the last step)."
    systemctl --user stop "$unit" app-dynamic-island.service 2>/dev/null
    pkill -x -u "$(id -u)" dynamic-island
    local i
    for ((i = 0; i < patience; ++i)); do
        pgrep -x -u "$(id -u)" dynamic-island > /dev/null || break
        sleep 0.1
    done
    pgrep -x -u "$(id -u)" dynamic-island > /dev/null && { fail "the island didn't close."; return 1; }
    systemctl --user stop plasma-plasmashell.service || return 1
    wait_for "$direct" "" && wait_for "$portal" "" || { fail "something else still has notifications: $(owner $direct) $(owner $portal)"; return 1; }
    result "Both stopped, and nothing has notifications."
}
start_plasma() {
    step "Start Plasma's panels" "\`systemctl --user start plasma-plasmashell.service\`" "Nothing to undo."
    # It only allows a few starts a minute, which undoing this could use up.
    systemctl --user reset-failed plasma-plasmashell.service 2>/dev/null
    systemctl --user start plasma-plasmashell.service || return 1
    wait_for org.kde.plasmashell plasmashell || { fail "Plasma's panels didn't start."; return 1; }
    result "Started."
}

enable() {
    local groups group ready
    if [[ -s $home/state || -s $home/trays || -s $home/apps ]]; then
        fail "this is already done, or undoing it didn't finish. Run it with disable first: what's needed to undo it would be lost."
        return 1
    fi
    [[ -d /usr/lib/qt6/qml/org/kde/notificationmanager ]] || { fail "KDE's notification library isn't installed (plasma-workspace)."; return 1; }
    systemctl --user is-active --quiet plasma-plasmashell.service || { fail "Plasma's panels aren't running as plasma-plasmashell.service, so they can't be restarted safely."; return 1; }
    if grep -qE 'plasma-plasmashell\.service|dynamic-island\.service' "$cgroup"; then
        fail "this terminal would be closed along with Plasma's panels or the island. Use another."
        return 1
    fi
    [[ -x $binary ]] || { fail "$binary isn't there. Install the island first."; return 1; }
    [[ -f $data/plasma/plasmoids/$helper/metadata.json ]] || { fail "the helper widget isn't installed. Install the island first."; return 1; }
    [[ -f $tray ]] || { fail "$tray isn't there."; return 1; }
    groups=$(trays | while read -r group; do in_list "$group" extraItems "$widget" && say "$group"; done)
    # One on a panel or the desktop would take notifications back whatever the tray says.
    ready=$(awk '/^\[/ { group = $0 } $0 == "plugin='"$widget"'" { print group }' "$tray")
    while read -r group; do
        [[ -z $group ]] && continue
        trays | sed 's/\[General\]$//' | grep -qxF "${group%\[Applets\]\[*}" || { fail "there's also a Notifications widget outside the system tray ($group). Remove it from its panel or the desktop, then try again."; return 1; }
    done <<< "$ready"
    [[ -n $groups ]] || [[ -z $(owner $direct) || $(owner $direct) == dynamic-island ]] || { fail "$(owner $direct) has notifications, but no system tray has the Notifications widget on."; return 1; }

    say "This moves notifications from Plasma to the island:"
    say "  - Plasma's panels restart, so they're gone for a few seconds. Your windows stay as they are."
    say "  - The Notifications widget is turned off in the system tray, and the island's helper widget on."
    say "  - Popups are turned back on for every app the island had turned them off for. If you had turned any"
    say "    off yourself, do it again in System Settings > Notifications; they're listed in the record."
    say "  - The island becomes a service that starts at login and whenever it stops."
    say "Every change is recorded in $home, with how to undo it."
    confirm || return 2

    begin enable || { fail "Couldn't write to $home."; return 1; }
    : > "$home/trays"; : > "$home/apps"; : > "$home/state"
    # Closing the window or Ctrl+C would leave it half done. Every wait has an end, and it undoes itself if a step fails.
    trap '' INT TERM HUP
    steps_enable || { undo; return 1; }
}
steps_enable() {
    local group app count
    stop_both || return 1

    while read -r group; do
        [[ -z $group ]] && continue
        step "Turn off Plasma's Notifications widget in the system tray" \
            "in \`$tray\`, under \`$group\`, take \`$widget\` out of \`extraItems\`. This is what choosing *Disabled* for it in the tray's settings does. Its own settings are kept." \
            "with Plasma's panels stopped, add \`$widget\` back to that line. Or, at any time: right-click the system tray's arrow > Configure System Tray > Entries > Notifications > *Shown when relevant*, then restart Plasma's panels."
        { say "systemctl --user stop plasma-plasmashell.service"; kwrite "$tray" "$group" extraItems "$(list_value "$group" extraItems)"; kwrite "$tray" "$group" knownItems "$(list_value "$group" knownItems)"; say "systemctl --user start plasma-plasmashell.service"; } | by_hand
        remember "$group" trays
        edit_list remove "$group" extraItems "$widget" || return 1
        in_list "$group" extraItems "$widget" && { fail "the widget is still on."; return 1; }
        result "Taken out."

        step "Turn on the island's helper widget in the same tray" \
            "under the same \`$group\`, add \`$helper\` to \`extraItems\` (it's on) and \`knownItems\` (so Plasma doesn't take it for a new one). The widget itself is in \`$data/plasma/plasmoids/$helper\`." \
            "the commands in the step before put both lines back as they were."
        edit_list add "$group" extraItems "$helper" && edit_list add "$group" knownItems "$helper" || return 1
        result "Added. All that changed in the file:"
        difference "$tray"
    done <<< "$groups"

    count=$(quiet_apps | wc -l)
    quiet_apps > "$home/apps"
    step "Turn popups back on for $count apps" \
        "in \`$notify\`, remove \`ShowPopups=false\` for: $(quiet_apps | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g'). The island had turned these off to show them itself; as the host it would follow that and show nothing." \
        "add \`ShowPopups=false\` back under \`[Applications][APP]\` for each. Without hosting them, the island does that itself when it starts."
    if ((count > 0)); then
        quiet_apps | while IFS= read -r app; do kwrite "$notify" "[Applications][$app]" ShowPopups false; done | by_hand
        remember popups state
        show_popups || return 1
        result "Removed. All that changed in the file:"
        difference "$notify"
    else
        result "There were none."
    fi

    step "Tell the island to host notifications" "in \`$island\`, set \`enabled=true\` under \`[host]\`. Before: $(host_value | grep . || say "not set")." \
        "with the island stopped, set it to \`false\`, which is also what it means when it isn't set:"
    say "sed -i '/^\[host\]/,/^\[/s/^enabled=.*/enabled=false/' $(printf '%q' "$island")" | by_hand
    remember host state
    set_host true || return 1
    result "Set."

    step "Let notifications from the desktop portal wait while the island restarts" \
        "add \`$start\`, which starts Plasma's own \`plasma_waitforname\` to wait for a host, and have D-Bus look for new files (\`ReloadConfig\`). Plasma already does this for direct ones." \
        "delete that file, then: \`busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig\`"
    if [[ -e $start ]]; then
        result "It was already there, so it's left as it is."
    else
        remember start state
        mkdir -p "${start%/*}" && printf '[D-BUS Service]\nName=%s\nExec=/usr/bin/plasma_waitforname %s\n' "$portal" "$portal" > "$start" || return 1
        reload_bus
        result "Added."
    fi

    step "Run the island as a service" \
        "\`systemctl --user daemon-reload\` and \`systemctl --user enable $unit\`, which adds a link in \`$config/systemd/user/graphical-session.target.wants/\`. The service is \`$data/systemd/user/$unit\`.$([[ -f $login ]] && say " \`$login\` is moved to \`$record/before/\`, or it would start a second island at login.")" \
        "\`systemctl --user disable $unit\`$([[ -f $login ]] && say ", then copy \`$record/before/${login##*/}\` back to \`$login\`")"
    remember service state
    systemctl --user daemon-reload && systemctl --user enable "$unit" 2>/dev/null || { fail "couldn't turn the service on."; return 1; }
    if [[ -f $login ]]; then
        cp -p "$login" "$home/login.desktop" && remember login state && rm "$login" || return 1
    fi
    result "Turned on."

    start_plasma || return 1
    # Time for its widgets to load: one of them might still claim notifications.
    sleep "${HOST_SWITCH_SETTLE:-5}"
    if [[ $(owner $direct) == plasmashell || $(owner $portal) == plasmashell ]]; then
        fail "Plasma still has notifications."
        return 1
    fi

    step "Start the island" "\`systemctl --user start $unit\`" \
        "\`systemctl --user stop $unit\`. To run it as before: \`systemd-run --user --collect --unit=app-dynamic-island --slice=app.slice $binary\`"
    systemctl --user start "$unit" || { fail "the service didn't start."; return 1; }
    wait_for "$direct" dynamic-island && wait_for "$portal" dynamic-island \
        || { fail "the island didn't get notifications (direct: $(owner $direct), portal: $(owner $portal))."; return 1; }
    result "The island has both direct notifications and the desktop portal's."
    printf '\nAll steps finished %s.\n' "$(date '+%Y-%m-%d %H:%M:%S')" >> "$log"
    remember done state
    say
    say "Done: the island hosts notifications now."
    say "The record: $log"
}

undo() {
    say
    say "Undoing what was done..."
    printf '\n# Undone automatically\n\nA step above failed, so the ones before it are undone below.\n' >> "$log"
    steps_disable && say "Everything is as it was. The record: $log" || say "Some of it couldn't be undone. The record says how, step by step: $log"
}

disable() {
    [[ -f $home/state ]] || { fail "there's no record of a switch to undo in $home."; return 1; }
    say "This moves notifications back to Plasma, and undoes everything the switch changed."
    say "Plasma's panels restart, so they're gone for a few seconds. Your windows stay as they are."
    confirm || return 2
    begin disable || { fail "Couldn't write to $home."; return 1; }
    trap '' INT TERM HUP
    steps_disable || return 1
    printf '\nAll steps finished %s.\n' "$(date '+%Y-%m-%d %H:%M:%S')" >> "$log"
    say
    say "Done: Plasma hosts notifications again."
    say "The record: $log"
}
# Undoes the steps that were done, each as far as it can even if another fails. Run again, it's harmless.
steps_disable() {
    local group failed=0 apps=()
    did() { grep -qx "$1" "$home/state" 2>/dev/null; }
    stop_both || failed=1

    while read -r group; do
        [[ -z $group ]] && continue
        step "Put the system tray's widgets back" "in \`$tray\`, under \`$group\`, add \`$widget\` to \`extraItems\`, and take \`$helper\` out of \`extraItems\` and \`knownItems\`." \
            "the other way round."
        in_list "$group" extraItems "$widget" || edit_list add "$group" extraItems "$widget" || failed=1
        edit_list remove "$group" extraItems "$helper" && edit_list remove "$group" knownItems "$helper" || failed=1
        in_list "$group" extraItems "$widget" && result "Put back. All that changed in the file:" || { result "**Failed.**"; failed=1; }
        difference "$tray"
    done < <(sort -u "$home/trays" 2>/dev/null)

    if did popups; then
        mapfile -t apps < "$home/apps"
        step "Turn off Plasma's popups again for ${#apps[@]} apps" "in \`$notify\`, set \`ShowPopups=false\` for the apps it was removed for, where nothing else has been chosen since." \
            "remove it for each."
        hide_popups "${apps[@]}" && result "Set. All that changed in the file:" || { result "**Failed.**"; failed=1; }
        difference "$notify"
    fi
    if did host; then
        step "Tell the island not to host notifications" "in \`$island\`, set \`enabled=false\` under \`[host]\`." "set it to \`true\`."
        set_host false && result "Set." || { result "**Failed.**"; failed=1; }
    fi
    if did start; then
        step "Remove the desktop portal's start file" "delete \`$start\`, and have D-Bus look again." "see the enable record."
        rm -f "$start" && reload_bus && result "Deleted." || { result "**Failed.**"; failed=1; }
    fi
    if did service; then
        step "Stop running the island as a service" "\`systemctl --user disable $unit\`$(did login && say ", and put \`$login\` back")" "\`systemctl --user enable $unit\`"
        systemctl --user disable "$unit" 2>/dev/null || failed=1
        if did login; then
            mkdir -p "${login%/*}" && cp -p "$home/login.desktop" "$login" || failed=1
        fi
        result "Turned off."
    fi

    start_plasma || failed=1
    if wait_for "$direct" plasmashell && wait_for "$portal" plasmashell; then
        result "Plasma has both direct notifications and the desktop portal's."
    else
        result "**Plasma doesn't have both** (direct: $(owner $direct), portal: $(owner $portal)). Logging out and back in may help."
        failed=1
    fi
    step "Start the island" "\`systemd-run --user --collect --unit=app-dynamic-island --slice=app.slice $binary\`" "\`systemctl --user stop app-dynamic-island\`"
    systemd-run --user --collect --quiet --unit=app-dynamic-island --slice=app.slice "$binary" && result "Started." || { result "**Failed.**"; failed=1; }
    # What's left to undo is kept if any of it failed.
    ((failed)) || rm -f "$home/state" "$home/trays" "$home/apps" "$home/login.desktop"
    return "$failed"
}

reload_bus() { busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig > /dev/null; }
confirm() {
    local answer
    [[ $yes == --yes ]] && return 0
    read -rp "Continue? [y/N] " answer
    [[ $answer == [yY]* ]] || { say "Nothing was changed."; return 1; }
}
status() {
    say "Direct notifications: $(owner $direct)"
    say "Desktop portal:       $(owner $portal)"
    [[ -d $home ]] && say "Records:              $home" || true
}

main() {
    script=$(readlink -f "$0")
    binary=${2:-$HOME/.local/bin/dynamic-island}
    yes=${3:-}
    case ${1:-} in
        enable | disable)
            mkdir -p "$home" && chmod 700 "$home" && exec 9> "$home/lock" && flock -n 9 || { fail "another switch is running."; exit 1; }
            "$1"
            ;;
        status) status ;;
        *) sed -n '2,8s/^# \{0,1\}//p' "$0"; exit 2 ;;
    esac
}

main "$@"
exit
