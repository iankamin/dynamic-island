#pragma once

#include <QObject>
#include <QProcess>
#include <QStringList>
#include <qqmlintegration.h>

// Updates the island itself from the Git checkout it was built in, with data/update.sh.
// It only checks when asked.
class IslandUpdater : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // The checkout is still there, with the tools to check it.
    Q_PROPERTY(bool supported READ supported CONSTANT)
    // "", "checking", "current", "available", "updating" (handed to the terminal), "noTerminal"
    // (there's none to hand it to) or "failed".
    Q_PROPERTY(QString state READ state NOTIFY changed)
    // What the new commits on main say, newest first.
    Q_PROPERTY(QStringList changes READ changes NOTIFY changed)
    // Why the checkout can't be updated: "branch", "changes" or "diverged"; empty when it can.
    Q_PROPERTY(QString blocked READ blocked NOTIFY changed)
    // The commit this build was made from, shortened.
    Q_PROPERTY(QString version READ version CONSTANT)

public:
    explicit IslandUpdater(QObject *parent = nullptr);
    IslandUpdater(const QString &source, const QString &script, const QString &commit, QObject *parent = nullptr);

    bool supported() const;
    QString state() const { return m_state; }
    QStringList changes() const { return m_changes; }
    QString blocked() const { return m_blocked; }
    QString version() const { return m_commit.left(7); }

    Q_INVOKABLE void check();
    // Opens a terminal (the chosen one, see Terminals::find) that updates, builds, installs and
    // restarts the island.
    Q_INVOKABLE void update(const QString &terminal);

    // The command update() runs, given the terminal's path. The terminal gets its own systemd unit:
    // as part of the island's, restarting the island would close it halfway.
    static QStringList updateCommand(const QString &terminal, const QString &script, const QString &source, const QString &build, const QString &binary);

Q_SIGNALS:
    void changed();

private:
    void setState(const QString &state);

    QString m_source;
    QString m_script;
    QString m_commit;
    QString m_state;
    QStringList m_changes;
    QString m_blocked;
    QProcess m_proc;
};
