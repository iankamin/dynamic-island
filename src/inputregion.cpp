#include "inputregion.h"

#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <QPainterPath>
#include <QRegion>

QRect InputRegion::maskRect(const QRectF &rect)
{
    const QRect r = rect.toAlignedRect();
    return r.isEmpty() ? QRect(r.topLeft(), QSize(1, 1)) : r;
}

void InputRegion::set(QWindow *window, const QRectF &rect)
{
    if (window)
        window->setMask(QRegion(maskRect(rect)));
}

QRegion InputRegion::maskRegion(const QVariantList &shapes)
{
    QRegion region;
    QRectF first;
    for (const QVariant &shape : shapes) {
        const QVariantMap s = shape.toMap();
        const QRectF rect = s.value(QStringLiteral("rect")).toRectF();
        if (first.isNull())
            first = rect;
        // A shape that's only seen, not clicked: clicks go through it.
        if (!s.value(QStringLiteral("input"), true).toBool())
            continue;
        if (!rect.toAlignedRect().isEmpty())
            region += rect.toAlignedRect();
    }
    // Nothing to click: a pixel at the first one's corner.
    return region.isEmpty() ? QRegion(QRect(first.toAlignedRect().topLeft(), QSize(1, 1))) : region;
}

QRegion InputRegion::blurRegion(const QVariantList &shapes)
{
    QRegion region;
    for (const QVariant &shape : shapes) {
        const QVariantMap s = shape.toMap();
        if (s.value(QStringLiteral("blur"), true).toBool())
            region += shapeRegion(s);
    }
    return region;
}

void InputRegion::setShapes(QWindow *window, const QVariantList &shapes, bool blur)
{
    if (!window)
        return;
    window->setMask(maskRegion(shapes));
    const QRegion region = blur ? blurRegion(shapes) : QRegion();
    KWindowEffects::enableBlurBehind(window, !region.isEmpty(), region);
}

void InputRegion::setKeyboard(QWindow *window, bool on, bool exclusive)
{
    if (window)
        LayerShellQt::Window::get(window)->setKeyboardInteractivity(!on      ? LayerShellQt::Window::KeyboardInteractivityNone
                                                                     : exclusive ? LayerShellQt::Window::KeyboardInteractivityExclusive
                                                                                 : LayerShellQt::Window::KeyboardInteractivityOnDemand);
}

void InputRegion::setLayer(QWindow *window, bool overlay)
{
    if (window)
        LayerShellQt::Window::get(window)->setLayer(overlay ? LayerShellQt::Window::LayerOverlay : LayerShellQt::Window::LayerTop);
}

QRegion InputRegion::roundedRegion(const QRectF &rect, qreal radius)
{
    if (rect.isEmpty())
        return {};
    QPainterPath path;
    path.addRoundedRect(rect, radius, radius);
    return QRegion(path.toFillPolygon().toPolygon());
}

QRegion InputRegion::outlineRegion(const QRectF &rect, qreal radius, qreal ear, qreal topR)
{
    if (rect.isEmpty())
        return {};
    const qreal x = rect.x(), y = rect.y(), w = rect.width(), h = rect.height();
    const qreal r = qBound<qreal>(0, radius, qMin(w, h) / 2);
    ear = qMax<qreal>(0, ear);
    topR = qBound<qreal>(0, topR, qMin(w, h) / 2);
    // As Island.qml's ShapePath goes: along the top, down the right, across the bottom, up the left.
    // Angles are Qt's: 0 at three o'clock, going anticlockwise.
    QPainterPath path;
    path.moveTo(x + topR - ear, y);
    path.lineTo(x + w + ear - topR, y);
    if (ear > 0)
        path.arcTo(QRectF(x + w, y, 2 * ear, 2 * ear), 90, 90);
    else if (topR > 0)
        path.arcTo(QRectF(x + w - 2 * topR, y, 2 * topR, 2 * topR), 90, -90);
    path.lineTo(x + w, y + h - r);
    path.arcTo(QRectF(x + w - 2 * r, y + h - 2 * r, 2 * r, 2 * r), 0, -90);
    path.lineTo(x + r, y + h);
    path.arcTo(QRectF(x, y + h - 2 * r, 2 * r, 2 * r), 270, -90);
    path.lineTo(x, y + ear + topR);
    if (ear > 0)
        path.arcTo(QRectF(x - 2 * ear, y, 2 * ear, 2 * ear), 0, 90);
    else if (topR > 0)
        path.arcTo(QRectF(x, y, 2 * topR, 2 * topR), 180, -90);
    path.closeSubpath();
    return QRegion(path.toFillPolygon().toPolygon());
}

QRegion InputRegion::shapeRegion(const QVariantMap &shape)
{
    const QRectF rect = shape.value(QStringLiteral("rect")).toRectF();
    const qreal radius = shape.value(QStringLiteral("radius")).toReal();
    if (shape.contains(QStringLiteral("ear")) || shape.contains(QStringLiteral("topR")))
        return outlineRegion(rect, radius, shape.value(QStringLiteral("ear")).toReal(), shape.value(QStringLiteral("topR")).toReal());
    return roundedRegion(rect, radius);
}

void InputRegion::setBlur(QWindow *window, const QVariantMap &shape, bool on)
{
    if (!window)
        return;
    const QRegion region = shapeRegion(shape);
    KWindowEffects::enableBlurBehind(window, on && !region.isEmpty(), region);
}
