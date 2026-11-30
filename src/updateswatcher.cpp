#include "updateswatcher.h"
#include <QFile>
#include <QFileSystemWatcher>
#include <QHash>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>

namespace
{
bool installed(const char *program)
{
    return !QStandardPaths::findExecutable(QLatin1String(program)).isEmpty();
}

// Empty without one.
QString aurHelper()
{
    return installed("paru") ? QStringLiteral("paru") : installed("yay") ? QStringLiteral("yay") : QString();
}

QString readText(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

QString git(const QString &repo, const QStringList &args)
{
    QProcess p;
    p.setStandardErrorFile(QProcess::nullDevice());
    p.start(QStringLiteral("git"), QStringList{QStringLiteral("-C"), repo} + args);
    if (p.waitForFinished(2000) && p.exitStatus() == QProcess::NormalExit)
        return QString::fromUtf8(p.readAllStandardOutput());
    p.kill();
    p.waitForFinished(500);
    return {};
}

// The commit to compare an AUR package with: what's installed was built from it. Packages made
// straight from Git work out their own version, so for those it's the commit last reviewed in paru
// or yay, if there is one. Updates that ask for nothing but the password don't count as reviews.
QString compareWith(const QString &clone, const QString &version)
{
    if (!QFile::exists(clone + QStringLiteral("/.git")))
        return {};
    const QStringList commits = git(clone, {QStringLiteral("rev-list"), QStringLiteral("-n"), QStringLiteral("100"), QStringLiteral("HEAD")}).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    if (!commits.isEmpty()) {
        const QString versions = git(clone, QStringList{QStringLiteral("grep"), QStringLiteral("-E"), QStringLiteral("^\\s*(epoch|pkgver|pkgrel) = ")}
                                                + commits + QStringList{QStringLiteral("--"), QStringLiteral(".SRCINFO")});
        const QString found = UpdatesWatcher::versionCommit(commits, versions, version);
        if (!found.isEmpty())
            return found;
    }
    return readText(clone + QStringLiteral("/.git/AUR_SEEN")).trimmed();
}

// Adds link, diff and source to the rows. helper is the AUR helper, or empty for official packages.
QVariantList withLinks(QVariantList list, const QString &helper = QString())
{
    const QString clones = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation)
        + (helper == QLatin1String("paru") ? QStringLiteral("/paru/clone/") : QStringLiteral("/yay/"));
    for (QVariant &item : list) {
        QVariantMap row = item.toMap();
        const QString name = row.value(QStringLiteral("name")).toString();
        const QString from = row.value(QStringLiteral("from")).toString();
        const QString to = row.value(QStringLiteral("to")).toString();
        const QStringList desc = readText(QStringLiteral("/var/lib/pacman/local/%1-%2/desc").arg(name, from)).split(QLatin1Char('\n'));
        const qsizetype at = desc.indexOf(QStringLiteral("%BASE%"));
        const QString base = at >= 0 && at + 1 < desc.size() ? desc.at(at + 1) : name;
        const QString link = helper.isEmpty() ? UpdatesWatcher::officialLink(base, from, to)
                                              : UpdatesWatcher::aurLink(base, compareWith(clones + base, from));
        row.insert(QStringLiteral("link"), link);
        row.insert(QStringLiteral("diff"), helper.isEmpty() || link.contains(QStringLiteral("/diff/")));
        row.insert(QStringLiteral("source"), helper.isEmpty() ? UpdatesWatcher::officialSource(base, to) : UpdatesWatcher::aurSource(base));
        item = row;
    }
    return list;
}

// The address of a package's project, as Arch's own tools (devtools) name it.
QString archProject(QString base)
{
    static const QRegularExpression inside(QStringLiteral("([a-zA-Z0-9]+)\\+([a-zA-Z]+)"));
    static const QRegularExpression other(QStringLiteral("[^a-zA-Z0-9_.-]"));
    static const QRegularExpression repeated(QStringLiteral("[_-]{2,}"));
    base.replace(inside, QStringLiteral("\\1-\\2")).replace(QLatin1Char('+'), QLatin1String("plus"));
    base.replace(other, QStringLiteral("-")).replace(repeated, QStringLiteral("-"));
    if (base == QLatin1String("tree"))
        base = QStringLiteral("unix-tree");
    return QStringLiteral("https://gitlab.archlinux.org/archlinux/packaging/packages/") + base + QStringLiteral("/-/");
}

// A version's tag, also as devtools names it.
QString archTag(QString version)
{
    version.replace(QLatin1Char(':'), QLatin1Char('-')).replace(QLatin1Char('~'), QLatin1Char('.'));
    return QString::fromLatin1(QUrl::toPercentEncoding(version));
}

void openTerminal(const QString &script)
{
    QStringList cmd = UpdatesWatcher::terminalCommand(script, installed("systemd-run"));
    const QString program = cmd.takeFirst();
    QProcess::startDetached(program, cmd);
}
}

UpdatesWatcher::UpdatesWatcher(QObject *parent)
: QObject(parent)
{
    m_timer.setInterval(30 * 60 * 1000);
    connect(&m_timer, &QTimer::timeout, this, &UpdatesWatcher::check);

    // Watch local pacman database for package changes (installs, upgrades, removals)
    auto *watcher = new QFileSystemWatcher(this);
    watcher->addPath(QStringLiteral("/var/lib/pacman/local"));
    // Only while the count is wanted: otherwise every install would run checkupdates for nothing.
    // An upgrade changes it once per package, so wait until it has been quiet for a few seconds.
    m_settle.setSingleShot(true);
    m_settle.setInterval(5000);
    connect(&m_settle, &QTimer::timeout, this, &UpdatesWatcher::check);
    connect(watcher, &QFileSystemWatcher::directoryChanged, this, [this] {
        if (enabled())
            m_settle.start();
    });

    connect(&m_proc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        const QByteArray out = m_proc.readAllStandardOutput();
        // Turned off while it ran.
        if (!enabled())
            return;
        const bool ok = status == QProcess::NormalExit;
        setOfficial(ok ? parse(code, out) : -1, ok && code == 0 ? withLinks(parseList(out)) : QVariantList());
        // The database changed while that run was going, so its answer may be out of date.
        if (m_again) {
            m_again = false;
            checkRepo();
        }
    });
    connect(&m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart && enabled())
            setOfficial(-1, {});
    });

    m_aurProc.setStandardInputFile(QProcess::nullDevice());
    connect(&m_aurProc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        const QByteArray out = m_aurProc.readAllStandardOutput();
        const QByteArray err = m_aurProc.readAllStandardError();
        if (!enabled())
            return;
        // Without a connection, the last list is more use than none.
        if (const auto list = status == QProcess::NormalExit ? parseAur(code, out, err) : std::nullopt)
            setAur(int(list->size()), withLinks(*list, aurHelper()));
        if (m_aurAgain) {
            m_aurAgain = false;
            checkAur();
        }
    });
}

void UpdatesWatcher::setEnabled(bool on)
{
    if (on == enabled())
        return;
    if (on) {
        m_timer.start();
        check();
    } else {
        m_timer.stop();
        m_settle.stop();
        m_again = false;
        m_aurAgain = false;
        setOfficial(-1, {});
        setAur(-1, {});
    }
    Q_EMIT enabledChanged();
}

void UpdatesWatcher::check()
{
    checkRepo();
    checkAur();
}

void UpdatesWatcher::checkRepo()
{
    if (m_proc.state() == QProcess::NotRunning)
        m_proc.start(QStringLiteral("checkupdates"), {});
    else
        m_again = true;
}

void UpdatesWatcher::checkAur()
{
    if (m_aurProc.state() != QProcess::NotRunning) {
        m_aurAgain = true;
        return;
    }
    const QString helper = aurHelper();
    if (helper.isEmpty())
        setAur(-1, {});
    else
        m_aurProc.start(helper, {QStringLiteral("-Qua"), QStringLiteral("--color"), QStringLiteral("never")});
}

// Even with the same count, the list may have changed.
void UpdatesWatcher::setOfficial(int count, const QVariantList &packages)
{
    m_count = count;
    m_packages = packages;
    Q_EMIT countChanged();
}

void UpdatesWatcher::setAur(int count, const QVariantList &packages)
{
    m_aurCount = count;
    m_aurPackages = packages;
    Q_EMIT aurChanged();
}

bool UpdatesWatcher::hasAurHelper() const
{
    return !aurHelper().isEmpty();
}

int UpdatesWatcher::parse(int exitCode, const QByteArray &out)
{
    if (exitCode == 2)
        return 0;
    if (exitCode != 0)
        return -1;
    return out.trimmed().isEmpty() ? 0 : out.trimmed().split('\n').size();
}

QVariantList UpdatesWatcher::parseList(const QByteArray &out)
{
    QVariantList list;
    for (const QByteArray &raw : out.split('\n')) {
        const QList<QByteArray> parts = raw.simplified().split(' ');
        // name old -> new, and maybe more
        if (parts.size() < 4 || parts.at(2) != "->")
            continue;
        list.append(QVariantMap{{QStringLiteral("name"), QString::fromUtf8(parts.at(0))},
                                {QStringLiteral("from"), QString::fromUtf8(parts.at(1))},
                                {QStringLiteral("to"), QString::fromUtf8(parts.at(3))}});
    }
    return list;
}

std::optional<QVariantList> UpdatesWatcher::parseAur(int exitCode, const QByteArray &out, const QByteArray &err)
{
    const QVariantList list = parseList(out);
    if (!list.isEmpty() || exitCode == 0 || (exitCode == 1 && err.trimmed().isEmpty()))
        return list;
    return std::nullopt;
}

QString UpdatesWatcher::versionCommit(const QStringList &commits, const QString &versions, const QString &version)
{
    // commit:.SRCINFO:	pkgver = 1.0
    static const QRegularExpression line(QStringLiteral("^([0-9a-f]{40}):\\.SRCINFO:\\s*(epoch|pkgver|pkgrel) = (.+?)\\s*$"), QRegularExpression::MultilineOption);
    QHash<QString, QHash<QString, QString>> parts;
    for (auto it = line.globalMatch(versions); it.hasNext();) {
        const QRegularExpressionMatch m = it.next();
        parts[m.captured(1)].insert(m.captured(2), m.captured(3));
    }
    QString found;
    for (const QString &commit : commits) {
        const QHash<QString, QString> p = parts.value(commit);
        const QString epoch = p.value(QStringLiteral("epoch"));
        if (version == (epoch.isEmpty() ? QString() : epoch + QLatin1Char(':')) + p.value(QStringLiteral("pkgver")) + QLatin1Char('-') + p.value(QStringLiteral("pkgrel")))
            found = commit;
    }
    return found;
}

QString UpdatesWatcher::aurLink(const QString &base, const QString &since)
{
    static const QRegularExpression commit(QStringLiteral("^[0-9a-f]{40}$"));
    const QString branch = QStringLiteral("/?h=") + QString::fromLatin1(QUrl::toPercentEncoding(base));
    const QString site = QStringLiteral("https://aur.archlinux.org/cgit/aur.git/");
    // Without id, it compares with the newest commit.
    return commit.match(since).hasMatch() ? site + QStringLiteral("diff") + branch + QStringLiteral("&id2=") + since
                                          : site + QStringLiteral("log") + branch;
}

QString UpdatesWatcher::aurSource(const QString &base)
{
    return QStringLiteral("https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=") + QString::fromLatin1(QUrl::toPercentEncoding(base));
}

QString UpdatesWatcher::officialLink(const QString &base, const QString &from, const QString &to)
{
    return archProject(base) + QStringLiteral("compare/") + archTag(from) + QStringLiteral("...") + archTag(to);
}

QString UpdatesWatcher::officialSource(const QString &base, const QString &to)
{
    return archProject(base) + QStringLiteral("raw/") + archTag(to) + QStringLiteral("/.SRCINFO");
}

namespace
{
// Clears sudo's earlier permission and gets a new one before anything else, then runs quiet, which
// asks nothing more. (As one command, sudo -k -v wouldn't keep the new one.) If any of them stops, it
// explains and offers to run ask, the same update with all its questions, the same way. The braces
// keep "!" for all of them. No $ in here: both Konsole and systemd-run would fill in variables.
QString quietScript(const QString &quiet, const QString &ask, const QString &advice)
{
    return QStringLiteral(R"(if ! { sudo -k && sudo -v && %1; }; then
    echo
    echo "The update stopped. No conflict was forced. %3"
    read -rp "Press Enter to run it again with questions, or close this window. " &&
        { sudo -k && sudo -v && %2 || read -rp "It stopped again. Press Enter to close this window. "; }
fi)").arg(quiet, ask, advice);
}
}

QString UpdatesWatcher::upgradeScript(const QString &helper)
{
    const QString ask = helper.isEmpty() ? QStringLiteral("sudo pacman -Syu") : helper + QStringLiteral(" -Syu --repo");
    // --sudoloop keeps sudo's permission from timing out.
    return quietScript(ask + (helper.isEmpty() ? QStringLiteral(" --noconfirm") : QStringLiteral(" --sudoloop --noconfirm")), ask,
                       QStringLiteral("Check the messages above and https://archlinux.org/news, and don't install anything else until a full update has worked."));
}

QString UpdatesWatcher::aurUpgradeScript(const QString &helper)
{
    const QString ask = helper + QStringLiteral(" -Sua");
    // No --sudoloop: build scripts can use sudo's permission while it lasts, so it isn't kept going.
    return quietScript(ask + QStringLiteral(" --noconfirm"), ask, QStringLiteral("Check the messages above."));
}

QStringList UpdatesWatcher::terminalCommand(const QString &script, bool systemd)
{
    // --separate: handed over to a Konsole that's already open, it would be part of that one's unit.
    const QStringList terminal{QStringLiteral("konsole"), QStringLiteral("--separate"), QStringLiteral("-e"),
                               QStringLiteral("bash"), QStringLiteral("-c"), script};
    if (!systemd)
        return terminal;
    return QStringList{QStringLiteral("systemd-run"), QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet")} + terminal;
}

void UpdatesWatcher::upgrade()
{
    openTerminal(upgradeScript(aurHelper()));
}

void UpdatesWatcher::upgradeAur()
{
    const QString helper = aurHelper();
    if (!helper.isEmpty())
        openTerminal(aurUpgradeScript(helper));
}
