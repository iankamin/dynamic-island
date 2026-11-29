#include "islandupdater.h"
#include "islandversion.h"

#include <QFileInfo>
#include <QStandardPaths>

IslandUpdater::IslandUpdater(QObject *parent)
    : IslandUpdater(QStringLiteral(ISLAND_SOURCE_DIR), QStringLiteral(ISLAND_SOURCE_DIR "/data/update.sh"), QStringLiteral(ISLAND_COMMIT), parent)
{
}

IslandUpdater::IslandUpdater(const QString &source, const QString &script, const QString &commit, QObject *parent)
    : QObject(parent)
    , m_source(source)
    , m_script(script)
    , m_commit(commit)
{
    m_proc.setStandardErrorFile(QProcess::nullDevice());
    connect(&m_proc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        QStringList lines = QString::fromUtf8(m_proc.readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
        if (status != QProcess::NormalExit || code != 0 || lines.isEmpty()) {
            setState(QStringLiteral("failed"));
            return;
        }
        const QString first = lines.takeFirst();
        m_blocked = first == QLatin1String("ok") ? QString() : first;
        m_changes = lines;
        setState(m_changes.isEmpty() ? QStringLiteral("current") : QStringLiteral("available"));
    });
    connect(&m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart)
            setState(QStringLiteral("failed"));
    });
}

bool IslandUpdater::supported() const
{
    // .git is a file, not a folder, in a worktree.
    return !m_commit.isEmpty() && QFileInfo::exists(m_source + QStringLiteral("/.git")) && QFileInfo::exists(m_script)
        && !QStandardPaths::findExecutable(QStringLiteral("git")).isEmpty();
}

void IslandUpdater::setState(const QString &state)
{
    m_state = state;
    Q_EMIT changed();
}

void IslandUpdater::check()
{
    if (!supported() || m_proc.state() != QProcess::NotRunning)
        return;
    m_changes.clear();
    m_blocked.clear();
    setState(QStringLiteral("checking"));
    m_proc.start(QStringLiteral("bash"), {m_script, QStringLiteral("check"), m_source, m_commit});
}

QStringList IslandUpdater::updateCommand(const QString &script, const QString &source, const QString &build, const QString &binary)
{
    // --hold keeps the window open to read the result.
    return {QStringLiteral("systemd-run"), QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet"),
            QStringLiteral("konsole"), QStringLiteral("--hold"), QStringLiteral("-e"),
            QStringLiteral("bash"), script, QStringLiteral("apply"), source, build, binary};
}

void IslandUpdater::update()
{
    if (m_state != QLatin1String("available") || !m_blocked.isEmpty())
        return;
    QStringList cmd = updateCommand(m_script, m_source, QStringLiteral(ISLAND_BUILD_DIR), QStringLiteral(ISLAND_BINARY));
    const QString program = cmd.takeFirst();
    setState(QProcess::startDetached(program, cmd) ? QStringLiteral("updating") : QStringLiteral("failed"));
}
