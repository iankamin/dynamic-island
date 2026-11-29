#include "fullscreenwatcher.h"

#include "kwinscript.h"

#include <QDBusConnection>

namespace
{
const QString kService = QStringLiteral("io.github.alnyz.DynamicIsland");
const QString kPath = QStringLiteral("/FullScreen");
const QString kScriptName = QStringLiteral("dynamic-island-fullscreen");
}

FullScreenWatcher::FullScreenWatcher(QObject *parent)
    : QObject(parent)
{
}

FullScreenWatcher::~FullScreenWatcher()
{
    unloadScript();
}

void FullScreenWatcher::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on)
        loadScript();
    else
        unloadScript();
    Q_EMIT enabledChanged();
}

void FullScreenWatcher::setScreenName(const QString &name)
{
    if (name == m_screen)
        return;
    m_screen = name;
    Q_EMIT screenNameChanged();
    update();
}

void FullScreenWatcher::reportActivated(const QString &output, bool fullScreen, const QString &resourceClass)
{
    if (resourceClass.isEmpty() || resourceClass == QLatin1String("dynamic-island"))
        return;
    m_output = output;
    m_fullScreen = fullScreen;
    update();
    Q_EMIT switched();
}

void FullScreenWatcher::reportFullScreen(const QString &output, bool fullScreen)
{
    m_output = output;
    m_fullScreen = fullScreen;
    update();
}

void FullScreenWatcher::update()
{
    const bool on = m_fullScreen && (m_screen.isEmpty() || m_output == m_screen);
    if (on == m_active)
        return;
    m_active = on;
    Q_EMIT activeChanged();
}

void FullScreenWatcher::loadScript()
{
    auto bus = QDBusConnection::sessionBus();
    // Another running island owns the name; its script must stay loaded.
    if (!bus.registerService(kService)) {
        qWarning("FullScreenWatcher: could not take %s on the session bus", qPrintable(kService));
        return;
    }
    if (!bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots)) {
        bus.unregisterService(kService);
        return;
    }
    m_loaded = true;
    KWinScript::load(kScriptName, QStringLiteral(":/data/kwin/fullscreen.js"));
}

void FullScreenWatcher::unloadScript()
{
    if (!m_loaded)
        return;
    m_loaded = false;
    auto bus = QDBusConnection::sessionBus();
    KWinScript::unload(kScriptName);
    bus.unregisterObject(kPath);
    bus.unregisterService(kService);
}
