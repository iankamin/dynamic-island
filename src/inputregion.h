#pragma once

#include <QObject>
#include <QRectF>
#include <QVariantList>
#include <QWindow>
#include <qqmlintegration.h>

class InputRegion : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    // On Qt Wayland, QWindow::setMask sets the surface input region, so clicks
    // outside the visible pill fall through to the panel underneath.
    Q_INVOKABLE void set(QWindow *window, const QRectF &rect);
    // The mask for rect; an empty one becomes 1x1, since an empty mask lets the whole window take clicks.
    static QRect maskRect(const QRectF &rect);
    // The same for several shapes at once: the island and its notifications. Each has its own
    // radius for the blur, as {rect, radius}.
    Q_INVOKABLE void setShapes(QWindow *window, const QVariantList &shapes, bool blur);
    static QRegion maskRegion(const QVariantList &shapes);
    static QRegion blurRegion(const QVariantList &shapes);
    // Lets the layer-shell surface take keyboard focus when clicked (OnDemand), or never.
    // Exclusive takes it straight away, for the panel opened with the shortcut.
    Q_INVOKABLE void setKeyboard(QWindow *window, bool on, bool exclusive = false);
    // Overlay sits above full-screen windows; Top, the usual layer, sits below them.
    Q_INVOKABLE void setLayer(QWindow *window, bool overlay);
    // KWin blurs what's behind the island's rounded shape (for the see-through look), or nothing.
    Q_INVOKABLE void setBlur(QWindow *window, const QRectF &rect, qreal radius, bool on);
    // The blur region: rect with rounded corners, as KWin takes it.
    static QRegion roundedRegion(const QRectF &rect, qreal radius);
};
