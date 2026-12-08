#pragma once

#include <QObject>
#include <QStringList>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <functional>
#include <qqmlintegration.h>

// KDE's current Activity, and every Activity's name, for the idle pill.
class ActivityWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // {id, name, icon}; empty while off or unknown. icon is "" when the Activity has none.
    Q_PROPERTY(QVariantMap activity READ activity NOTIFY activityChanged)
    // Every Activity's name, running or not, sorted; empty while off. The island keeps room for the longest.
    Q_PROPERTY(QStringList names READ names NOTIFY namesChanged)

public:
    explicit ActivityWatcher(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QVariantMap activity() const { return m_activity; }
    QStringList names() const { return m_names; }
    // Plasma's Activity switcher, as its own shortcut (Meta+Q) opens it; closes it if it's open.
    Q_INVOKABLE void openSwitcher();

Q_SIGNALS:
    void enabledChanged();
    void activityChanged();
    void namesChanged();

private Q_SLOTS:
    void refresh();
    void load(const QString &id);
    void loadNames();

private:
    void ask(const QString &method, const QVariantList &args, std::function<void(const QString &)> done);
    void set(const QVariantMap &activity);
    void setNames(const QStringList &names);

    bool m_enabled = false;
    // Goes up with each new question, so late answers about an Activity since left are dropped.
    int m_serial = 0;
    QVariantMap m_activity;
    // The same as m_serial, for the names.
    int m_namesSerial = 0;
    QStringList m_names;
};
