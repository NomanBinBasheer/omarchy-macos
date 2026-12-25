#include "filemanagerservice.h"
#include "filemodel.h"
#include "finderbackend.h"
#include "portalchooser.h"
#include "tagstore.h"
#include "theme.h"
#include "thumbprovider.h"

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>

int main(int argc, char *argv[]) {
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    // Detect D-Bus daemon modes early so desktopFileName / Wayland app_id is set before any window opens.
    bool isChooserDaemon = false;
    bool isFileManagerDaemon = false;
    bool isTestChooser = false;
    for (int i = 1; i < argc; ++i) {
        const QString a = QString::fromLocal8Bit(argv[i]);
        if (a == QLatin1String("chooser") || a == QLatin1String("--chooser"))
            isChooserDaemon = true;
        else if (a == QLatin1String("--file-manager-service"))
            isFileManagerDaemon = true;
        else if (a == QLatin1String("--test-chooser"))
            isTestChooser = true;
    }

    if (isFileManagerDaemon) {
        // Lightweight headless D-Bus service: zero GUI/portal overhead and instant activation.
        QCoreApplication app(argc, argv);
        app.setApplicationName(QStringLiteral("tahoe-finder"));
        FileManagerService service;
        if (!service.registerOnSessionBus()) {
            qWarning() << "tahoe-finder: failed to register org.freedesktop.FileManager1 on session bus";
            return 1;
        }
        return app.exec();
    }

    if (isChooserDaemon) {
        // Critical: avoid circular D-Bus deadlock when xdg-desktop-portal activates us by
        // preventing Qt's xdgdesktopportal platform theme from calling back into the portal.
        qputenv("QT_QPA_PLATFORMTHEME", QByteArrayLiteral("generic"));
    }

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("tahoe-finder"));
    app.setApplicationDisplayName(QStringLiteral("Finder"));
    app.setOrganizationName(QStringLiteral("omarchy-macos"));
    app.setDesktopFileName((isChooserDaemon || isTestChooser)
                               ? QStringLiteral("tahoe-finder-chooser")
                               : QStringLiteral("tahoe-finder"));
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral("folio")));

    if (isChooserDaemon) {
        app.setQuitOnLastWindowClosed(false);
        Theme theme;
        TagStore tagStore;
        PortalFileChooserHost host(&theme, &tagStore);
        if (!host.registerOnSessionBus()) {
            qWarning() << "tahoe-finder chooser: failed to register org.freedesktop.impl.portal.desktop.folio on session bus";
            return 1;
        }
        return app.exec();
    }

    QCommandLineParser parser;
    parser.setApplicationDescription(QStringLiteral("macOS 26 Tahoe Liquid Glass Finder for Omarchy"));
    parser.addHelpOption();
    parser.addPositionalArgument(QStringLiteral("path"), QStringLiteral("Initial folder path to open."));
    QCommandLineOption viewOpt(QStringLiteral("view"), QStringLiteral("Initial view mode (0=Icons, 1=List, 2=Columns, 3=Gallery)"), QStringLiteral("mode"));
    QCommandLineOption selectOpt(QStringLiteral("select"), QStringLiteral("Select a specific file/folder after opening"), QStringLiteral("filepath"));
    QCommandLineOption infoOpt(QStringLiteral("info"), QStringLiteral("Open Get Info sheet for the selected path"));
    QCommandLineOption testChooserOpt(QStringLiteral("test-chooser"), QStringLiteral("Launch standalone FileChooser preview (open|save|dir)"), QStringLiteral("mode"));
    QCommandLineOption saveNameOpt(QStringLiteral("save-name"), QStringLiteral("Initial filename for --test-chooser save"), QStringLiteral("name"));
    parser.addOption(viewOpt);
    parser.addOption(selectOpt);
    parser.addOption(infoOpt);
    parser.addOption(testChooserOpt);
    parser.addOption(saveNameOpt);
    parser.process(app);

    QString initialPath;
    if (!parser.positionalArguments().isEmpty()) {
        initialPath = parser.positionalArguments().first();
        if (initialPath.startsWith(QLatin1String("file://"))) {
            const QUrl u(initialPath);
            if (u.isLocalFile())
                initialPath = u.toLocalFile();
        }
    }

    Theme theme;
    TagStore tagStore;

    if (parser.isSet(testChooserOpt)) {
        const QString modeArg = parser.value(testChooserOpt).toLower();
        ChooserSpec spec;
        spec.initialFolder = !initialPath.isEmpty() ? initialPath : (QDir::homePath() + QStringLiteral("/Downloads"));
        if (modeArg == QLatin1String("save")) {
            spec.mode = QStringLiteral("save");
            spec.title = QStringLiteral("Save");
            spec.acceptLabel = QStringLiteral("Save");
            spec.saveFileName = parser.isSet(saveNameOpt) ? parser.value(saveNameOpt) : QStringLiteral("banner_topleft_portrait.png");
            spec.filters = {
                PortalFilter{QStringLiteral("PNG Image (*.png)"), {PortalFilterRule{0, QStringLiteral("*.png")}}},
                PortalFilter{QStringLiteral("All Files"), {PortalFilterRule{0, QStringLiteral("*")}}},
            };
            spec.activeFilterIndex = 0;
        } else if (modeArg == QLatin1String("dir")) {
            spec.mode = QStringLiteral("open");
            spec.title = QStringLiteral("Select Folder");
            spec.acceptLabel = QStringLiteral("Select");
            spec.directory = true;
        } else {
            spec.mode = QStringLiteral("open");
            spec.title = QStringLiteral("Upload");
            spec.acceptLabel = QStringLiteral("Open");
            spec.multiple = true;
            spec.filters = {
                PortalFilter{QStringLiteral("Images (*.png, *.jpg, *.webp)"), {PortalFilterRule{1, QStringLiteral("image/*")}}},
                PortalFilter{QStringLiteral("All Files"), {PortalFilterRule{0, QStringLiteral("*")}}},
            };
            spec.activeFilterIndex = 0;
        }

        PortalFileChooserHost host(&theme, &tagStore);
        QQuickWindow *win = host.openStandaloneDialog(spec, [](uint resp, const QVariantMap &res) {
            qInfo() << "Chooser finished:" << resp << res.value(QStringLiteral("uris")).toStringList();
            QCoreApplication::quit();
        });
        if (!win)
            return 1;

        const QString shotPath = qEnvironmentVariable("TAHOE_FINDER_SCREENSHOT");
        if (!shotPath.isEmpty()) {
            QTimer::singleShot(450, win, [win, shotPath]() {
                const QImage img = win->grabWindow();
                img.save(shotPath);
                QCoreApplication::quit();
            });
        }
        return app.exec();
    }

    QString extractOnStart;
    if (!initialPath.isEmpty()) {
        const QFileInfo initFi(initialPath);
        if (initFi.exists() && !initFi.isDir()) {
            extractOnStart = initFi.absoluteFilePath();
            initialPath = initFi.absolutePath();
        }
    }

    const QString selectPath = parser.value(selectOpt);
    if (initialPath.isEmpty() && !selectPath.isEmpty()) {
        const QFileInfo fi(selectPath);
        initialPath = fi.isDir() ? fi.absoluteFilePath() : fi.absolutePath();
    }

    FinderBackend backend(&tagStore, initialPath);
    if (!selectPath.isEmpty()) {
        const QFileInfo fi(selectPath);
        if (fi.exists())
            backend.selectOnly(fi.absoluteFilePath());
    } else if (!extractOnStart.isEmpty()) {
        backend.selectOnly(extractOnStart);
        if (backend.isArchivePath(extractOnStart))
            QTimer::singleShot(150, &backend, [&backend, extractOnStart]() { backend.extractArchiveAsync(extractOnStart); });
    }

    if (parser.isSet(viewOpt)) {
        bool ok = false;
        const int mode = parser.value(viewOpt).toInt(&ok);
        if (ok)
            backend.setViewMode(mode);
    }

    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("thumb"), new ThumbImageProvider());
    engine.rootContext()->setContextProperty(QStringLiteral("theme"), &theme);
    engine.rootContext()->setContextProperty(QStringLiteral("backend"), &backend);
    engine.rootContext()->setContextProperty(QStringLiteral("chooser"), nullptr);
    engine.rootContext()->setContextProperty(QStringLiteral("initialInfoPath"),
                                             (parser.isSet(infoOpt) && !selectPath.isEmpty()) ? QFileInfo(selectPath).absoluteFilePath() : QString());

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(1); },
        Qt::QueuedConnection);

    engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;

    // Optional offscreen screenshot hook for automated visual audits.
    const QString shotPath = qEnvironmentVariable("TAHOE_FINDER_SCREENSHOT");
    if (!shotPath.isEmpty()) {
        if (auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first())) {
            QTimer::singleShot(450, win, [win, shotPath]() {
                const QImage img = win->grabWindow();
                img.save(shotPath);
                QCoreApplication::quit();
            });
        }
    }

    return app.exec();
}
