#pragma once

#include <QObject>
#include <QProcess>
#include <QVariantList>
#include <QTimer>
#include <optional>
#include <qqmlintegration.h>

// The packages with an update waiting: official ones from `checkupdates` (pacman-contrib), Flatpaks,
// which are listed with those, and AUR ones from paru or yay, if there is one. They're all checked
// every 30 minutes while enabled, side by side, so none has to wait for another or hides what it found.
class UpdatesWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // Official packages and Flatpaks (see total). For the packages alone, it's -1 until the first
    // check finishes, or when checkupdates is missing or failed. For Flatpaks, a check that fails
    // later keeps the last answer, and it's 0 without Flatpak.
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // [{name, from, to, link, diff, source}] for the updates found, in checkupdates' order. link
    // shows what changed, as a diff or (if diff is false) as the history, and source is the new
    // version's file with its checksums: .SRCINFO, or the PKGBUILD for AUR packages. Flatpaks come
    // last, as {name, from, to, flatpak: true}.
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
    // Two kinds of updates as one count. Unless there are some, it's only 0 if both are known.
    static int total(int official, int flatpaks);
    // Prints what parseFlatpaks reads. Translations and debug files are hidden without --all, but
    // `flatpak update` updates them too, so the count would be too low.
    static QString flatpakCheckScript();
    // What `flatpak list` says is installed, an empty line, then the updates from `flatpak remote-ls`,
    // both as ref, commit, version and name with tabs between. Nothing when it failed.
    static std::optional<QVariantList> parseFlatpaks(int exitCode, const QByteArray &out);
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
    // The same for what's in the official list. Flatpaks come after the packages, and only if those
    // worked. On their own they don't need sudo: Flatpak asks for a password itself if it has to.
    static QString officialScript(bool packages, bool flatpaks, const QString &helper);
    // The same as upgradeScript for AUR packages. It also gets sudo's permission at the start, so build scripts, which
    // nobody has to have reviewed, can use it until it times out. It isn't kept going after that.
    static QString aurUpgradeScript(const QString &helper);
    // Opens a terminal, given its path, for a script. With systemd it starts in a unit of its own, so
    // it can't be closed with the island in the middle of an upgrade. Empty without a terminal.
    static QStringList terminalCommand(const QString &terminal, const QString &script, bool systemd);

    bool enabled() const { return m_timer.isActive(); }
    void setEnabled(bool on);
    int count() const { return total(m_count, m_flatpakCount); }
    QVariantList packages() const { return m_packages + m_flatpaks; }
    int aurCount() const { return m_aurCount; }
    QVariantList aurPackages() const { return m_aurPackages; }
    bool hasAurHelper() const;
    // Open a terminal (the chosen one, see Terminals::find) running the upgrade; the checks run again
    // once the database, or what Flatpak has installed, changes. False if there's no terminal, or it couldn't be started.
    Q_INVOKABLE bool upgrade(const QString &terminal);
    Q_INVOKABLE bool upgradeAur(const QString &terminal);

Q_SIGNALS:
    void enabledChanged();
    void countChanged();
    void aurChanged();

private:
    void check();
    void checkRepo();
    void checkAur();
    void checkFlatpaks();
    void setFlatpaks(int count, const QVariantList &flatpaks);
    void setOfficial(int count, const QVariantList &packages);
    void setAur(int count, const QVariantList &packages);

    QTimer m_timer;
    QTimer m_settle;
    QProcess m_proc;
    bool m_again = false;
    int m_count = -1;
    QVariantList m_packages;
    QTimer m_flatpakSettle;
    QProcess m_flatpakProc;
    bool m_flatpakAgain = false;
    int m_flatpakCount = -1;
    QVariantList m_flatpaks;
    QProcess m_aurProc;
    bool m_aurAgain = false;
    int m_aurCount = -1;
    QVariantList m_aurPackages;
};
