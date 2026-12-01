#pragma once

#include <QObject>
#include <qqmlintegration.h>

// The shortcuts of Plasma's Notifications widget, for while the island replaces it. They keep the
// widget's own names, so KDE's settings pages still show and change the same keys.
class PlasmaShortcuts : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Once on, they stay registered until the island closes: removing them would forget the user's keys.
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)

public:
    using QObject::QObject;

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);

Q_SIGNALS:
    void enabledChanged();
    void doNotDisturbToggled();
    void historyCleared();

private:
    bool m_enabled = false;
    bool m_registered = false;
};
