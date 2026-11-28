#pragma once

#include <QObject>
#include <QProcess>
#include <QStringList>
#include <qqmlintegration.h>

// Plasma's network widget, for the Wi-Fi button. The one in the tray can't be opened from outside
// Plasma, so this runs the same widget by itself. The KWin script (data/kwin/fullscreen.js) makes
// its window act like a popup, after asking owns() whether the window is this one.
class NetworkPopup : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.alnyz.DynamicIsland.NetworkPopup")
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit NetworkPopup(QObject *parent = nullptr);
    NetworkPopup(const QString &program, const QStringList &args, QObject *parent = nullptr);
    ~NetworkPopup() override;

    // Opens it, or closes it if it's open.
    Q_INVOKABLE void toggle();

public Q_SLOTS:
    Q_SCRIPTABLE bool owns(int pid) const;

private:
    QProcess m_process;
};
