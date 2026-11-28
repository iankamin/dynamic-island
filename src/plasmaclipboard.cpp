#include "plasmaclipboard.h"

#include <KSystemClipboard>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QImageReader>
#include <QMimeData>
#include <QRegularExpression>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QSqlRecord>
#include <QStandardPaths>
#include <QUrl>

namespace
{
// A copy touches several files; they're read once they have settled.
constexpr int kSettleMs = 200;
const QString kDriver = QStringLiteral("QSQLITE");

// Opens the database read-only for as long as use() takes.
template<typename Use>
void withDatabase(const QString &path, Use use)
{
    static int serial = 0;
    const QString name = QStringLiteral("plasma-clipboard-%1").arg(++serial);
    {
        QSqlDatabase db = QSqlDatabase::addDatabase(kDriver, name);
        db.setDatabaseName(path);
        db.setConnectOptions(QStringLiteral("QSQLITE_OPEN_READONLY;QSQLITE_BUSY_TIMEOUT=200"));
        if (db.open())
            use(db);
        db.close();
    }
    QSqlDatabase::removeDatabase(name);
}
}

PlasmaClipboard::PlasmaClipboard(QObject *parent)
    : PlasmaClipboard(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/klipper"), parent)
{
}

PlasmaClipboard::PlasmaClipboard(const QString &directory, QObject *parent)
    : QObject(parent)
    , m_dir(directory)
{
    m_available = QSqlDatabase::isDriverAvailable(kDriver) && QFile::exists(databasePath());
    m_settle.setSingleShot(true);
    m_settle.setInterval(kSettleMs);
    connect(&m_settle, &QTimer::timeout, this, &PlasmaClipboard::refresh);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_settle.start(); });
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] { m_settle.start(); });
}

QString PlasmaClipboard::databasePath() const
{
    return m_dir + QStringLiteral("/history3.sqlite");
}

QString PlasmaClipboard::dataFile(const QString &id, const QString &dataId) const
{
    // Both are hashes. Anything else could point outside Plasma's folder.
    static const QRegularExpression hash(QStringLiteral("\\A[0-9A-Fa-f]{1,128}\\z"));
    if (!hash.match(id).hasMatch() || !hash.match(dataId).hasMatch())
        return {};
    const QString path = m_dir + QStringLiteral("/data/") + id + QLatin1Char('/') + dataId;
    return QFileInfo(path).isFile() ? path : QString();
}

void PlasmaClipboard::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (!on && !m_watcher.files().isEmpty())
        m_watcher.removePaths(m_watcher.files());
    if (!on && !m_watcher.directories().isEmpty())
        m_watcher.removePaths(m_watcher.directories());
    Q_EMIT changed();
    refresh();
}

void PlasmaClipboard::refresh()
{
    const bool available = QSqlDatabase::isDriverAvailable(kDriver) && QFile::exists(databasePath());
    if (available != m_available) {
        m_available = available;
        Q_EMIT changed();
    }
    if (m_enabled)
        watch();
    if (!active()) {
        m_settle.stop();
        m_stamp.clear();
        setItems({});
        return;
    }
    const QString now = stamp();
    if (now == m_stamp)
        return;
    std::optional<QVariantList> items;
    withDatabase(databasePath(), [&](const QSqlDatabase &db) { items = readItems(db); });
    // Busy, or not a layout this knows: what's showing stays, and the next change tries again.
    if (!items)
        return;
    m_stamp = now;
    setItems(*items);
}

void PlasmaClipboard::watch()
{
    // Changes land in the -wal file first. It and the folder come and go, so they're added again each time.
    QStringList paths;
    if (QFileInfo(m_dir).isDir())
        paths << m_dir << databasePath() << databasePath() + QStringLiteral("-wal");
    else
        paths << QFileInfo(m_dir).path();
    const QStringList watched = m_watcher.files() + m_watcher.directories();
    for (const QString &path : std::as_const(paths))
        if (!watched.contains(path) && QFile::exists(path))
            m_watcher.addPath(path);
}

QString PlasmaClipboard::stamp() const
{
    QString out;
    for (const QString &path : {databasePath(), databasePath() + QStringLiteral("-wal")}) {
        const QFileInfo info(path);
        // An empty -wal file is the same as none.
        if (info.exists() && info.size() > 0)
            out += QString::number(info.size()) + QLatin1Char('@') + QString::number(info.lastModified().toMSecsSinceEpoch());
        out += QLatin1Char('|');
    }
    return out;
}

void PlasmaClipboard::setItems(const QVariantList &items)
{
    if (items == m_items)
        return;
    m_items = items;
    Q_EMIT itemsChanged();
}

std::optional<QVariantList> PlasmaClipboard::readItems(const QSqlDatabase &db) const
{
    QHash<QString, QString> images;
    QSqlQuery formats(db);
    formats.setForwardOnly(true);
    // PNG comes last, so it's the one kept.
    if (!formats.exec(QStringLiteral("SELECT uuid, data_uuid FROM aux WHERE mimetype LIKE 'image/%' ORDER BY mimetype = 'image/png'")))
        return std::nullopt;
    while (formats.next()) {
        const QString file = dataFile(formats.value(0).toString(), formats.value(1).toString());
        if (!file.isEmpty())
            images.insert(formats.value(0).toString(), file);
    }

    QSqlQuery rows(db);
    rows.setForwardOnly(true);
    if (!rows.exec(QStringLiteral("SELECT * FROM main ORDER BY COALESCE(last_used_time, added_time) DESC LIMIT %1").arg(kMaxItems)))
        return std::nullopt;
    const QSqlRecord columns = rows.record();
    const int id = columns.indexOf(QStringLiteral("uuid"));
    const int added = columns.indexOf(QStringLiteral("added_time"));
    const int used = columns.indexOf(QStringLiteral("last_used_time"));
    const int types = columns.indexOf(QStringLiteral("mimetypes"));
    const int content = columns.indexOf(QStringLiteral("text"));
    // Older versions of Plasma can't pin items.
    const int starred = columns.indexOf(QStringLiteral("starred"));
    if (id < 0 || added < 0 || used < 0 || types < 0 || content < 0)
        return std::nullopt;

    static const QRegularExpression link(QStringLiteral("^https?://\\S+$"));
    QVariantList out;
    while (rows.next()) {
        const QString uuid = rows.value(id).toString();
        const QString text = rows.value(content).toString().trimmed();
        const QString image = images.value(uuid);
        const double time = rows.value(used).isNull() ? rows.value(added).toDouble() : rows.value(used).toDouble();
        QVariantMap item{
            {QStringLiteral("id"), uuid},
            {QStringLiteral("pinned"), starred >= 0 && rows.value(starred).toBool()},
            {QStringLiteral("time"), qint64(time * 1000)},
        };
        if (!image.isEmpty() && (text.isEmpty() || !rows.value(types).toString().contains(QLatin1String("text/plain")))) {
            // Only the header is read for the size.
            const QSize size = QImageReader(image).size();
            item.insert(QStringLiteral("kind"), QStringLiteral("image"));
            item.insert(QStringLiteral("image"), QUrl::fromLocalFile(image).toString());
            item.insert(QStringLiteral("width"), qMax(0, size.width()));
            item.insert(QStringLiteral("height"), qMax(0, size.height()));
        } else if (!text.isEmpty()) {
            item.insert(QStringLiteral("kind"), link.match(text).hasMatch() ? QStringLiteral("link") : QStringLiteral("text"));
            item.insert(QStringLiteral("text"), text);
        } else {
            continue;
        }
        out.append(item);
    }
    return out;
}

QMimeData *PlasmaClipboard::mimeFor(const QString &id) const
{
    bool found = false;
    QString text;
    QList<std::pair<QString, QString>> formats;
    withDatabase(databasePath(), [&](const QSqlDatabase &db) {
        QSqlQuery row(db);
        row.prepare(QStringLiteral("SELECT text FROM main WHERE uuid = ?"));
        row.addBindValue(id);
        if (!row.exec() || !row.next())
            return;
        found = true;
        text = row.value(0).toString();
        QSqlQuery aux(db);
        aux.prepare(QStringLiteral("SELECT mimetype, data_uuid FROM aux WHERE uuid = ?"));
        aux.addBindValue(id);
        if (!aux.exec())
            return;
        while (aux.next())
            formats.append({aux.value(0).toString(), dataFile(id, aux.value(1).toString())});
    });
    if (!found)
        return nullptr;

    auto *mime = new QMimeData;
    for (const auto &[type, path] : std::as_const(formats)) {
        QFile file(path);
        if (!path.isEmpty() && file.open(QIODevice::ReadOnly))
            mime->setData(type, file.readAll());
    }
    if (!mime->hasText() && !text.isEmpty() && !mime->hasFormat(QStringLiteral("image/png")))
        mime->setText(text);
    if (mime->formats().isEmpty()) {
        delete mime;
        return nullptr;
    }
    return mime;
}

void PlasmaClipboard::copy(const QString &id)
{
    if (!active())
        return;
    if (QMimeData *mime = mimeFor(id))
        KSystemClipboard::instance()->setMimeData(mime, QClipboard::Clipboard);
}

void PlasmaClipboard::openPopup()
{
    // Plasma offers no call for this, only its shortcut action, which works even with no key set.
    auto msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"), QStringLiteral("/component/plasmashell"),
                                              QStringLiteral("org.kde.kglobalaccel.Component"), QStringLiteral("invokeShortcut"));
    msg << QStringLiteral("show-on-mouse-pos");
    msg.setAutoStartService(false);
    QDBusConnection::sessionBus().asyncCall(msg);
}
