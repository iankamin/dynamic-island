#include "plasmahelper.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusServiceWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

namespace
{
const QString kPath = QStringLiteral("/PlasmaHelper");
}

PlasmaHelper::PlasmaHelper(QObject *parent)
    : QObject(parent)
    , m_watcher(new QDBusServiceWatcher(this))
{
    m_watcher->setConnection(QDBusConnection::sessionBus());
    m_watcher->setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(m_watcher, &QDBusServiceWatcher::serviceUnregistered, this, &PlasmaHelper::forget);
    // The service name itself is FullScreenWatcher's.
    QDBusConnection::sessionBus().registerObject(kPath, this, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals);
    QMetaObject::invokeMethod(this, &PlasmaHelper::ready, Qt::QueuedConnection);
}

PlasmaHelper::~PlasmaHelper()
{
    QDBusConnection::sessionBus().unregisterObject(kPath);
}

std::optional<QVariantMap> PlasmaHelper::parse(const QString &json)
{
    const QJsonObject message = QJsonDocument::fromJson(json.toUtf8()).object();
    if (message.value(QLatin1String("protocol")).toInt() != Protocol || !message.value(QLatin1String("jobs")).isArray())
        return std::nullopt;
    QVariantMap jobs;
    for (const QJsonValue &value : message.value(QLatin1String("jobs")).toArray()) {
        const QJsonObject job = value.toObject();
        const QString id = job.value(QLatin1String("id")).toString();
        if (!id.isEmpty())
            jobs.insert(id, QVariantMap{{QStringLiteral("canPause"), job.value(QLatin1String("canPause")).toBool()},
                                        {QStringLiteral("canCancel"), job.value(QLatin1String("canCancel")).toBool()},
                                        {QStringLiteral("paused"), job.value(QLatin1String("paused")).toBool()}});
    }
    return jobs;
}

void PlasmaHelper::update(const QString &json)
{
    const auto jobs = parse(json);
    const QString sender = jobs ? (calledFromDBus() ? message().service() : QStringLiteral("test")) : QString();
    if (sender != m_sender) {
        if (!m_sender.isEmpty())
            m_watcher->removeWatchedService(m_sender);
        if (!sender.isEmpty())
            m_watcher->addWatchedService(sender);
        m_sender = sender;
    }
    m_jobs = jobs.value_or(QVariantMap());
    Q_EMIT changed();
}

void PlasmaHelper::forget()
{
    update(QString());
}

void PlasmaHelper::control(const QString &id, const QString &action)
{
    const QVariantMap job = m_jobs.value(id).toMap();
    const bool allowed = action == QLatin1String("cancel") ? job.value(QStringLiteral("canCancel")).toBool()
        : action == QLatin1String("pause") || action == QLatin1String("resume") ? job.value(QStringLiteral("canPause")).toBool()
                                                                                : false;
    if (allowed)
        Q_EMIT jobAction(id, action);
}
