#pragma once

#include <QObject>
#include <QStringList>
#include <qqmlintegration.h>

// Plasma's power profiles (power saver, balanced, performance), changed the way its battery widget does.
class PowerProfiles : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    // "power-saver", "balanced" or "performance"; empty when this computer has none.
    Q_PROPERTY(QString profile READ profile NOTIFY changed)
    // There's another profile to switch to.
    Q_PROPERTY(bool available READ available NOTIFY changed)

public:
    explicit PowerProfiles(QObject *parent = nullptr);

    // The one after current, back to the first after the last; empty with nothing to switch to.
    static QString next(const QStringList &choices, const QString &current);

    QString profile() const { return m_profile; }
    bool available() const { return !next(m_choices, m_profile).isEmpty(); }
    Q_INVOKABLE void cycle();

Q_SIGNALS:
    void changed();
    // Plasma refused the switch or didn't answer.
    void failed();

private Q_SLOTS:
    void refresh();
    void setProfile(const QString &profile);
    void setChoices(const QStringList &choices);

private:
    QString m_profile;
    QStringList m_choices;
};
