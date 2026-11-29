# Run on every build (see CMakeLists.txt): records the commit being built, and where, for IslandUpdater.
# The header is only rewritten when something changed, so an unchanged commit recompiles nothing.
execute_process(COMMAND git -C ${SOURCE} rev-parse HEAD OUTPUT_VARIABLE COMMIT OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
file(CONFIGURE OUTPUT ${OUT} @ONLY CONTENT [[#pragma once
#define ISLAND_COMMIT "@COMMIT@"
#define ISLAND_SOURCE_DIR "@SOURCE@"
#define ISLAND_BUILD_DIR "@BUILD@"
#define ISLAND_BINARY "@BINARY@"
]])
