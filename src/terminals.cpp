#include "terminals.h"

#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>

namespace
{
struct Terminal {
    QString key;
    QString label;
    // What goes between the terminal and the program it runs.
    QStringList options;
};

// In the order they're tried. xdg-terminal-exec opens the one chosen for the whole desktop.
const QList<Terminal> &terminals()
{
    static const QString e = QStringLiteral("-e");
    static const QList<Terminal> list{
        {QStringLiteral("xdg-terminal-exec"), QStringLiteral("System default"), {}},
        // --separate: handed over to a Konsole that's already open, it would be part of that one's unit.
        {QStringLiteral("konsole"), QStringLiteral("Konsole"), {QStringLiteral("--separate"), e}},
        {QStringLiteral("alacritty"), QStringLiteral("Alacritty"), {e}},
        {QStringLiteral("kitty"), QStringLiteral("kitty"), {}},
        {QStringLiteral("foot"), QStringLiteral("foot"), {}},
        {QStringLiteral("ghostty"), QStringLiteral("Ghostty"), {e}},
        {QStringLiteral("wezterm"), QStringLiteral("WezTerm"), {QStringLiteral("start"), QStringLiteral("--always-new-process"), QStringLiteral("--")}},
        {QStringLiteral("gnome-terminal"), QStringLiteral("GNOME Terminal"), {QStringLiteral("--")}},
        {QStringLiteral("xterm"), QStringLiteral("XTerm"), {e}},
    };
    return list;
}

// As one word for a shell, whatever is in it.
QString quoted(QString word)
{
    return QLatin1Char('\'') + word.replace(QLatin1Char('\''), QLatin1String("'\\''")) + QLatin1Char('\'');
}
}

Terminals::Terminals(QObject *parent)
    : QObject(parent)
    , m_installed(installedIn())
{
}

void Terminals::refresh()
{
    const QVariantList now = installedIn();
    if (now == m_installed)
        return;
    m_installed = now;
    Q_EMIT changed();
}

QVariantList Terminals::installedIn(const QStringList &folders)
{
    QVariantList list;
    for (const Terminal &t : terminals()) {
        if (!QStandardPaths::findExecutable(t.key, folders).isEmpty())
            list.append(QVariantMap{{QStringLiteral("key"), t.key}, {QStringLiteral("label"), t.label}});
    }
    return list;
}

QString Terminals::find(const QString &chosen, const QStringList &folders)
{
    QString first;
    for (const Terminal &t : terminals()) {
        const QString path = QStandardPaths::findExecutable(t.key, folders);
        if (path.isEmpty())
            continue;
        if (t.key == chosen)
            return path;
        if (first.isEmpty())
            first = path;
    }
    return first;
}

QStringList Terminals::command(const QString &terminal, const QStringList &program)
{
    const QString key = QFileInfo(terminal).fileName();
    for (const Terminal &t : terminals()) {
        if (t.key == key)
            return QStringList{terminal} + t.options + program;
    }
    return {};
}

QStringList Terminals::inUnit(const QStringList &command)
{
    if (command.isEmpty())
        return {};
    // Closing the terminal stops its unit, which would kill what's still running after a while.
    // Switching who hosts notifications ignores being closed, as it has to finish.
    return QStringList{QStringLiteral("systemd-run"), QStringLiteral("--user"), QStringLiteral("--collect"), QStringLiteral("--quiet"),
                       QStringLiteral("--property=TimeoutStopSec=infinity")} + command;
}

QStringList Terminals::thenWait(const QStringList &program)
{
    QStringList words;
    for (const QString &word : program)
        words.append(quoted(word));
    // No $ in here: both Konsole and systemd-run would fill in variables.
    return {QStringLiteral("bash"), QStringLiteral("-c"),
            words.join(QLatin1Char(' ')) + QStringLiteral("; echo; read -rp 'Press Enter to close this window. '")};
}

bool Terminals::start(QStringList command)
{
    if (command.isEmpty())
        return false;
    const QString program = command.takeFirst();
    return QProcess::startDetached(program, command);
}
