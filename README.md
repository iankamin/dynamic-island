# Dynamic Island for KDE Plasma

A notch at the top of the screen for KDE Plasma 6 on Wayland. It shows what's playing, takes over volume and notification popups, and opens into a small panel with a calendar, weather, a timer and a few tools.

I wanted something like the Dynamic Island on macOS for my Arch setup, inspired by Notchy. I built it with Claude as a coding assistant: Claude wrote most of the code, and I decided what it should do and tried it out on my laptop as it grew.

It runs on my machine (CachyOS, Plasma 6, Wayland). It hasn't been tested anywhere else yet.

Here's a 16-second demo, recorded on my laptop with demo data:


https://github.com/user-attachments/assets/41d47ead-64d6-4dfa-99cd-7c2cd56dae01



## What it does

### Closed pill

- Downloads, copies, extractions and documents being printed are an override by default (Settings → Idle island → Glance Override Displays): the one going on, or how many, with its progress and a line along the bottom when there's a percentage; scroll down on it for their list, with pause, resume and cancel. Off, they're a pill like music and the timer.
- Music, the timer and running downloads, copies, extractions or documents being printed are small pills, by default at its right end, beside the battery: a level meter that moves with the sound, a stopwatch with the time left, and the combined percent. Point at the pill itself for a moment (0.4 seconds) to see more; the island above or below it doesn't count. Paused music keeps its pill, with the meter still, for as long as Settings → Music → Paused music says. Settings → Idle island → Glances chooses which of the three have a pill, and where.
- Or let them take the idle island's place, in turn (Settings → Idle island → Music, timer and jobs): cover art and a small level meter that follows the sound while music plays, or the countdown while a timer runs. With both, it switches between them, and a touchpad swipe switches by hand. The song title in the middle gives way to the line being sung when LRCLIB has timed lyrics for it: the words sit centred and the notch grows to fit the line, scrolling only when it would outgrow the screen (Settings → Music → Lyrics).
- Point at the battery ring for the charge, whether it's charging, and the time until full or empty. At 15% or less, on battery, it has a red ! in it. On a laptop with more than one battery, the ring shows the charge of all of them together, and pointing at it lists the total and each battery.
- When nothing is going on, it shows glances or an animation: aurora, wave, fireflies, a pixel cat, or your own GIF or WebP. The glances are your current Activity (click it for KDE's Activity switcher), a pager (a grey pill per virtual desktop, the current one in the accent colour; click one to switch to it), the time, the weather, how many system updates are waiting (off by default; click the count to see the packages and update them in a terminal), the music, timer and jobs pills, the count of new notifications (click it for the Notifications tab), and the battery ring. Settings → Idle island → Glances has them in three sections, Left Glance, Center Glance and Right Glance: drag one by its handle to move it within its section or to another one, and tick or clear it to turn it on or off. Tick "Preview on the island" to see every glance that's on, as if each had something to show, while Settings is open. By default the Activity and the pager are on the left, the time, weather and updates in the center, and the pills, new notifications and the battery on the right. The mic, camera and shelf dots stay at the very right end. When an override glance takes the place of the others, the pills give way too; new notifications stay put. Beside an animation, or on an empty island, only the music, timer and jobs pills show, and those in the center go to the right end.
- Glance Override Displays take the place of the glances while they apply, the first one in Settings' list winning: for a second after you switch Activity, the desktops on the left and the new Activity on the right, the island as wide for every Activity as the longest name needs; for a second after you switch virtual desktop (off by default), just the desktops, in the middle, or, when the pager is one of your glances, the idle island itself, which comes out from behind a window for it and wins over the other overrides; an event starting soon; the laptop's battery at 15% or less, on battery (off by default); a Bluetooth device's battery at 15% or less; each output's volume, while more than one is playing; the battery charging, with the time until full (off by default); the battery plugged in (off by default); your next To-Do task with a circle to tick it off.
- With paru or yay, AUR updates have their own count, after a ! in a circle. The list shows official updates and Flatpaks on the left and AUR ones on the right, each with its own button. Both only ask for your password: every other question gets its default answer, so they stop at a conflict instead of removing anything, and can then be run again with the questions. Update now still makes the replacements Arch asks for. AUR Update doesn't show what changed, so check that first. Both updates clear any earlier sudo permission and ask for your password at the very start (`sudo -k`, then `sudo -v`). AUR build scripts can then use sudo without asking until it times out, and a longer build asks again to install. Diff opens what changed since the version you have: on Arch's GitLab for official packages, and on the AUR website for AUR ones. If that version can't be found there, it's since your last review in paru or yay, or History when there's nothing to compare with. A red SKIPS CHECKSUM marks packages whose build file skips a download's checksum, apart from signature files in official ones, and CHECKSUM UNKNOWN means it couldn't be read. To find out, the open list fetches those files from Arch's GitLab and the AUR as their rows are shown. Checking for AUR updates sends the AUR the names of the packages that aren't from your pacman repos.
- Flatpak updates, including Discover's, count as official ones. They're marked Flatpak, and show commits when the version is missing or hasn't changed. Runtimes, translations and debug files are included, as they're updated too. Update now updates Flatpaks after the packages, only if that worked, and gives them any new permissions they need without asking (`flatpak update -y`). When only Flatpaks are waiting, it leaves the packages alone and doesn't use sudo. Checking uses `flatpak remote-ls`, which gets the list of what's available from your Flatpak remotes, such as Flathub, every 30 minutes and after Flatpak changes something. Turning off Pending system updates in Settings → Idle island → Glances stops it.
- That way, while a download, copy or extraction runs, it takes a turn too: the file name or "3 jobs", the combined percent and a thin line filling along the bottom. Point at it to see each job and its time left. A document being printed shows its printer, the page it's on, and whether it's waiting or paused; as most printers don't say how many pages there are, it shows the page instead of a percentage, and is left out of the jobs' percentage; its buttons pause, resume and cancel it, and "Printed" or "Print failed" shows when it's done (not when you cancelled it). On the music and timer turns, a small blue chip shows jobs are running.
- Scroll up or down on it to change the volume (Settings → Idle island → Scrolling can turn that off while it's idle), or the minutes left while more of the timer is showing. Middle-click plays or pauses. With Hide override on (same place), scrolling or swiping up on an override puts it away: it goes up out of view and the glances come down in its place. Scrolling down brings it back once the glances have gone up. It's only put away while the island shows: once it hides (the micro island, folded away, or gone up for notifications), it's back to whichever override applies. A different override shows as usual.
- Point at the music to see the song title and, along the top edge, a seek bar you can drag. Click it, or press Meta+N from anywhere, to open the panel. Meta+N again or Esc closes it. With the panel open from the keyboard, 1–9 or Tab switch tabs, Space plays or pauses and ←/→ seek 5 seconds. Meta+Shift+V opens clipboard history with the search box ready. Both keys can be changed in System Settings → Shortcuts → Dynamic Island; to use Meta+V for clipboard history, first take it off Plasma's own clipboard popup there.
- Right-click it for a quick menu: pause notifications for an hour, start a 5, 10 or 25 minute timer, or open Settings. The glances go down with the island's bottom edge as they fade, and the options fade in from the top.
- Every override comes and goes the same way, from or to the glances, the micro island or another override: what's there goes up out of view while the island changes straight to its new size, and once it has gone and the island is 80% of the way there, the new content comes down from the top. Nothing on the island shows itself moving up. The glances to the micro island and back move the time instead, as does a desktop switch with the pager among the glances. An override keeps the idle island's centre. The next task takes the idle island's own size, its check mark at the left end, a long task cut short before the right end. Nothing on the island, the time included, ever shows past its edges.
- It can hide while a window is behind it (Settings → General → Hiding, off by default). Hold the pointer at the screen edge where it was: the edge glows in the accent colour, and after a wait you choose (0 to 3 seconds) the island comes out. The edge stays clickable for the window there. When you switch to a desktop or Activity with a window there, the island stays a moment longer before it hides.
- While it hides, it can shrink to the ultra-compact layout instead (off by default): just the time, and the mic and camera dots while they're in use, in the island's own text size and as small as that allows. In place of the time it can show an animation: aurora, wave, fireflies, the cat, or your own GIF or WebP, which plays whenever it shows. It keeps the island's look: notch or pill, corners, colour, opacity and blur. It takes no clicks, and when the pointer comes within 20 px of it (Approach proximity) it goes up off the screen, so you can click what's behind it. It stays away while the pointer is within 60 px of it in any direction (Return Proximity, never less than Approach Proximity; the link button beside it keeps the two the same), and comes back once the pointer has left that zone or touched the top edge of the screen. Waiting at the edge above it doesn't send it away: it grows back into the island, and its time moves to its place there while the sides slide out from behind it, fading into it the nearer they are. Shrinking, they go back behind the time as it moves into place. It never shows over full-screen apps.
- When notifications' popups come, the closed island, micro or idle, goes up off the screen and comes back down when they've gone. Waiting at the top edge meanwhile brings it back down over them, until the pointer leaves it. They come over the open panel too, solid there so it doesn't show through, while an alert or the right-click menu goes below them.
- Over a full-screen app the island folds away. With Settings → General → Hiding → "Over full-screen apps, bring the island out from the edge too" on, the island is always in front of every window, those kept above others included. With "Over full-screen apps, bring the island out from the edge too" (Settings → General → Hiding, off by default), the edge brings it out there as well, after the same wait, and it folds away again once the pointer has left it.
- While it's idle, choose what stays in the middle of the screen (Settings → Idle island → Keep centred): the island, with the time moving over when one side needs the room; the time, with each side of the island only as wide as it needs to be; or both, with both sides as wide as the wider one. Without the room on the screen, it's the island.
- Its text, icons, buttons and battery ring share one line height: your system font's, or one you choose in Settings → Appearance → Line height. They stay centred, so icons and buttons can be 1 px higher than the text's line.
- Choose between a notch joined to the top edge or a floating pill. Switching animates.
- Dark or light colours (or follow Plasma's colour scheme), or any colour of your own; text turns dark or light to stay readable. An opacity slider makes it see-through, with KWin's blur behind it if you like. The blur strength slider changes KWin's own setting, so it applies to every blurred window.

### Short alerts in the pill

- Volume and brightness levels, and Caps Lock or Num Lock turning on or off, replacing Plasma's on-screen box. While apps use more than one output, changing any of their volumes shows a level for each, with the one that changed in the accent colour.
- Notifications, replacing Plasma's popups. Click one to open it in its app, and use the app's own buttons (Mark as read, Accept, ...) right on the alert. A line along the top edge shrinks until it disappears, and waits while you point at it. Typed replies stay in Plasma's own popup: only Plasma can deliver them to the app. Notifications sent through the desktop portal, as Flatpak apps do, show without their buttons, and clicking one opens the app: Plasma doesn't share what's needed to run their actions.
- Every notification is also saved, even ones that never popped up (do not disturb, a locked screen, the panel open). On the idle pill, an amber bell chip counts the ones you haven't looked at yet; click it to open them.
- Downloads and copies finishing or failing. Click a finished one to open its folder.
- An app starting to use the microphone or camera, Bluetooth devices connecting, and the charger being plugged in or out.
- Over a full-screen game or film, alerts still come to the front for a moment. Notifications only do when their app is on your urgent list (or marked critical), unless "Show all notifications" is on. Each kind can be turned off under Settings → Alerts → Over full-screen apps.

### Hosting notifications

Normally Plasma hosts notifications, and the island shows what it sees. It can host them itself instead, in Plasma's place. That adds typed replies, files you can drag out, formatted text, and working buttons on notifications from Flatpak apps.

- Up to three show side by side. New ones are added on the right, the group stays centred, and any others wait for room. "+N" opens the Notifications tab.
- Those that can still be used keep their buttons and reply box in the Notifications tab.
- System Settings → Notifications keeps working, and decides which apps' notifications show and are saved, and for how long they stay up. Its popup position isn't used. By default it doesn't keep those from apps it can't identify: to save them too, turn on their history under Other Applications. Do Not Disturb is KDE's own, along with its shortcut.
- Every notification's popup has a gear, and so does every one in the history. It opens what happens to ones like it: KDE's settings for its app (in history, as a popup, during Do Not Disturb, with a badge), and the island's own for its title from that app, the same four. A title only gets what its app allows, so turning one of its switches on turns the app's on too. When a notification won't be kept in history, the gear on its popup pulses and stays orange. Settings → Notification rules lists the titles' rules, to change or remove them. A notification left without a badge isn't counted among the new ones on the island.
- A click on a notification whose text doesn't all show, on its popup or in the history, shows all of it; the next click opens it. In the history an arrow does the same without opening it. Clicking one, one of its buttons, answering it or opening it up counts as reading it, so it's no longer among the new ones; closing its popup with the X doesn't. Scrolling or swiping up on a popup puts it away as read; down puts it away unread, as its X does.
- The "..." button next to an app's X in the Notifications tab has KDE's settings for it: popups, popups during Do Not Disturb, history and badges. For each of its events, it also has whether it shows a popup or plays a sound, and which one. They're the same settings as in System Settings, so a change in either shows in both. Each saved notification has the same settings button as its popup, next to its X when you point at it. It opens KDE's page for the app with that kind of notification selected, if KDE has settings for it. If an app's notifications come from several services, pick one at the top. Apps KDE can't identify share theirs. The events of apps installed as Flatpaks aren't listed.
- A small helper widget in the system tray lets the island pause, resume and cancel file copies, which only works from inside Plasma. It stays hidden.

To switch, use Settings → Alerts → Let the island host them. A terminal lists what will change and asks first. Plasma's panels restart, so they're gone for a few seconds. If a step fails, the ones before it are undone. "Let Plasma host them" in the same place switches back. From the folder you cloned, the same is:

```sh
bash data/host-switch.sh enable ~/.local/bin/dynamic-island
bash data/host-switch.sh disable ~/.local/bin/dynamic-island
bash data/host-switch.sh status
```

Each switch has its own record in `~/.local/share/dynamic-island/host-switch`: every change, how to undo it, copies of the files from before, and a copy of the script. While the island is the host, it runs as a systemd user service (`dynamic-island.service`), which starts at login and whenever the island stops. Turning Plasma's Notifications widget back on takes direct notifications away from the island, which then says so and lets go of the rest; switch back to Plasma to put that right.

### Panel tabs

- Home: music (click the cover to bring up the player, like the Music tab's Open button), the month calendar (click a day to see its events; public holidays in orange, festivals with an orange dot), weather for the next few hours (click it for the full forecast on weather.com), upcoming events with a Join button for Meet, Zoom and Teams links, and the timers: a time to set up another (click or scroll its numbers, then the play button beside it), a row for each one going (time left, pause, +1, remove) and presets that start one.
- Music: cover with a soft colour glow, seeking, shuffle, repeat and player volume. With more than one player open, chips pick which one the island follows. The level bars, seek bars and a thin edge on the pill take the cover's main colour (Settings → Music → Covers). The lyrics button shows synced lyrics from LRCLIB; click a line to jump to it.
- Timer: several can run at once. Set one up on top: click a number to type it or scroll over it, drag the minute tape or pick a preset, give it a name if you like, and Start adds it to the list below. Each one there has its own time left (click or scroll it the same way), pause, +1, +5 and remove. Start a Pomodoro too (25 minutes of focus, 5 minute breaks, a long one every fourth), one at a time. Its countdown turns red while focusing and green on a break. The island shows the timer that ends first, with "+2" for the others; point at it to see each one. The notification when one is done says which.
- Sound mixer: a menu of every output and one of every input (HDMI, DisplayPort and virtual devices too), the volume of every output in use, mic level, and each app's volume and output. An app's output button turns amber when it isn't on the default output; click the app's icon to mute it. While several outputs are playing, the idle pill shows the volume of each.
- Notifications: the saved ones from the last 7 days, grouped by app, with the new ones marked. Click one to open its app, or the X at the top of an app's card to clear all of that app's notifications. Settings choose how long they're kept and which kinds and apps are saved.
- To-Do: add tasks, tick them off and clear the done ones.
- Deleting a note, clipboard item or task shows Undo for a few seconds.
- With Plasma's clipboard history, Save to notes keeps the selected text or link as a new note.
- From the `⋯` menu: clipboard history, notes, a shelf for dragged files, quick links to sites and folders, a colour picker, and the list of updates (off by default; the count on the idle island opens it either way).
- Settings → Panel → Pages arranges them: drag one by its handle to move it, between "Always in the bar" and "In the ⋯ menu" too, and clear its box to turn it off. The bar shows its own pages, then, after a line, the two from the menu you used last. The panel opens on the bar's first page.

### Quick buttons

The panel has buttons for battery (click it for the next power profile: power save, balanced, performance), volume, Wi-Fi (right-click for Plasma's network popup), Bluetooth (with a badge for a connected device's battery), do not disturb, keeping the screen awake, screenshot and lock. Settings → Panel → Quick buttons puts them in the order you drag them into, and leaves out the ones you clear.

## Requirements

- KDE Plasma 6 on Wayland. The island is a layer-shell surface and uses KWin and Plasma services, so it won't work on X11 or other desktops. For Plasma 5 on X11 (Qt 5.15, KDE Frameworks 5), see the [`port/plasma5-x11`](https://github.com/Alnyz/dynamic-island/tree/port/plasma5-x11) branch, maintained by [@viktorg1](https://github.com/viktorg1).
- Browser downloads show only with Plasma's browser integration add-on installed in the browser.
- It imports Plasma's private MPRIS and volume QML modules, and its notification module while hosting notifications. A Plasma update can change those and break those parts. If the notification module can't be used, the island says so, and the rest keeps working.

Packages on Arch:

```sh
sudo pacman -S --needed git base-devel cmake ninja qt6-base qt6-declarative qt6-shadertools \
    layer-shell-qt kirigami kcalendarcore kguiaddons kconfig kidletime kglobalaccel kwindowsystem \
    plasma-workspace plasma-pa wireplumber networkmanager bluez-utils spectacle pacman-contrib
```

Sounds are previewed with `pw-play` (PipeWire). The quick buttons call `wpctl`, `nmcli`, `bluetoothctl`, `spectacle` and `loginctl`. Counting system updates needs `pacman-contrib`. Updates, and switching who hosts notifications, need a terminal that isn't a Flatpak: `xdg-terminal-exec`, Konsole, Alacritty, kitty, foot, Ghostty, WezTerm, GNOME Terminal or XTerm. The island uses the first of these it finds, unless you choose one in Settings → General → Terminal. `xdg-terminal-exec` opens your desktop's default terminal, which could be a Flatpak: if updates don't work in it, choose another.

## Install

With the packages above installed:

```sh
# Downloads Source Code
git clone https://github.com/iankamin/dynamic-island.git
cd dynamic-island

# Build it Locally
cmake -S . -B build -G Ninja -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build

# Install it and add it to the app menu
cmake --install build

# Run Program
~/.local/bin/dynamic-island
```

Keep the `dynamic-island` folder, as updates are downloaded and built there. To try a build without installing it, quit the island and run `./build/dynamic-island`.

The app icon's pill follows the accent colour. For that, the island keeps its own copy of the icon in `~/.local/share/icons/hicolor/scalable/apps`.

Start at login is a switch in Settings → General. It's always on while the island hosts notifications.

To quit the island, use Settings → General → Quit Dynamic Island. Open it again from the app menu. While it hosts notifications it can't quit, as nothing else would show them: let Plasma host them first.

To update, use Settings → General → Check for updates. It asks the `main` branch of the repository you cloned (`origin`) for new commits, and only when you press it. If there are any, Update now opens a terminal to download, build and install them, then restarts the island. It needs the folder you built in, on `main` and without uncommitted changes. If the download or build fails, the installed version stays as it is.

Run the tests with:

```sh
cd build && ctest
```

`tests/host/run.sh` tests hosting with KDE's real library, on a D-Bus session of its own. It also needs `python-gobject` and takes a few minutes.

## Settings

Open Settings with the gear button in the panel. Its pages are Appearance (style, colours, transparency, size and line height), Idle island (what shows on it, the glances and overrides, and how music, the timer and jobs show), Panel (opening and closing, its pages and quick buttons), Music (covers and lyrics), Alerts (who hosts notifications, what shows, and history), Calendar, Weather, Clipboard and links, and General (startup, hiding, terminal, updates, a link to this repository, a troubleshooting log, reset and quit). Each page is split into titled sections, and the search box finds any setting by its name or its section's.

Public holidays and festivals come from Google's public holiday calendar for your country, picked from your system language (for example en_IN gives India). Choose another country, turn festivals off, or turn holidays off in Settings → Calendar.

For calendar events, paste a calendar's secret iCal address (Google Calendar → Settings → your calendar → Integrate calendar → Secret address in iCal format). The address is kept in the config file and never shown or logged.

Browsers often leave out the cover of a song you skip to. When one is missing, the island looks the song up on the iTunes Search API, sending only the artist and title. For a YouTube video it uses the video's thumbnail instead, which tells YouTube's image server (`i.ytimg.com`) which video it is, and nothing is looked up. If there's still no cover and it's playing from a website, the website's icon takes the place of the app's. The island gets it from the site itself, asking only by its name (`www.youtube.com`): never for the page you're on, and without cookies. Only public HTTPS sites are asked, and icons are kept for up to 30 days in `~/.cache/dynamic-island/sites`. Turn all of these off in Settings → Music → Covers.

Lyrics come from [BetterLyrics](https://lyrics-api.boidu.dev), [lrc.red](https://lrc.red) and QQ Music (through BetterLyrics), which time each word, and from [LRCLIB](https://lrclib.net) when none of them has the song. They are asked only while the lyrics view or the pill's lyric line is shown; the artist, title, album and length are sent. Turn lyrics or any one source off in Settings → Music → Lyrics, where the pill's line can be turned off on its own.

Weather comes from [Open-Meteo](https://open-meteo.com). The location is found from your IP address through geojs.io, or you can set a city in Settings. When the IP lookup has no city name, the place is named from its coordinates through BigDataCloud.

## Where things are stored

By default the Clipboard tab shows Plasma's own history (`~/.local/share/klipper`), which is only ever read, and the island saves no copy of its own. Without one, or when you pick the island's own history in Settings → Clipboard and links, what you copy is saved in the clipboard folder below.

- Settings: `~/.config/dynamic-island.conf` (only readable by you, since it can hold calendar addresses)
- Clipboard history: `~/.local/share/dynamic-island/clipboard`
- Notes: `~/.local/share/dynamic-island/notes`, one text file per note
- To-Do list: `~/.local/share/dynamic-island/todo.json`
- Saved notifications: `~/.local/share/dynamic-island/notifications.json` (only readable by you, since it holds message text)
- Records of who hosts notifications: `~/.local/share/dynamic-island/host-switch` (only readable by you, since they have copies of the settings)

## License

MIT, see [LICENSE](LICENSE).
