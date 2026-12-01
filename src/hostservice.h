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
    // Opens a terminal that makes or undoes the switch (data/host-switch.sh), outside the island's
    // own unit, as it restarts the island. False if there's no script or terminal.
    Q_INVOKABLE bool openSwitch(bool toIsland);
    Q_INVOKABLE void openKdeSettings();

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
