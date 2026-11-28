#pragma once

#include <QDBusArgument>
#include <QList>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <qqmlintegration.h>

// A virtual desktop as KWin lists it: (uss).
struct DesktopRow {
    uint position = 0;
    QString id;
    QString name;
};
using DesktopRows = QList<DesktopRow>;

QDBusArgument &operator<<(QDBusArgument &arg, const DesktopRow &row);
const QDBusArgument &operator>>(const QDBusArgument &arg, DesktopRow &row);

// KWin's virtual desktops and which one is showing, for the idle pill's pager.
class DesktopWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // [{id, number, name, current}] in KWin's order; empty while off or unknown.
    Q_PROPERTY(QVariantList desktops READ desktops NOTIFY desktopsChanged)

public:
    explicit DesktopWatcher(QObject *parent = nullptr);

    static QVariantList describe(DesktopRows rows, const QString &current);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QVariantList desktops() const { return m_desktops; }
    // Shows that desktop. The list follows when KWin says it has switched.
    Q_INVOKABLE void switchTo(const QString &id);

Q_SIGNALS:
    void enabledChanged();
    void desktopsChanged();

private Q_SLOTS:
    void refresh();
    void onCurrentChanged(const QString &id);

private:
    void update();

    bool m_enabled = false;
    DesktopRows m_rows;
    QString m_current;
    QVariantList m_desktops;
};
