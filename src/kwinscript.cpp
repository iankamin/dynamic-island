#include "kwinscript.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>

namespace
{
QDBusMessage scripting(const QString &method)
{
    return QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting"), QStringLiteral("org.kde.kwin.Scripting"), method);
}
}

bool KWinScript::load(const QString &name, const QString &resource)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    QDir().mkpath(dir);
    const QString path = dir + QLatin1Char('/') + QFileInfo(resource).fileName();
    QFile::remove(path);
    if (!QFile::copy(resource, path)) {
        qWarning("KWinScript: could not write %s", qPrintable(path));
        return false;
    }
    auto bus = QDBusConnection::sessionBus();
    // A script left over from a crash would still call the old instance.
    unload(name);
    const QDBusReply<int> id = bus.call(scripting(QStringLiteral("loadScript")) << path << name);
    if (!id.isValid() || id.value() < 0) {
        qWarning("KWinScript: KWin did not load %s", qPrintable(name));
        return false;
    }
    // Not /Scripting/Script<id>'s run(): KWin numbers a script by how many are loaded, so once one
    // has gone, the new one can get the number of another that's still there. It doesn't get that
    // path, and run() goes to the other script, which is already running: this one never would.
    // start() runs every loaded script that isn't running yet, as System Settings does on Apply.
    bus.call(scripting(QStringLiteral("start")));
    return true;
}

void KWinScript::unload(const QString &name)
{
    QDBusConnection::sessionBus().call(scripting(QStringLiteral("unloadScript")) << name);
}
