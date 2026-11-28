#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <functional>
#include <qqmlintegration.h>

// KDE's current Activity, for the idle pill.
class ActivityWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // {id, name, icon}; empty while off or unknown. icon is "" when the Activity has none.
    Q_PROPERTY(QVariantMap activity READ activity NOTIFY activityChanged)

public:
    explicit ActivityWatcher(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QVariantMap activity() const { return m_activity; }
    // Plasma's Activity switcher, as its own shortcut (Meta+Q) opens it; closes it if it's open.
    Q_INVOKABLE void openSwitcher();

Q_SIGNALS:
    void enabledChanged();
    void activityChanged();

private Q_SLOTS:
    void refresh();
    void load(const QString &id);

private:
    void ask(const QString &method, const QVariantList &args, std::function<void(const QString &)> done);
    void set(const QVariantMap &activity);

    bool m_enabled = false;
    // Goes up with each new question, so late answers about an Activity since left are dropped.
    int m_serial = 0;
    QVariantMap m_activity;
};
