#pragma once

#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <qqmlintegration.h>

// Documents being printed: the user's jobs in CUPS that aren't done, asked for every second while
// there are any (and every few seconds otherwise), away from the main thread. Each one can be held,
// released or cancelled; when one is done, finished() says how it ended.
class PrintJobs : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Asks only while on.
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // [{id, title, printer, state ("pending", "held", "processing" or "stopped"), sheets, pages}],
    // oldest first; sheets and pages are -1 when CUPS doesn't say.
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY jobsChanged)

public:
    explicit PrintJobs(QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QVariantList jobs() const { return m_jobs; }

    // "hold", "release" or "cancel", by job id.
    Q_INVOKABLE void control(int id, const QString &action);

    // IPP's job-state as a word.
    static QString stateName(int ippState);
    // Whether a job in that state is done, and whether it ended well.
    static bool isDone(int ippState);
    static bool endedWell(int ippState);

Q_SIGNALS:
    void enabledChanged();
    void jobsChanged();
    // A job that was going on is done: ok when it printed, not when it was stopped or failed.
    void finished(int id, const QString &title, const QString &printer, bool ok, bool cancelled);

private:
    void poll();
    void take(const QVariantList &jobs);

    bool m_enabled = false;
    bool m_asking = false;
    QVariantList m_jobs;
    // The jobs seen going on, by id, with what's needed to say how each ended.
    QHash<int, QVariantMap> m_seen;
    // Those the user cancelled here: no alert for them.
    QSet<int> m_cancelled;
    QTimer m_timer;
};
