#pragma once

#include <QObject>
#include <QProcess>
#include <QVariantList>
#include <QTimer>
#include <optional>
#include <qqmlintegration.h>

// The packages with an update waiting: official ones from `checkupdates` (pacman-contrib) and AUR
// ones from paru or yay, if there is one. Both run every 30 minutes while enabled, side by side, so
// neither has to wait for the other or hides what it found.
class UpdatesWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // Official packages. -1 until the first check finishes, or when checkupdates is missing or failed.
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // [{name, from, to, link, diff, source}] for the updates found, in checkupdates' order. link
    // shows what changed, as a diff or (if diff is false) as the history, and source is the new
    // version's file with its checksums: .SRCINFO, or the PKGBUILD for AUR packages.
    Q_PROPERTY(QVariantList packages READ packages NOTIFY countChanged)
    // The same for AUR packages. The count is -1 until a check has worked; one that fails later
    // keeps the last answer.
    Q_PROPERTY(int aurCount READ aurCount NOTIFY aurChanged)
    Q_PROPERTY(QVariantList aurPackages READ aurPackages NOTIFY aurChanged)
    // Whether paru or yay is there to check and update AUR packages.
    Q_PROPERTY(bool aurHelper READ hasAurHelper NOTIFY aurChanged)

public:
    explicit UpdatesWatcher(QObject *parent = nullptr);

    // checkupdates exits 0 with one line per update, 2 with none, anything else is an error.
    static int parse(int exitCode, const QByteArray &out);
    // "name old -> new" lines into {name, from, to}. yay adds the update's age after new.
    static QVariantList parseList(const QByteArray &out);
    // `paru -Qua` or `yay -Qua`. Both exit 1 when there's nothing to update and when they fail, but
    // only a failure prints an error. Nothing when it failed.
    static std::optional<QVariantList> parseAur(int exitCode, const QByteArray &out, const QByteArray &err);
    // What changed in a package (by its base, which split packages share) since a commit. Without
    // one it's the history: the last commit's diff alone could leave out changes from before it.
    static QString aurLink(const QString &base, const QString &since);
    // The commit a version was built from, or empty. commits are newest first, and versions is what
    // `git grep` finds of their epoch, pkgver and pkgrel. Of several with that version it's the
    // oldest, as it isn't known which was built: the diff may then show too much, never too little.
    static QString versionCommit(const QStringList &commits, const QString &versions, const QString &version);
    static QString aurSource(const QString &base);
    // The same for official packages, from Arch's GitLab, which has a tag for each version.
    static QString officialLink(const QString &base, const QString &from, const QString &to);
    static QString officialSource(const QString &base, const QString &to);
    // What the terminal runs to update the official packages, with the AUR helper or (without one)
    // pacman. It only asks for the password. Every other question gets its default answer, which for
    // a conflict is to stop; then it can be run again with the questions.
    static QString upgradeScript(const QString &helper);
    // The same for AUR packages. Nobody has to have reviewed their build scripts, so it only asks for
    // the password when it's needed, mostly to install what was built, and doesn't keep it going.
    static QString aurUpgradeScript(const QString &helper);
    // Opens a terminal for a script. With systemd it starts in a unit of its own, so it can't be
    // closed with the island in the middle of an upgrade. Konsole may move itself to one anyway.
    static QStringList terminalCommand(const QString &script, bool systemd);

    bool enabled() const { return m_timer.isActive(); }
    void setEnabled(bool on);
    int count() const { return m_count; }
    QVariantList packages() const { return m_packages; }
    int aurCount() const { return m_aurCount; }
    QVariantList aurPackages() const { return m_aurPackages; }
    bool hasAurHelper() const;
    // Open a terminal (Konsole) running the upgrade; the checks run again once the database changes.
    Q_INVOKABLE void upgrade();
    Q_INVOKABLE void upgradeAur();

Q_SIGNALS:
    void enabledChanged();
    void countChanged();
    void aurChanged();

private:
    void check();
    void checkRepo();
    void checkAur();
    void setOfficial(int count, const QVariantList &packages);
    void setAur(int count, const QVariantList &packages);

    QTimer m_timer;
    QTimer m_settle;
    QProcess m_proc;
    bool m_again = false;
    int m_count = -1;
    QVariantList m_packages;
    QProcess m_aurProc;
    bool m_aurAgain = false;
    int m_aurCount = -1;
    QVariantList m_aurPackages;
};
