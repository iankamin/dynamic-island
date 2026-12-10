cmake_minimum_required(VERSION 3.24)
project(dynamic-island LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Gui Quick QuickTest DBus Network Widgets ShaderTools Concurrent Sql)
find_package(KF6CalendarCore REQUIRED)
find_package(KF6GuiAddons REQUIRED)
find_package(KF6Config REQUIRED)
find_package(KF6IdleTime REQUIRED)
find_package(KF6GlobalAccel REQUIRED)
find_package(KF6WindowSystem REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(DBUS1 REQUIRED IMPORTED_TARGET dbus-1)
pkg_check_modules(CUPS REQUIRED IMPORTED_TARGET cups)
find_package(LayerShellQt REQUIRED)
qt_standard_project_setup(REQUIRES 6.8)

qt_add_executable(dynamic-island src/main.cpp)
qt_add_qml_module(dynamic-island
    URI Island
    SOURCES src/inputregion.h src/inputregion.cpp src/notifier.h src/notifier.cpp src/systemstatus.h src/systemstatus.cpp src/appconfig.h src/appconfig.cpp src/calendarsource.h src/calendarsource.cpp src/clipboardhistory.h src/clipboardhistory.cpp src/notesstore.h src/notesstore.cpp src/todostore.h src/todostore.cpp src/covercolor.h src/covercolor.cpp src/blursettings.h src/blursettings.cpp src/windowactivator.h src/windowactivator.cpp src/notificationwatcher.h src/notificationwatcher.cpp src/notificationlog.h src/notificationlog.cpp src/bluetoothwatcher.h src/bluetoothwatcher.cpp src/plasmasettings.h src/plasmasettings.cpp src/camerawatcher.h src/camerawatcher.cpp src/capslockwatcher.h src/capslockwatcher.cpp src/updateswatcher.h src/updateswatcher.cpp src/terminals.h src/terminals.cpp src/jobwatcher.h src/jobwatcher.cpp src/fullscreenwatcher.h src/fullscreenwatcher.cpp src/panelshortcut.h src/panelshortcut.cpp src/mpriseeks.h src/mpriseeks.cpp src/desktopwatcher.h src/desktopwatcher.cpp src/activitywatcher.h src/activitywatcher.cpp src/plasmaclipboard.h src/plasmaclipboard.cpp src/networkpopup.h src/networkpopup.cpp src/kwinscript.h src/kwinscript.cpp src/dodgewatcher.h src/dodgewatcher.cpp src/islandupdater.h src/islandupdater.cpp src/powerprofiles.h src/powerprofiles.cpp src/hostservice.h src/hostservice.cpp src/plasmashortcuts.h src/plasmashortcuts.cpp src/plasmahelper.h src/plasmahelper.cpp src/appnotifysettings.h src/appnotifysettings.cpp src/siteicons.h src/siteicons.cpp src/printjobs.h src/printjobs.cpp
    QML_FILES qml/Main.qml qml/logic.js qml/PlayerSource.qml qml/MprisPlayers.qml qml/Bars.qml qml/Island.qml qml/ControlButton.qml qml/CoverArt.qml qml/MusicPlayer.qml qml/HomePanel.qml qml/TimerModel.qml qml/TimersModel.qml qml/TimerCard.qml qml/TimeDigits.qml qml/QuickButtons.qml qml/weather.js qml/WeatherSource.qml qml/WeatherCard.qml qml/MonthCalendar.qml qml/UpNext.qml qml/MusicCard.qml qml/Prefs.qml qml/Tape.qml qml/TimerTab.qml qml/Pill.qml qml/PixelCat.qml qml/IdleArt.qml qml/VolumeSlider.qml qml/Mixer.qml qml/SoundSource.qml qml/SettingsWindow.qml qml/ClipboardTab.qml qml/NotesTab.qml qml/AlertView.qml qml/ShelfTab.qml qml/QuickLinksTab.qml qml/ColorTab.qml qml/JobsModel.qml qml/NotificationHistory.qml qml/NotificationsTab.qml qml/TodoList.qml qml/LyricsSource.qml qml/LyricsView.qml qml/UpdatesTab.qml qml/Slide.qml qml/TourCard.qml qml/PillMenu.qml qml/PeekSeekBar.qml qml/LivePosition.qml qml/CoverFlyer.qml qml/BluetoothDevices.qml qml/DeviceMenu.qml qml/DeviceList.qml qml/EdgeGlow.qml qml/BatteryButton.qml qml/Countdown.qml qml/ReplyField.qml qml/NotificationButtons.qml qml/NotificationFiles.qml qml/NotificationCard.qml qml/NotificationSettingsMenu.qml qml/NotificationStack.qml qml/NotificationHost.qml qml/NotchShape.qml qml/TopStrip.qml qml/ArrangeList.qml qml/NotificationRules.qml qml/NotificationRulesMenu.qml
)
target_include_directories(dynamic-island PRIVATE src)
qt_add_resources(dynamic-island "icon" PREFIX "/icons" BASE data/icons FILES data/icons/dynamic-island.svg)
qt_add_resources(dynamic-island "kwin" PREFIX "/" FILES data/kwin/fullscreen.js data/kwin/dodge.js)
qt_add_shaders(dynamic-island "shaders" PREFIX "/" FILES shaders/aurora.frag shaders/wave.frag shaders/fireflies.frag)
target_link_libraries(dynamic-island PRIVATE Qt6::Widgets Qt6::Quick Qt6::DBus Qt6::Sql Qt6::Network Qt6::Concurrent KF6::CalendarCore KF6::GuiAddons KF6::ConfigCore KF6::IdleTime KF6::GlobalAccel KF6::WindowSystem PkgConfig::DBUS1 PkgConfig::CUPS LayerShellQt::Interface)

include(GNUInstallDirs)
install(TARGETS dynamic-island)

# A target, not a configure step: the commit changes without CMake running again.
add_custom_target(island_version
    COMMAND ${CMAKE_COMMAND} -DSOURCE=${CMAKE_SOURCE_DIR} -DBUILD=${CMAKE_BINARY_DIR}
        -DBINARY=${CMAKE_INSTALL_FULL_BINDIR}/dynamic-island -DOUT=${CMAKE_BINARY_DIR}/version/islandversion.h
        -P ${CMAKE_SOURCE_DIR}/cmake/version.cmake
    BYPRODUCTS ${CMAKE_BINARY_DIR}/version/islandversion.h
    VERBATIM)
add_dependencies(dynamic-island island_version)
target_include_directories(dynamic-island PRIVATE ${CMAKE_BINARY_DIR}/version)

enable_testing()
find_program(QMLTESTRUNNER qmltestrunner HINTS ${QT6_INSTALL_PREFIX}/${QT6_INSTALL_BINS} /usr/lib/qt6/bin REQUIRED)
add_test(NAME qml COMMAND ${QMLTESTRUNNER} -input ${CMAKE_SOURCE_DIR}/tests -import ${CMAKE_BINARY_DIR})
# Hidden window: the tests simulate the mouse, and a visible one pops up on screen and catches the real pointer.
set_tests_properties(qml PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

configure_file(data/dynamic-island.desktop.in dynamic-island.desktop @ONLY)
install(FILES ${CMAKE_BINARY_DIR}/dynamic-island.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# For hosting notifications; data/host-switch.sh turns both of these on.
configure_file(data/dynamic-island.service.in dynamic-island.service @ONLY)
install(FILES ${CMAKE_BINARY_DIR}/dynamic-island.service DESTINATION ${CMAKE_INSTALL_DATADIR}/systemd/user)
install(DIRECTORY plasma/helper/ DESTINATION ${CMAKE_INSTALL_DATADIR}/plasma/plasmoids/io.github.alnyz.dynamicisland.helper)
install(FILES data/icons/dynamic-island.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)

find_package(Qt6 REQUIRED COMPONENTS Test)
# A private session bus, so the fake players never meet the real ones.
qt_add_executable(tst_mpriseeks tests/cpp/tst_mpriseeks.cpp src/mpriseeks.cpp src/mpriseeks.h)
target_include_directories(tst_mpriseeks PRIVATE src)
target_link_libraries(tst_mpriseeks PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_mpriseeks COMMAND dbus-run-session -- $<TARGET_FILE:tst_mpriseeks>)
# The same, for the fake KWin and activity manager.
qt_add_executable(tst_workspaces tests/cpp/tst_workspaces.cpp src/desktopwatcher.cpp src/desktopwatcher.h src/activitywatcher.cpp src/activitywatcher.h)
target_include_directories(tst_workspaces PRIVATE src)
target_link_libraries(tst_workspaces PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_workspaces COMMAND dbus-run-session -- $<TARGET_FILE:tst_workspaces>)
qt_add_executable(tst_systemstatus tests/cpp/tst_systemstatus.cpp src/systemstatus.cpp src/systemstatus.h)
target_include_directories(tst_systemstatus PRIVATE src)
target_link_libraries(tst_systemstatus PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml KF6::IdleTime)
add_test(NAME cpp_systemstatus COMMAND tst_systemstatus)

qt_add_executable(tst_calendar tests/cpp/tst_calendar.cpp src/calendarsource.cpp src/calendarsource.h)
target_include_directories(tst_calendar PRIVATE src)
target_link_libraries(tst_calendar PRIVATE Qt6::Test Qt6::Network Qt6::Qml Qt6::Concurrent KF6::CalendarCore)
add_test(NAME cpp_calendar COMMAND tst_calendar)

qt_add_executable(tst_appconfig tests/cpp/tst_appconfig.cpp src/appconfig.cpp src/appconfig.h)
target_include_directories(tst_appconfig PRIVATE src)
qt_add_resources(tst_appconfig "icon" PREFIX "/icons" BASE data/icons FILES data/icons/dynamic-island.svg)
target_link_libraries(tst_appconfig PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml)
add_test(NAME cpp_appconfig COMMAND tst_appconfig)

# Everything the script runs is a stand-in, and the settings it changes are copies.
qt_add_executable(tst_hostswitch tests/cpp/tst_hostswitch.cpp)
add_dependencies(tst_hostswitch island_version)
target_include_directories(tst_hostswitch PRIVATE ${CMAKE_BINARY_DIR}/version)
target_link_libraries(tst_hostswitch PRIVATE Qt6::Test)
add_test(NAME cpp_hostswitch COMMAND tst_hostswitch)

# A private session bus, so the tests never claim the real notifications.
qt_add_executable(tst_host tests/cpp/tst_host.cpp src/hostservice.cpp src/hostservice.h src/terminals.cpp src/terminals.h src/plasmahelper.cpp src/plasmahelper.h)
add_dependencies(tst_host island_version)
target_include_directories(tst_host PRIVATE src ${CMAKE_BINARY_DIR}/version)
target_link_libraries(tst_host PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_host COMMAND dbus-run-session -- $<TARGET_FILE:tst_host>)

# A private session bus and folders of its own, so the tests never read or change the real settings.
qt_add_executable(tst_appnotifysettings tests/cpp/tst_appnotifysettings.cpp src/appnotifysettings.cpp src/appnotifysettings.h)
target_include_directories(tst_appnotifysettings PRIVATE src)
target_link_libraries(tst_appnotifysettings PRIVATE Qt6::Test Qt6::DBus Qt6::Qml KF6::ConfigCore)
add_test(NAME cpp_appnotifysettings COMMAND dbus-run-session -- $<TARGET_FILE:tst_appnotifysettings>)

# A private session bus with a fake power service, so the tests never change the real profile.
qt_add_executable(tst_powerprofiles tests/cpp/tst_powerprofiles.cpp src/powerprofiles.cpp src/powerprofiles.h)
target_include_directories(tst_powerprofiles PRIVATE src)
target_link_libraries(tst_powerprofiles PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_powerprofiles COMMAND dbus-run-session -- $<TARGET_FILE:tst_powerprofiles>)

# git and the update script are real; the build, install and restart commands are stand-ins.
qt_add_executable(tst_islandupdater tests/cpp/tst_islandupdater.cpp src/islandupdater.cpp src/islandupdater.h src/terminals.cpp src/terminals.h)
add_dependencies(tst_islandupdater island_version)
target_include_directories(tst_islandupdater PRIVATE src ${CMAKE_BINARY_DIR}/version)
target_link_libraries(tst_islandupdater PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_islandupdater COMMAND tst_islandupdater)

qt_add_executable(tst_terminals tests/cpp/tst_terminals.cpp src/terminals.cpp src/terminals.h)
target_include_directories(tst_terminals PRIVATE src)
target_link_libraries(tst_terminals PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_terminals COMMAND tst_terminals)

qt_add_executable(tst_clipboard tests/cpp/tst_clipboard.cpp src/clipboardhistory.cpp src/clipboardhistory.h)
target_include_directories(tst_clipboard PRIVATE src)
target_link_libraries(tst_clipboard PRIVATE Qt6::Test Qt6::Gui Qt6::Qml KF6::GuiAddons)
add_test(NAME cpp_clipboard COMMAND tst_clipboard)

qt_add_executable(tst_plasmaclipboard tests/cpp/tst_plasmaclipboard.cpp src/plasmaclipboard.cpp src/plasmaclipboard.h)
target_include_directories(tst_plasmaclipboard PRIVATE src)
target_link_libraries(tst_plasmaclipboard PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Sql Qt6::Qml KF6::GuiAddons)
add_test(NAME cpp_plasmaclipboard COMMAND tst_plasmaclipboard)
set_tests_properties(cpp_plasmaclipboard PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

qt_add_executable(tst_networkpopup tests/cpp/tst_networkpopup.cpp src/networkpopup.cpp src/networkpopup.h)
target_include_directories(tst_networkpopup PRIVATE src)
target_link_libraries(tst_networkpopup PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_networkpopup COMMAND dbus-run-session -- $<TARGET_FILE:tst_networkpopup>)

qt_add_executable(tst_notes tests/cpp/tst_notes.cpp src/notesstore.cpp src/notesstore.h)
target_include_directories(tst_notes PRIVATE src)
target_link_libraries(tst_notes PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_notes COMMAND tst_notes)

qt_add_executable(tst_todo tests/cpp/tst_todo.cpp src/todostore.cpp src/todostore.h)
target_include_directories(tst_todo PRIVATE src)
target_link_libraries(tst_todo PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_todo COMMAND tst_todo)

# Its website is a pretend one on this computer.
qt_add_executable(tst_siteicons tests/cpp/tst_siteicons.cpp src/siteicons.cpp src/siteicons.h)
target_include_directories(tst_siteicons PRIVATE src)
target_link_libraries(tst_siteicons PRIVATE Qt6::Test Qt6::Gui Qt6::Network Qt6::Qml)
add_test(NAME cpp_siteicons COMMAND tst_siteicons)

qt_add_executable(tst_covercolor tests/cpp/tst_covercolor.cpp src/covercolor.cpp src/covercolor.h)
target_include_directories(tst_covercolor PRIVATE src)
target_link_libraries(tst_covercolor PRIVATE Qt6::Test Qt6::Gui Qt6::Network Qt6::Qml)
add_test(NAME cpp_covercolor COMMAND tst_covercolor)

qt_add_executable(tst_blursettings tests/cpp/tst_blursettings.cpp src/blursettings.cpp src/blursettings.h)
target_include_directories(tst_blursettings PRIVATE src)
target_link_libraries(tst_blursettings PRIVATE Qt6::Test Qt6::DBus Qt6::Qml KF6::ConfigCore)
add_test(NAME cpp_blursettings COMMAND tst_blursettings)

qt_add_executable(tst_windowactivator tests/cpp/tst_windowactivator.cpp src/windowactivator.cpp src/windowactivator.h)
target_include_directories(tst_windowactivator PRIVATE src)
target_link_libraries(tst_windowactivator PRIVATE Qt6::Test Qt6::DBus Qt6::Qml)
add_test(NAME cpp_windowactivator COMMAND tst_windowactivator)

qt_add_executable(tst_history tests/cpp/tst_history.cpp src/notificationlog.cpp src/notificationlog.h)
target_include_directories(tst_history PRIVATE src)
target_link_libraries(tst_history PRIVATE Qt6::Test Qt6::Qml)
add_test(NAME cpp_history COMMAND tst_history)

qt_add_executable(tst_watchers tests/cpp/tst_watchers.cpp src/notificationwatcher.cpp src/notificationwatcher.h src/jobwatcher.cpp src/jobwatcher.h src/bluetoothwatcher.cpp src/bluetoothwatcher.h
    src/plasmasettings.cpp src/plasmasettings.h src/camerawatcher.cpp src/camerawatcher.h src/capslockwatcher.cpp src/capslockwatcher.h src/updateswatcher.cpp src/updateswatcher.h src/terminals.cpp src/terminals.h src/fullscreenwatcher.cpp src/fullscreenwatcher.h src/kwinscript.cpp src/kwinscript.h src/dodgewatcher.cpp src/dodgewatcher.h src/inputregion.cpp src/inputregion.h src/printjobs.cpp src/printjobs.h)
target_include_directories(tst_watchers PRIVATE src)
target_link_libraries(tst_watchers PRIVATE Qt6::Test Qt6::Gui Qt6::DBus Qt6::Qml Qt6::Concurrent KF6::ConfigCore KF6::WindowSystem PkgConfig::DBUS1 PkgConfig::CUPS LayerShellQt::Interface)
add_test(NAME cpp_watchers COMMAND tst_watchers)
set_tests_properties(cpp_watchers PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)
