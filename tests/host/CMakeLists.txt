# Runs the real host and helper widget, with KDE's real library, on a session bus of their own.
# run.sh builds and runs it; it's separate from the other tests as it needs Python's GObject
# bindings, the desktop portal and a few minutes.
cmake_minimum_required(VERSION 3.24)
project(hosttest LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
set(SRC ${CMAKE_SOURCE_DIR}/../../src)
find_package(Qt6 6.8 REQUIRED COMPONENTS Gui Qml Quick DBus)
find_package(KF6GlobalAccel REQUIRED)
find_package(KF6Config REQUIRED)
file(WRITE ${CMAKE_BINARY_DIR}/islandversion.h "#define ISLAND_SOURCE_DIR \"\"\n#define ISLAND_BINARY \"\"\n")
add_executable(hosttest main.cpp ${SRC}/hostservice.cpp ${SRC}/hostservice.h ${SRC}/terminals.cpp ${SRC}/terminals.h ${SRC}/plasmahelper.cpp ${SRC}/plasmahelper.h
    ${SRC}/plasmashortcuts.cpp ${SRC}/plasmashortcuts.h
    ${SRC}/appnotifysettings.cpp ${SRC}/appnotifysettings.h)
target_include_directories(hosttest PRIVATE ${SRC} ${CMAKE_BINARY_DIR})
target_link_libraries(hosttest PRIVATE Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::GlobalAccel KF6::ConfigCore)
