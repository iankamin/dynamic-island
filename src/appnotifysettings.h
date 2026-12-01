#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantMap>
#include <qqmlintegration.h>

class QProcess;

// KDE's notification settings for an app or service, and for each of its events: the same ones as
// in System Settings, saved the same way, so it doesn't matter where they're changed.
// desktopEntry and service are the notification's own; either can be empty. service names the
// file that lists the events (powerdevil for powerdevil.notifyrc).
class AppNotifySettings : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    using QObject::QObject;

    // { known, name, other, popups, dnd, history, badges, hasBadges, service, events: [{ id, name, popup,
    // sound, soundName, soundChanged }] }. other: shared by all the apps KDE can't tell apart.
    // known: false if KDE has no settings for it. service: what setAction() and setSound() take.
    Q_INVOKABLE QVariantMap load(const QString &desktopEntry, const QString &service) const;
    // option: "popups", "dnd" (popups during do not disturb), "history" or "badges".
    Q_INVOKABLE void set(const QString &desktopEntry, const QString &service, const QString &option, bool on);
    // action: "Popup" or "Sound".
    Q_INVOKABLE void setAction(const QString &service, const QString &event, const QString &action, bool on);
    // The name of a sound in the theme, or a file. Nothing goes back to the event's own.
    Q_INVOKABLE void setSound(const QString &service, const QString &event, const QString &sound);
    // The names of the sound theme's sounds.
    Q_INVOKABLE QStringList sounds() const;
    Q_INVOKABLE void play(const QString &sound);
    // The file that's played for a sound, or nothing.
    static QString soundFile(const QString &sound);

Q_SIGNALS:
    void changed();

private:
    QProcess *m_player = nullptr;
};
