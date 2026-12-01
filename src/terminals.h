#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <qqmlintegration.h>

// The terminals the island can open for updates and for switching who hosts notifications. Only
// ones installed outside Flatpak count: in its sandbox, a command may not reach pacman or sudo.
class Terminals : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // [{key, label}] for those that are installed. The first is the one used without a choice.
    Q_PROPERTY(QVariantList installed READ installed NOTIFY changed)

public:
    explicit Terminals(QObject *parent = nullptr);

    QVariantList installed() const { return m_installed; }
    // Looks again: one may have been installed or removed.
    Q_INVOKABLE void refresh();

    // Those found in these folders, or in PATH without any.
    static QVariantList installedIn(const QStringList &folders = {});
    // The full path of the chosen terminal (a key from installed), or of the first one there is if
    // it's empty, unknown or gone. Empty without any.
    static QString find(const QString &chosen, const QStringList &folders = {});
    // Runs a program and its arguments in a terminal, given its path. Each has its own option for it.
    static QStringList command(const QString &terminal, const QStringList &program);
    // Runs a command in a systemd unit of its own, so it isn't closed along with the island.
    static QStringList inUnit(const QStringList &command);
    // Runs a program, then waits for Enter, so its result can be read. Not every terminal can stay
    // open by itself.
    static QStringList thenWait(const QStringList &program);
    // Starts a command. False if it couldn't be, or is empty.
    static bool start(QStringList command);

Q_SIGNALS:
    void changed();

private:
    QVariantList m_installed;
};
