#include "dodgewatcher.h"

#include "kwinscript.h"

#include <QDBusConnection>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRectF>

namespace
{
const QString kService = QStringLiteral("io.github.alnyz.DynamicIsland");
const QString kPath = QStringLiteral("/Dodge");
const QString kScriptName = QStringLiteral("dynamic-island-dodge");
}

DodgeWatcher::DodgeWatcher(QObject *parent)
    : QObject(parent)
{
}

DodgeWatcher::~DodgeWatcher()
{
    unload();
}

void DodgeWatcher::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on) {
        load();
    } else {
        unload();
        setWindows({});
        setEdgeX(-1);
        setPointer({-1, -1});
    }
    Q_EMIT enabledChanged();
}

void DodgeWatcher::reportWindows(const QString &json)
{
    if (m_enabled)
        setWindows(parse(json));
}

void DodgeWatcher::reportEdge(int x)
{
    if (m_enabled)
        setEdgeX(qMax(-1, x));
}

void DodgeWatcher::reportPointer(int x, int y)
{
    if (!m_enabled)
        return;
    // Anything off the surface means it's elsewhere.
    setPointer(x < 0 || y < 0 ? QPointF(-1, -1) : QPointF(x, y));
}

void DodgeWatcher::reportSwitch()
{
    if (m_enabled)
        Q_EMIT desktopSwitched();
}

QVariantList DodgeWatcher::parse(const QString &json)
{
    QVariantList out;
    const QJsonArray rows = QJsonDocument::fromJson(json.toUtf8()).array();
    for (const QJsonValue &row : rows) {
        const QJsonArray r = row.toArray();
        if (r.size() != 4)
            continue;
        const QRectF rect(r.at(0).toDouble(), r.at(1).toDouble(), r.at(2).toDouble(), r.at(3).toDouble());
        if (!rect.isEmpty())
            out.append(rect);
    }
    return out;
}

void DodgeWatcher::setWindows(const QVariantList &windows)
{
    if (windows == m_windows)
        return;
    m_windows = windows;
    Q_EMIT windowsChanged();
}

void DodgeWatcher::setEdgeX(int x)
{
    if (x == m_edgeX)
        return;
    m_edgeX = x;
    Q_EMIT edgeXChanged();
}

void DodgeWatcher::setPointer(const QPointF &at)
{
    if (at == m_pointer)
        return;
    m_pointer = at;
    Q_EMIT pointerChanged();
}

void DodgeWatcher::load()
{
    auto bus = QDBusConnection::sessionBus();
    // FullScreenWatcher shares the name and gives it up at the end. Asking again for one this
    // process already has is fine; another running island having it isn't, and its script stays.
    if (!bus.registerService(kService)) {
        qWarning("DodgeWatcher: could not take %s on the session bus", qPrintable(kService));
        return;
    }
    if (!bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots))
        return;
    m_loaded = true;
    KWinScript::load(kScriptName, QStringLiteral(":/data/kwin/dodge.js"));
}

void DodgeWatcher::unload()
{
    if (!m_loaded)
        return;
    m_loaded = false;
    KWinScript::unload(kScriptName);
    QDBusConnection::sessionBus().unregisterObject(kPath);
}
