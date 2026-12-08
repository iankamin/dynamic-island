#pragma once

#include <QObject>
#include <QPointF>
#include <QString>
#include <QVariantList>
#include <qqmlintegration.h>

// For hiding the island behind windows (or bringing it out over a full-screen app): the windows
// near it, the pointer at the screen edge above it, and the pointer just below the edge. They come
// from a KWin script (data/kwin/dodge.js) that calls the scriptable slots below over D-Bus, and are
// relative to the island's surface.
class DodgeWatcher : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.alnyz.DynamicIsland.Dodge")
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // A rect per window; empty while off.
    Q_PROPERTY(QVariantList windows READ windows NOTIFY windowsChanged)
    // How far along the edge the pointer is, or -1 when it's anywhere else. Only followed while there are windows.
    Q_PROPERTY(int edgeX READ edgeX NOTIFY edgeXChanged)
    // Where the pointer is near the top of the surface, or (-1, -1). Only followed while there are windows.
    Q_PROPERTY(QPointF pointer READ pointer NOTIFY pointerChanged)

public:
    explicit DodgeWatcher(QObject *parent = nullptr);
    ~DodgeWatcher() override;

    // "[[x, y, width, height], ...]" to rects; anything malformed is left out.
    static QVariantList parse(const QString &json);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QVariantList windows() const { return m_windows; }
    int edgeX() const { return m_edgeX; }
    QPointF pointer() const { return m_pointer; }
    bool loaded() const { return m_loaded; }

public Q_SLOTS:
    Q_SCRIPTABLE void reportWindows(const QString &json);
    Q_SCRIPTABLE void reportEdge(int x);
    Q_SCRIPTABLE void reportPointer(int x, int y);
    Q_SCRIPTABLE void reportSwitch();

Q_SIGNALS:
    void enabledChanged();
    void windowsChanged();
    void edgeXChanged();
    void pointerChanged();
    // The virtual desktop or Activity changed. Its windows follow.
    void desktopSwitched();

private:
    void setWindows(const QVariantList &windows);
    void setEdgeX(int x);
    void setPointer(const QPointF &at);
    void load();
    void unload();

    bool m_enabled = false;
    bool m_loaded = false;
    QVariantList m_windows;
    int m_edgeX = -1;
    QPointF m_pointer{-1, -1};
};
