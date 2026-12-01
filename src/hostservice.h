#pragma once

#include <QObject>
#include <QString>
#include <qqmlintegration.h>

// Who handles notifications: the two D-Bus names Plasma's notification library claims, one for
// apps that send them directly and one for those that use the desktop portal.
class HostService : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // "" (nobody), "island", "plasma" or "other".
    Q_PROPERTY(QString direct READ direct NOTIFY changed)
    Q_PROPERTY(QString portal READ portal NOTIFY changed)
    // "off": Plasma hosts and that's what was chosen. "ready": both names are free to claim.
    // "active": the island has both. "waiting": something else has one, so it hasn't claimed either.
    // "lost": it had both, and something else took one.
    Q_PROPERTY(QString state READ state NOTIFY changed)
    // Whether the island was chosen to host them.
    Q_PROPERTY(bool wanted READ wanted WRITE setWanted NOTIFY changed)

public:
    explicit HostService(QObject *parent = nullptr);

    static QString stateFor(bool wanted, bool hadBoth, const QString &direct, const QString &portal);

    QString direct() const { return m_direct; }
    QString portal() const { return m_portal; }
    QString state() const;
    bool wanted() const { return m_wanted; }
    void setWanted(bool on);

    // Gives both names up. The library never gives up the portal's, and Plasma can't claim what's
    // still held here.
    Q_INVOKABLE void release();
    // Opens a terminal (the chosen one, see Terminals::find) that makes or undoes the switch
    // (data/host-switch.sh), outside the island's own unit, as it restarts the island. False if
    // there's no script or terminal.
    Q_INVOKABLE bool openSwitch(bool toIsland, const QString &terminal);
    // The command openSwitch() runs, given the terminal's path. Empty without one.
    static QStringList switchCommand(const QString &terminal, const QString &script, bool toIsland, const QString &binary);
    // KDE's notification settings, at the page for an app or service with one of its events open.
    // It's started apart from the island, whose service would take it along when it stops.
    Q_INVOKABLE void openKdeSettings(const QString &desktopEntry = {}, const QString &service = {}, const QString &event = {});
    // What System Settings is started with, the same as when Plasma does it. Apps choose the names,
    // so any that could be taken for something else are left out.
    static QStringList kdeSettingsArguments(const QString &desktopEntry, const QString &service, const QString &event);

Q_SIGNALS:
    void changed();

private:
    void refresh();
    static QString ownerOf(const QString &name);

    QString m_direct;
    QString m_portal;
    bool m_wanted = false;
    bool m_hadBoth = false;
};
