#pragma once

#include <QDBusContext>
#include <QObject>
#include <QVariantMap>
#include <optional>
#include <qqmlintegration.h>

class QDBusServiceWatcher;

// The island's side of its helper widget (plasma/helper), which does what can only be done from
// inside Plasma. So far that's pausing and cancelling jobs, such as file copies: Plasma's taskbar
// holds the job service, so only a widget can reach them.
class PlasmaHelper : public QObject, protected QDBusContext
{
    Q_OBJECT
    QML_ELEMENT
    Q_CLASSINFO("D-Bus Interface", "io.github.alnyz.DynamicIsland.PlasmaHelper")

    // The widget is there and speaks this version's protocol.
    Q_PROPERTY(bool connected READ connected NOTIFY changed)
    // {id: {canPause, canCancel, paused}} for the jobs it can reach. The id is the number its
    // D-Bus path ends in (JobView_3 is "3").
    Q_PROPERTY(QVariantMap jobs READ jobs NOTIFY changed)

public:
    static constexpr int Protocol = 1;

    explicit PlasmaHelper(QObject *parent = nullptr);
    ~PlasmaHelper() override;

    // Its message as jobs(), or nothing if it isn't one, or is for another protocol.
    static std::optional<QVariantMap> parse(const QString &json);

    bool connected() const { return !m_sender.isEmpty(); }
    QVariantMap jobs() const { return m_jobs; }

    // action: "pause", "resume" or "cancel".
    Q_INVOKABLE void control(const QString &id, const QString &action);

public Q_SLOTS:
    Q_SCRIPTABLE void update(const QString &json);

Q_SIGNALS:
    void changed();
    Q_SCRIPTABLE void jobAction(const QString &id, const QString &action);
    // The island can take messages now; the widget sends everything again.
    Q_SCRIPTABLE void ready();

private:
    void forget();

    QDBusServiceWatcher *m_watcher;
    QString m_sender;
    QVariantMap m_jobs;
};
