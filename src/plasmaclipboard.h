#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <optional>
#include <qqmlintegration.h>

class QMimeData;
class QSqlDatabase;

// Plasma's own clipboard history, read from where Plasma keeps it, so the island needs no second
// copy. It's only ever read: Plasma works from a list in memory, so a change made to its files
// behind its back would be lost or clash. Items look like ClipboardHistory's.
class PlasmaClipboard : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed)
    // Plasma keeps a history on this computer.
    Q_PROPERTY(bool available READ available NOTIFY changed)
    // Switched on, and there to be used.
    Q_PROPERTY(bool active READ active NOTIFY changed)
    Q_PROPERTY(bool readOnly READ readOnly CONSTANT)
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)

public:
    explicit PlasmaClipboard(QObject *parent = nullptr);
    explicit PlasmaClipboard(const QString &directory, QObject *parent = nullptr);

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    bool available() const { return m_available; }
    bool active() const { return m_enabled && m_available; }
    bool readOnly() const { return true; }
    QVariantList items() const { return m_items; }

    // Reads the history again if it has changed.
    Q_INVOKABLE void refresh();
    // Puts an item on the clipboard, which moves it to the top of Plasma's history.
    Q_INVOKABLE void copy(const QString &id);
    // Plasma's own clipboard popup, where items can be pinned, edited and deleted.
    Q_INVOKABLE void openPopup();

    // Everything Plasma saved for an item (text, HTML, files, an image); the caller owns it. Null if it's gone.
    QMimeData *mimeFor(const QString &id) const;

    static constexpr int kMaxItems = 300;

Q_SIGNALS:
    void changed();
    void itemsChanged();

private:
    QString databasePath() const;
    // The file holding one format of an item, or "" if there's none.
    QString dataFile(const QString &id, const QString &dataId) const;
    // Changes when the history does. Without it, opening the database could count as a change itself.
    QString stamp() const;
    void watch();
    void setItems(const QVariantList &items);
    std::optional<QVariantList> readItems(const QSqlDatabase &db) const;

    QString m_dir;
    bool m_enabled = false;
    bool m_available = false;
    QString m_stamp;
    QVariantList m_items;
    QFileSystemWatcher m_watcher;
    QTimer m_settle;
};
