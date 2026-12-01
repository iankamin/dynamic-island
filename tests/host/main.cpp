// Runs one of the QML files here, with a D-Bus object to drive it from test.py.
#include "appnotifysettings.h"
#include "hostservice.h"
#include "plasmahelper.h"
#include "plasmashortcuts.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QGuiApplication>
#include <QQmlApplicationEngine>

class Control : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "test.Control")
public:
    QObject *root = nullptr;

public Q_SLOTS:
    QString call(const QString &name, const QString &json)
    {
        QVariant out;
        QMetaObject::invokeMethod(root, "command", Q_RETURN_ARG(QVariant, out), Q_ARG(QVariant, name), Q_ARG(QVariant, json));
        return out.toString();
    }
};

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    const QStringList args = app.arguments(); // file service [master] [late]
    app.setQuitOnLastWindowClosed(false);
    // What plasmashell sets on itself. The island never does.
    if (args.contains(QStringLiteral("master")))
        app.setProperty("_plasma_dbus_master", true);
    qmlRegisterType<HostService>("IslandTest", 1, 0, "HostService");
    qmlRegisterType<AppNotifySettings>("IslandTest", 1, 0, "AppNotifySettings");
    qmlRegisterType<PlasmaHelper>("IslandTest", 1, 0, "PlasmaHelper");
    qmlRegisterType<PlasmaShortcuts>("IslandTest", 1, 0, "PlasmaShortcuts");

    auto bus = QDBusConnection::sessionBus();
    const bool island = args.contains(QStringLiteral("island"));
    // FullScreenWatcher's in the island. "late" is after what's behind it, the other way round from usual.
    if (island && !args.contains(QStringLiteral("late")))
        bus.registerService(QStringLiteral("io.github.alnyz.DynamicIsland"));
    QQmlApplicationEngine engine;
    engine.load(QUrl::fromLocalFile(args.at(1)));
    if (engine.rootObjects().isEmpty())
        return 1;
    if (island)
        bus.registerService(QStringLiteral("io.github.alnyz.DynamicIsland"));
    Control control;
    control.root = engine.rootObjects().first();
    bus.registerObject(QStringLiteral("/Control"), &control, QDBusConnection::ExportAllSlots);
    bus.registerService(args.at(2));
    return app.exec();
}

#include "main.moc"
