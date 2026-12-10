#include "printjobs.h"

#include <QFutureWatcher>
#include <QtConcurrent/QtConcurrentRun>

#include <cups/cups.h>
#include <cups/ipp.h>

namespace
{
// The user's jobs that aren't done, from CUPS, with the pages printed so far where it says.
QVariantList askCups()
{
    QVariantList out;
    ipp_t *request = ippNewRequest(IPP_OP_GET_JOBS);
    ippAddString(request, IPP_TAG_OPERATION, IPP_TAG_URI, "printer-uri", nullptr, "ipp://localhost/");
    ippAddString(request, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser());
    ippAddBoolean(request, IPP_TAG_OPERATION, "my-jobs", 1);
    ippAddString(request, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "which-jobs", nullptr, "not-completed");
    static const char *const wanted[] = {"job-id", "job-name", "job-printer-uri", "job-state", "job-media-sheets-completed",
                                         "job-impressions-completed", "job-impressions", "time-at-creation"};
    ippAddStrings(request, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "requested-attributes", sizeof(wanted) / sizeof(wanted[0]), nullptr, wanted);
    ipp_t *response = cupsDoRequest(CUPS_HTTP_DEFAULT, request, "/");
    if (!response)
        return out;
    QVariantMap job;
    auto flush = [&] {
        if (job.contains(QStringLiteral("id")))
            out.append(job);
        job.clear();
    };
    for (ipp_attribute_t *a = ippFirstAttribute(response); a; a = ippNextAttribute(response)) {
        const char *name = ippGetName(a);
        if (!name) {
            // Between two jobs.
            flush();
            continue;
        }
        const QString key = QString::fromUtf8(name);
        if (key == QLatin1String("job-id"))
            job.insert(QStringLiteral("id"), ippGetInteger(a, 0));
        else if (key == QLatin1String("job-name"))
            job.insert(QStringLiteral("title"), QString::fromUtf8(ippGetString(a, 0, nullptr)));
        else if (key == QLatin1String("job-printer-uri"))
            job.insert(QStringLiteral("printer"), QString::fromUtf8(ippGetString(a, 0, nullptr)).section(QLatin1Char('/'), -1));
        else if (key == QLatin1String("job-state"))
            job.insert(QStringLiteral("ippState"), ippGetInteger(a, 0));
        else if (key == QLatin1String("job-media-sheets-completed"))
            job.insert(QStringLiteral("sheets"), ippGetInteger(a, 0));
        else if (key == QLatin1String("job-impressions-completed"))
            job.insert(QStringLiteral("done"), ippGetInteger(a, 0));
        else if (key == QLatin1String("job-impressions"))
            job.insert(QStringLiteral("pages"), ippGetInteger(a, 0));
        else if (key == QLatin1String("time-at-creation"))
            job.insert(QStringLiteral("created"), ippGetInteger(a, 0));
    }
    flush();
    ippDelete(response);
    return out;
}

// How a job that's no longer listed ended, or -1 if that can't be told.
int finalState(int id)
{
    ipp_t *request = ippNewRequest(IPP_OP_GET_JOB_ATTRIBUTES);
    ippAddString(request, IPP_TAG_OPERATION, IPP_TAG_URI, "printer-uri", nullptr, "ipp://localhost/");
    ippAddInteger(request, IPP_TAG_OPERATION, IPP_TAG_INTEGER, "job-id", id);
    ippAddString(request, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser());
    ippAddString(request, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "requested-attributes", nullptr, "job-state");
    ipp_t *response = cupsDoRequest(CUPS_HTTP_DEFAULT, request, "/");
    if (!response)
        return -1;
    ipp_attribute_t *state = ippFindAttribute(response, "job-state", IPP_TAG_ENUM);
    const int out = state ? ippGetInteger(state, 0) : -1;
    ippDelete(response);
    return out;
}

bool jobRequest(ipp_op_t op, int id)
{
    ipp_t *request = ippNewRequest(op);
    ippAddString(request, IPP_TAG_OPERATION, IPP_TAG_URI, "printer-uri", nullptr, "ipp://localhost/");
    ippAddInteger(request, IPP_TAG_OPERATION, IPP_TAG_INTEGER, "job-id", id);
    ippAddString(request, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser());
    ippDelete(cupsDoRequest(CUPS_HTTP_DEFAULT, request, "/jobs/"));
    return cupsLastError() <= IPP_STATUS_OK_CONFLICTING;
}
}

PrintJobs::PrintJobs(QObject *parent)
    : QObject(parent)
{
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &PrintJobs::poll);
}

void PrintJobs::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    Q_EMIT enabledChanged();
    if (on) {
        poll();
    } else {
        m_timer.stop();
        m_seen.clear();
        if (!m_jobs.isEmpty()) {
            m_jobs.clear();
            Q_EMIT jobsChanged();
        }
    }
}

QString PrintJobs::stateName(int ippState)
{
    switch (ippState) {
    case IPP_JSTATE_PENDING: return QStringLiteral("pending");
    case IPP_JSTATE_HELD: return QStringLiteral("held");
    case IPP_JSTATE_PROCESSING: return QStringLiteral("processing");
    case IPP_JSTATE_STOPPED: return QStringLiteral("stopped");
    case IPP_JSTATE_CANCELED: return QStringLiteral("canceled");
    case IPP_JSTATE_ABORTED: return QStringLiteral("aborted");
    case IPP_JSTATE_COMPLETED: return QStringLiteral("completed");
    }
    return QString();
}

bool PrintJobs::isDone(int ippState)
{
    return ippState >= IPP_JSTATE_CANCELED;
}

bool PrintJobs::endedWell(int ippState)
{
    return ippState == IPP_JSTATE_COMPLETED;
}

void PrintJobs::poll()
{
    if (!m_enabled || m_asking)
        return;
    m_asking = true;
    // CUPS answers from a socket; a slow or missing cupsd mustn't hold up the island.
    auto *watcher = new QFutureWatcher<QVariantList>(this);
    connect(watcher, &QFutureWatcher<QVariantList>::finished, this, [this, watcher] {
        watcher->deleteLater();
        m_asking = false;
        if (m_enabled)
            take(watcher->result());
    });
    watcher->setFuture(QtConcurrent::run(askCups));
}

void PrintJobs::take(const QVariantList &asked)
{
    QVariantList jobs;
    QSet<int> going;
    for (const QVariant &v : asked) {
        QVariantMap j = v.toMap();
        const int state = j.value(QStringLiteral("ippState")).toInt();
        if (isDone(state))
            continue;
        const int id = j.value(QStringLiteral("id")).toInt();
        j.insert(QStringLiteral("state"), stateName(state));
        if (!j.contains(QStringLiteral("sheets")))
            j.insert(QStringLiteral("sheets"), j.value(QStringLiteral("done"), -1));
        if (!j.contains(QStringLiteral("pages")))
            j.insert(QStringLiteral("pages"), -1);
        jobs.append(j);
        going.insert(id);
        m_seen.insert(id, j);
    }
    std::sort(jobs.begin(), jobs.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("created")).toInt() < b.toMap().value(QStringLiteral("created")).toInt();
    });
    if (jobs != m_jobs) {
        m_jobs = jobs;
        Q_EMIT jobsChanged();
    }
    // Those no longer going on: how they ended.
    for (auto it = m_seen.begin(); it != m_seen.end();) {
        if (going.contains(it.key())) {
            ++it;
            continue;
        }
        const int id = it.key();
        const QVariantMap job = it.value();
        it = m_seen.erase(it);
        const bool cancelled = m_cancelled.remove(id);
        auto *watcher = new QFutureWatcher<int>(this);
        connect(watcher, &QFutureWatcher<int>::finished, this, [this, watcher, id, job, cancelled] {
            watcher->deleteLater();
            const int state = watcher->result();
            Q_EMIT finished(id, job.value(QStringLiteral("title")).toString(), job.value(QStringLiteral("printer")).toString(),
                            state < 0 || endedWell(state), cancelled || state == IPP_JSTATE_CANCELED);
        });
        watcher->setFuture(QtConcurrent::run(finalState, id));
    }
    m_timer.start(m_jobs.isEmpty() ? 5000 : 1000);
}

void PrintJobs::control(int id, const QString &action)
{
    ipp_op_t op;
    if (action == QLatin1String("hold") || action == QLatin1String("pause"))
        op = IPP_OP_HOLD_JOB;
    else if (action == QLatin1String("release") || action == QLatin1String("resume"))
        op = IPP_OP_RELEASE_JOB;
    else if (action == QLatin1String("cancel"))
        op = IPP_OP_CANCEL_JOB;
    else
        return;
    if (op == IPP_OP_CANCEL_JOB)
        m_cancelled.insert(id);
    auto *watcher = new QFutureWatcher<bool>(this);
    connect(watcher, &QFutureWatcher<bool>::finished, this, [this, watcher] {
        watcher->deleteLater();
        // Show the change straight away.
        m_timer.stop();
        poll();
    });
    watcher->setFuture(QtConcurrent::run(jobRequest, op, id));
}
