#include "filemodel.h"
#include "finderbackend.h"
#include "portalchooser.h"
#include "tagstore.h"
#include "theme.h"
#include "thumbprovider.h"

#include <QDir>
#include <QFile>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QTemporaryDir>
#include <QtTest/QtTest>

class FinderTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() {
        QQuickStyle::setStyle(QStringLiteral("Basic"));
    }

    void naturalSortingAndHiddenFiles() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString root = tmp.path();

        auto touch = [&](const QString &name, const QByteArray &data = "x") {
            QFile f(root + QLatin1Char('/') + name);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(data);
        };
        QVERIFY(QDir(root).mkdir(QStringLiteral("ZFolder")));
        touch(QStringLiteral("file10.txt"), "1234567890");
        touch(QStringLiteral("file2.txt"), "12");
        touch(QStringLiteral("file1.txt"), "1");
        touch(QStringLiteral(".secret"), "hidden");

        TagStore tags(root + QStringLiteral("/tags.json"));
        FileModel model(&tags);
        model.setPath(root);

        // Hidden file excluded by default; natural sort puts file1 < file2 < file10 < ZFolder
        QCOMPARE(model.rowCount(), 4);
        QCOMPARE(model.get(0).value(QStringLiteral("name")).toString(), QStringLiteral("file1.txt"));
        QCOMPARE(model.get(1).value(QStringLiteral("name")).toString(), QStringLiteral("file2.txt"));
        QCOMPARE(model.get(2).value(QStringLiteral("name")).toString(), QStringLiteral("file10.txt"));
        QCOMPARE(model.get(3).value(QStringLiteral("name")).toString(), QStringLiteral("ZFolder"));

        // Folders first puts ZFolder at index 0
        model.setFoldersFirst(true);
        QCOMPARE(model.get(0).value(QStringLiteral("name")).toString(), QStringLiteral("ZFolder"));

        // Show hidden files reveals .secret
        model.setShowHidden(true);
        QVERIFY(model.indexOfPath(root + QStringLiteral("/.secret")) >= 0);

        // Search query filters live
        model.setSearchQuery(QStringLiteral("file1"));
        QCOMPARE(model.rowCount(), 2); // file1.txt and file10.txt
        model.setSearchQuery(QString());
    }

    void navigationTabsAndColumns() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString root = tmp.path();
        QVERIFY(QDir(root).mkpath(QStringLiteral("Alpha/Beta")));

        TagStore tags(root + QStringLiteral("/tags.json"));
        FinderBackend backend(&tags, root);
        backend.setPrefsPathForTesting(root + QStringLiteral("/prefs.json"));

        QCOMPARE(backend.currentPath(), root);
        QVERIFY(!backend.canGoBack());

        backend.navigateTo(root + QStringLiteral("/Alpha"));
        QVERIFY(backend.canGoBack());
        backend.navigateTo(root + QStringLiteral("/Alpha/Beta"));
        QCOMPARE(backend.windowTitle(), QStringLiteral("Beta"));

        backend.goBack();
        QCOMPARE(backend.windowTitle(), QStringLiteral("Alpha"));
        QVERIFY(backend.canGoForward());
        backend.goForward();
        QCOMPARE(backend.windowTitle(), QStringLiteral("Beta"));
        backend.goUp();
        QCOMPARE(backend.windowTitle(), QStringLiteral("Alpha"));

        // Tabs
        QCOMPARE(backend.tabs().size(), 1);
        backend.newTab(root);
        QCOMPARE(backend.tabs().size(), 2);
        QCOMPARE(backend.activeTabIndex(), 1);
        backend.switchTab(0);
        QCOMPARE(backend.windowTitle(), QStringLiteral("Alpha"));
        backend.closeTab(1);
        QCOMPARE(backend.tabs().size(), 1);
        // Closing last tab is a safe no-op
        backend.closeTab(0);
        QCOMPARE(backend.tabs().size(), 1);

        // Column View Miller Columns
        backend.navigateTo(root);
        backend.setViewMode(2);
        QCOMPARE(backend.columnModels().size(), 1);
        backend.selectInColumn(0, root + QStringLiteral("/Alpha"));
        QCOMPARE(backend.columnModels().size(), 2);
        backend.selectInColumn(1, root + QStringLiteral("/Alpha/Beta"));
        QCOMPARE(backend.columnModels().size(), 3);
    }

    void listViewInlineExpansion() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString root = tmp.path();
        QVERIFY(QDir(root).mkpath(QStringLiteral("Parent/Child")));

        TagStore tags(root + QStringLiteral("/tags.json"));
        FileModel model(&tags);
        model.setEnableInlineExpansion(true);
        model.setPath(root);
        QCOMPARE(model.rowCount(), 1);

        model.toggleExpand(root + QStringLiteral("/Parent"));
        QCOMPARE(model.rowCount(), 2);
        QCOMPARE(model.get(1).value(QStringLiteral("name")).toString(), QStringLiteral("Child"));
        QCOMPARE(model.get(1).value(QStringLiteral("indentLevel")).toInt(), 1);

        model.toggleExpand(root + QStringLiteral("/Parent"));
        QCOMPARE(model.rowCount(), 1);
    }

    void fileOperationsTrashUndoAndTags() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString root = tmp.path();
        const QString work = root + QStringLiteral("/work");
        QVERIFY(QDir().mkpath(work));

        TagStore tags(root + QStringLiteral("/tags.json"));
        FinderBackend backend(&tags, work);
        backend.setPrefsPathForTesting(root + QStringLiteral("/prefs.json"));
        backend.setTrashDirForTesting(root + QStringLiteral("/Trash"));

        // New folder auto-uniquifying
        const QString f1 = backend.createNewFolder();
        const QString f2 = backend.createNewFolder();
        QVERIFY(QFileInfo::exists(f1));
        QVERIFY(QFileInfo::exists(f2));
        QVERIFY(f1 != f2);

        // Tags & Tahoe custom folder color
        backend.toggleTagOnPaths({f1}, QStringLiteral("blue"));
        backend.setFolderColorOnPath(f1, QStringLiteral("purple"));
        QCOMPARE(tags.tagsForPath(f1), QStringList{QStringLiteral("blue")});
        QCOMPARE(tags.folderColor(f1), QStringLiteral("purple"));

        // Rename preserves tags and rejects invalid names
        QVERIFY(!backend.renamePath(f1, QStringLiteral("bad/name")));
        QVERIFY(backend.renamePath(f1, QStringLiteral("RenamedDir")));
        const QString renamed = work + QStringLiteral("/RenamedDir");
        QVERIFY(QFileInfo::exists(renamed));
        QCOMPARE(tags.tagsForPath(renamed), QStringList{QStringLiteral("blue")});
        QCOMPARE(tags.folderColor(renamed), QStringLiteral("purple"));

        // Duplicate
        QVERIFY(backend.duplicatePaths({renamed}));
        QVERIFY(QFileInfo::exists(work + QStringLiteral("/RenamedDir copy")));

        // Copy & Paste
        QFile sample(work + QStringLiteral("/note.md"));
        QVERIFY(sample.open(QIODevice::WriteOnly));
        sample.write("# Hello Tahoe\n");
        sample.close();

        backend.copyToClipboard({work + QStringLiteral("/note.md")}, false);
        QVERIFY(backend.pasteFromClipboard());
        QVERIFY(QFileInfo::exists(work + QStringLiteral("/note copy.md")));

        // Compress to .zip and Extract cleanly (macOS Archive Utility single-root + collision safety!)
        QVERIFY(backend.compressPaths({work + QStringLiteral("/note.md")}));
        const QString noteZip = work + QStringLiteral("/note.zip");
        QVERIFY(QFileInfo::exists(noteZip));
        QVERIFY(backend.isArchivePath(noteZip));
        QVERIFY(!backend.isArchivePath(work + QStringLiteral("/note.md")));

        // Extracting note.zip while note.md already exists creates "note 2.md" safely without overwriting!
        QVERIFY(backend.extractArchive(noteZip));
        QVERIFY(QFileInfo::exists(work + QStringLiteral("/note 2.md")));
        QVERIFY(QFile::remove(work + QStringLiteral("/note 2.md")));

        // Compress a folder + extract -> creates "RenamedDir 2" safely
        QVERIFY(backend.compressPaths({work + QStringLiteral("/RenamedDir")}));
        QVERIFY(QFileInfo::exists(work + QStringLiteral("/RenamedDir.zip")));
        QVERIFY(backend.extractArchive(work + QStringLiteral("/RenamedDir.zip")));
        QVERIFY(QFileInfo::exists(work + QStringLiteral("/RenamedDir 2")));
        QVERIFY(QDir(work + QStringLiteral("/RenamedDir 2")).removeRecursively());
        QVERIFY(QFile::remove(work + QStringLiteral("/RenamedDir.zip")));

        // Move to Trash + Undo restores original!
        QVERIFY(backend.moveToTrash({work + QStringLiteral("/note.md")}));
        QVERIFY(!QFileInfo::exists(work + QStringLiteral("/note.md")));
        QVERIFY(backend.canUndo());
        QVERIFY(backend.undoLastAction());
        QVERIFY(QFileInfo::exists(work + QStringLiteral("/note.md")));

        // Image metadata inspection
        QImage img(120, 80, QImage::Format_ARGB32);
        img.fill(Qt::blue);
        const QString pngPath = work + QStringLiteral("/photo.png");
        QVERIFY(img.save(pngPath));
        const QVariantMap info = backend.inspectPath(pngPath);
        QCOMPARE(info.value(QStringLiteral("mediaType")).toString(), QStringLiteral("image"));
        QCOMPARE(info.value(QStringLiteral("dimensions")).toString(), QStringLiteral("120 × 80"));
    }

    void qmlWindowLoadsCleanlyWithZeroWarnings() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        QFile f(tmp.path() + QStringLiteral("/readme.txt"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("Hello Finder");
        f.close();

        Theme theme;
        TagStore tags(tmp.path() + QStringLiteral("/tags.json"));
        FinderBackend backend(&tags, tmp.path());
        backend.setPrefsPathForTesting(tmp.path() + QStringLiteral("/prefs.json"));

        QList<QQmlError> qmlErrors;
        QQmlApplicationEngine engine;
        QObject::connect(&engine, &QQmlApplicationEngine::warnings, &engine,
                         [&](const QList<QQmlError> &warnings) { qmlErrors.append(warnings); });
        engine.addImageProvider(QStringLiteral("thumb"), new ThumbImageProvider());
        engine.rootContext()->setContextProperty(QStringLiteral("theme"), &theme);
        engine.rootContext()->setContextProperty(QStringLiteral("backend"), &backend);
        engine.rootContext()->setContextProperty(QStringLiteral("chooser"), nullptr);
        engine.rootContext()->setContextProperty(QStringLiteral("initialInfoPath"), QString());
        engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));

        QVERIFY(!engine.rootObjects().isEmpty());

        // Exercise all 4 view modes & inspector toggle
        for (int mode = 0; mode <= 3; ++mode) {
            backend.setViewMode(mode);
            QCoreApplication::processEvents();
        }
        backend.setShowInspector(true);
        backend.selectOnly(tmp.path() + QStringLiteral("/readme.txt"));
        QCoreApplication::processEvents();

        for (const QQmlError &err : qmlErrors)
            qWarning() << "QML warning:" << err.toString();
        QCOMPARE(qmlErrors.size(), 0);
    }

    void chooserOpenSaveFilterAndOverwriteFlow() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString work = tmp.path();
        QVERIFY(QDir(work).mkpath(QStringLiteral("SubFolder")));

        QFile png(work + QStringLiteral("/banner.png"));
        QVERIFY(png.open(QIODevice::WriteOnly));
        png.write("png");
        png.close();

        QFile pdf(work + QStringLiteral("/doc.pdf"));
        QVERIFY(pdf.open(QIODevice::WriteOnly));
        pdf.write("pdf");
        pdf.close();

        // 1. Open mode with image filter: .png matches, .pdf dimmed, folder always navigable
        TagStore tags(work + QStringLiteral("/tags.json"));
        FinderBackend openBackend(&tags, work);
        openBackend.setPrefsPathForTesting(work + QStringLiteral("/prefs.json"));
        ChooserSpec openSpec;
        openSpec.mode = QStringLiteral("open");
        openSpec.title = QStringLiteral("Upload Photo");
        openSpec.initialFolder = work;
        openSpec.multiple = true;
        openSpec.filters = {
            PortalFilter{QStringLiteral("Images"), {PortalFilterRule{0, QStringLiteral("*.png")}}},
            PortalFilter{QStringLiteral("All Files"), {PortalFilterRule{0, QStringLiteral("*")}}},
        };
        openSpec.activeFilterIndex = 0;

        ChooserSession openSession(openSpec, &openBackend);
        QVERIFY(openBackend.model()->matchesPath(work + QStringLiteral("/banner.png"), false));
        QVERIFY(!openBackend.model()->matchesPath(work + QStringLiteral("/doc.pdf"), false));
        QVERIFY(openBackend.model()->matchesPath(work + QStringLiteral("/SubFolder"), true));

        // Selecting non-matching file keeps canAccept false
        openBackend.selectOnly(work + QStringLiteral("/doc.pdf"));
        QVERIFY(!openSession.canAccept());

        // Selecting matching file enables accept and returns exact file:// URI
        uint gotResp = 99;
        QVariantMap gotRes;
        QObject::connect(&openSession, &ChooserSession::finished, [&](uint r, const QVariantMap &m) {
            gotResp = r;
            gotRes = m;
        });
        openBackend.selectOnly(work + QStringLiteral("/banner.png"));
        QVERIFY(openSession.canAccept());
        openSession.tryAccept();
        QCOMPARE(gotResp, 0u);
        QCOMPARE(gotRes.value(QStringLiteral("uris")).toStringList().size(), 1);
        QVERIFY(gotRes.value(QStringLiteral("uris")).toStringList().first().endsWith(QStringLiteral("/banner.png")));

        // 2. Save mode: stem selection + overwrite confirmation sheet
        FinderBackend saveBackend(&tags, work);
        saveBackend.setPrefsPathForTesting(work + QStringLiteral("/prefs2.json"));
        ChooserSpec saveSpec;
        saveSpec.mode = QStringLiteral("save");
        saveSpec.title = QStringLiteral("Save");
        saveSpec.initialFolder = work;
        saveSpec.saveFileName = QStringLiteral("banner.png");

        ChooserSession saveSession(saveSpec, &saveBackend);
        QCOMPARE(saveSession.saveStemLength(), 6); // "banner" without ".png"

        uint saveResp = 99;
        QVariantMap saveRes;
        QObject::connect(&saveSession, &ChooserSession::finished, [&](uint r, const QVariantMap &m) {
            saveResp = r;
            saveRes = m;
        });
        // Attempting to save over existing banner.png opens overwrite prompt instead of finishing
        saveSession.tryAccept();
        QVERIFY(saveSession.overwritePromptOpen());
        QCOMPARE(saveResp, 99u);

        // Confirming overwrite completes cleanly
        saveSession.confirmOverwrite();
        QVERIFY(!saveSession.overwritePromptOpen());
        QCOMPARE(saveResp, 0u);
        QVERIFY(saveRes.value(QStringLiteral("uris")).toStringList().first().endsWith(QStringLiteral("/banner.png")));

        // 3. Directory picker mode: falls back to current directory if nothing selected
        FinderBackend dirBackend(&tags, work);
        dirBackend.setPrefsPathForTesting(work + QStringLiteral("/prefs3.json"));
        ChooserSpec dirSpec;
        dirSpec.mode = QStringLiteral("open");
        dirSpec.directory = true;
        dirSpec.initialFolder = work;

        ChooserSession dirSession(dirSpec, &dirBackend);
        uint dirResp = 99;
        QVariantMap dirRes;
        QObject::connect(&dirSession, &ChooserSession::finished, [&](uint r, const QVariantMap &m) {
            dirResp = r;
            dirRes = m;
        });
        QVERIFY(dirSession.canAccept());
        dirSession.tryAccept();
        QCOMPARE(dirResp, 0u);
        QCOMPARE(dirRes.value(QStringLiteral("uris")).toStringList().first(), QUrl::fromLocalFile(work).toString());
    }

    void chooserQmlLoadsCleanlyWithZeroWarnings() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());

        {
            QFile existing(tmp.path() + QStringLiteral("/last_saved_file.png"));
            QVERIFY(existing.open(QIODevice::WriteOnly));
            existing.write("png");
        }

        Theme theme;
        TagStore tags(tmp.path() + QStringLiteral("/tags.json"));
        FinderBackend backend(&tags, tmp.path());
        backend.setPrefsPathForTesting(tmp.path() + QStringLiteral("/prefs.json"));
        backend.model()->setSortBy(QStringLiteral("modified"));
        backend.model()->setSortAscending(false);
        backend.model()->setFoldersFirst(false);

        ChooserSpec spec;
        spec.mode = QStringLiteral("save");
        spec.title = QStringLiteral("Save");
        spec.initialFolder = tmp.path();
        spec.saveFileName = QStringLiteral("banner.png");
        spec.filters = {
            PortalFilter{QStringLiteral("PNG Image"), {PortalFilterRule{0, QStringLiteral("*.png")}}},
            PortalFilter{QStringLiteral("All Files"), {PortalFilterRule{0, QStringLiteral("*")}}},
        };
        spec.activeFilterIndex = 0;

        ChooserSession session(spec, &backend);

        QList<QQmlError> qmlErrors;
        QQmlApplicationEngine engine;
        QObject::connect(&engine, &QQmlApplicationEngine::warnings, &engine,
                         [&](const QList<QQmlError> &warnings) { qmlErrors.append(warnings); });
        engine.addImageProvider(QStringLiteral("thumb"), new ThumbImageProvider());
        engine.rootContext()->setContextProperty(QStringLiteral("theme"), &theme);
        engine.rootContext()->setContextProperty(QStringLiteral("backend"), &backend);
        engine.rootContext()->setContextProperty(QStringLiteral("chooser"), &session);
        engine.rootContext()->setContextProperty(QStringLiteral("initialInfoPath"), QString());
        engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));

        QVERIFY(!engine.rootObjects().isEmpty());
        QCoreApplication::processEvents();

        QCOMPARE(session.saveFileName(), QStringLiteral("banner.png"));
        QVERIFY(backend.selectedPaths().isEmpty());

        for (const QQmlError &err : qmlErrors)
            qWarning() << "Chooser QML warning:" << err.toString();
        QCOMPARE(qmlErrors.size(), 0);
    }

    void sortPrefsPersistAcrossSessions() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());

        const QByteArray prevXdg = qgetenv("XDG_CONFIG_HOME");
        qputenv("XDG_CONFIG_HOME", tmp.path().toUtf8());
        auto restoreEnv = qScopeGuard([&]() {
            if (prevXdg.isNull())
                qunsetenv("XDG_CONFIG_HOME");
            else
                qputenv("XDG_CONFIG_HOME", prevXdg);
        });

        TagStore tags(tmp.path() + QStringLiteral("/tags.json"));
        {
            FinderBackend backend(&tags, tmp.path());
            backend.model()->setSortBy(QStringLiteral("modified"));
            backend.model()->setSortAscending(false);
            backend.model()->setFoldersFirst(false);
            backend.model()->setShowHidden(true);
        }

        FinderBackend reloaded(&tags, tmp.path());
        QCOMPARE(reloaded.model()->sortBy(), QStringLiteral("modified"));
        QCOMPARE(reloaded.model()->sortAscending(), false);
        QCOMPARE(reloaded.model()->foldersFirst(), false);
        QCOMPARE(reloaded.model()->showHidden(), true);
    }
};

QTEST_MAIN(FinderTests)
#include "finder_tests.moc"
