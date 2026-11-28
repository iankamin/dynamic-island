#include "networkpopup.h"

#include <QDBusConnection>

NetworkPopup::NetworkPopup(QObject *parent)
    : NetworkPopup(QStringLiteral("plasmawindowed"), {QStringLiteral("org.kde.plasma.networkmanagement")}, parent)
{
    // Without it, Plasma's network settings do.
    connect(&m_process, &QProcess::errorOccurred, this, [](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_networkmanagement")});
    });
}

NetworkPopup::NetworkPopup(const QString &program, const QStringList &args, QObject *parent)
    : QObject(parent)
{
    m_process.setProgram(program);
    m_process.setArguments(args);
    // Its own chatter stays out of the island's log.
    m_process.setStandardOutputFile(QProcess::nullDevice());
    m_process.setStandardErrorFile(QProcess::nullDevice());
    QDBusConnection::sessionBus().registerObject(QStringLiteral("/NetworkPopup"), this, QDBusConnection::ExportScriptableSlots);
}

NetworkPopup::~NetworkPopup()
{
    m_process.disconnect(this);
    if (m_process.state() != QProcess::NotRunning) {
        m_process.terminate();
        m_process.waitForFinished(1000);
    }
}

void NetworkPopup::toggle()
{
    if (m_process.state() == QProcess::NotRunning)
        m_process.start();
    else
        m_process.terminate();
}

bool NetworkPopup::owns(int pid) const
{
    return pid > 0 && m_process.state() != QProcess::NotRunning && m_process.processId() == pid;
}
