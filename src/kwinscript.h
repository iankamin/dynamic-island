#pragma once

#include <QString>

// Runs the scripts bundled in data/kwin inside KWin.
namespace KWinScript
{
// Copies the bundled script out (KWin loads scripts from files) and runs it under name, in place of
// one left over from a crash. False if KWin didn't take it.
bool load(const QString &name, const QString &resource);
void unload(const QString &name);
}
