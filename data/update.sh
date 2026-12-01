#!/usr/bin/env bash
# Checks for and installs updates to the island itself (src/islandupdater.cpp).
#   update.sh check SOURCE COMMIT        prints "ok" or what stops an update, then each new commit's subject
#   update.sh apply SOURCE BUILD BINARY  updates SOURCE, builds, installs and restarts the island
# Everything is in functions, so bash has read it all before an update replaces this file.

die() {
    printf '\n%s\n' "$1" >&2
    exit 1
}

fetch() {
    # Never ask for a password: the check runs without a terminal.
    GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=true timeout 60 git fetch --quiet origin +refs/heads/main:refs/remotes/origin/main
}

# Only a clean main that can move straight to the new version is updated, so no work is lost.
blocked() {
    if [[ $(git symbolic-ref --short -q HEAD) != main ]]; then
        echo branch
    elif [[ -n $(git status --porcelain --untracked-files=no) ]]; then
        echo changes
    elif ! git merge-base --is-ancestor HEAD origin/main && ! git merge-base --is-ancestor origin/main HEAD; then
        echo diverged
    else
        echo ok
    fi
}

check() {
    local built=$1
    fetch || exit 1
    git cat-file -e "$built^{commit}" 2>/dev/null || built=HEAD
    blocked
    git log --format=%s "$built..origin/main" --
}

restart() {
    local binary=$1 uid
    # While it hosts notifications it runs as a service; a second one couldn't have them.
    if systemctl --user is-enabled --quiet dynamic-island.service 2>/dev/null; then
        systemctl --user daemon-reload
        systemctl --user restart dynamic-island.service
        return
    fi
    uid=$(id -u)
    pkill -x -u "$uid" dynamic-island
    for _ in {1..50}; do
        pgrep -x -u "$uid" dynamic-island >/dev/null || break
        sleep 0.1
    done
    # The old unit can take a moment to go away after its process does.
    for _ in {1..5}; do
        systemd-run --user --collect --quiet --unit=app-dynamic-island --slice=app.slice "$binary" && return 0
        sleep 1
    done
    return 1
}

apply() {
    local build=$1 binary=$2 kept="The version you had is still installed."
    exec 9>"$build/update.lock" || die "Couldn't write to $build. $kept"
    flock -n 9 || die "Another update is already running."

    echo "Downloading..."
    fetch || die "Couldn't download the update. $kept"
    case $(blocked) in
        ok) ;;
        branch) die "$PWD isn't on the main branch. Switch to it and try again. $kept" ;;
        changes) die "$PWD has uncommitted changes. Commit or stash them and try again. $kept" ;;
        *) die "main in $PWD has commits that GitHub doesn't, and the other way round. Merge or rebase it and try again. $kept" ;;
    esac
    git merge --ff-only origin/main || die "Couldn't update the source. $kept"

    echo "Building..."
    cmake -S . -B "$build" || die "Couldn't set up the build; a new dependency may be missing (see README.md). $kept"
    cmake --build "$build" || die "The build failed. $kept"
    echo "Installing..."
    cmake --install "$build" || die "Couldn't install the update."
    restart "$binary" || die "The update is installed, but the island couldn't be started. Open it from the app menu."
    printf '\nDynamic Island is up to date and has restarted. You can close this window.\n'
}

main() {
    local mode=$1
    cd "$2" || exit 1
    shift 2
    case $mode in
        check | apply) "$mode" "$@" ;;
        *) exit 2 ;;
    esac
}

main "$@"
exit
