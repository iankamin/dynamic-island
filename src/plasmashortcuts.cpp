#include "plasmashortcuts.h"

#include <KGlobalAccel>
#include <QAction>

void PlasmaShortcuts::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on && !m_registered) {
        m_registered = true;
        const auto add = [this](const char *name, const QString &text, void (PlasmaShortcuts::*signal)()) {
            auto *action = new QAction(text, this);
            action->setObjectName(QLatin1String(name));
            action->setProperty("componentName", QStringLiteral("plasmashell"));
            connect(action, &QAction::triggered, this, [this, signal] {
                if (m_enabled)
                    Q_EMIT (this->*signal)();
            });
            // No key of its own; one the user has set is kept.
            KGlobalAccel::self()->setGlobalShortcut(action, QKeySequence());
        };
        add("toggle do not disturb", QStringLiteral("Toggle do not disturb"), &PlasmaShortcuts::doNotDisturbToggled);
        add("clear history", QStringLiteral("Clear Notification History"), &PlasmaShortcuts::historyCleared);
    }
    Q_EMIT enabledChanged();
}
