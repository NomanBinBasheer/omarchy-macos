#pragma once

#include "filemodel.h"
#include "tagstore.h"

#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>

struct TabState {
    QString path;
    QStringList backStack;
    QStringList forwardStack;
};

struct UndoRecord {
    enum Type { Trash, Rename };
    Type type;
    QVector<QPair<QString, QString>> moves; // (currentPath, originalPath)
    QStringList trashInfoFiles;
};

// Central macOS 26 Tahoe Finder backend exposed to QML.
class FinderBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(FileModel *model READ model CONSTANT)
    Q_PROPERTY(TagStore *tagStore READ tagStore CONSTANT)

    Q_PROPERTY(QString currentPath READ currentPath NOTIFY stateChanged)
    Q_PROPERTY(QString windowTitle READ windowTitle NOTIFY stateChanged)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY stateChanged)
    Q_PROPERTY(bool canGoForward READ canGoForward NOTIFY stateChanged)
    Q_PROPERTY(bool canGoUp READ canGoUp NOTIFY stateChanged)
    Q_PROPERTY(bool isTrash READ isTrash NOTIFY stateChanged)
    Q_PROPERTY(bool isVirtual READ isVirtual NOTIFY stateChanged)

    // 0 = Icons, 1 = List, 2 = Columns, 3 = Gallery
    Q_PROPERTY(int viewMode READ viewMode WRITE setViewMode NOTIFY viewModeChanged)
    Q_PROPERTY(int iconSize READ iconSize WRITE setIconSize NOTIFY iconSizeChanged)
    Q_PROPERTY(bool showInspector READ showInspector WRITE setShowInspector NOTIFY inspectorChanged)

    Q_PROPERTY(QVariantList tabs READ tabs NOTIFY tabsChanged)
    Q_PROPERTY(int activeTabIndex READ activeTabIndex NOTIFY tabsChanged)

    Q_PROPERTY(QStringList selectedPaths READ selectedPaths NOTIFY selectionChanged)
    Q_PROPERTY(QString primaryPath READ primaryPath NOTIFY selectionChanged)
    Q_PROPERTY(QVariantMap primaryInfo READ primaryInfo NOTIFY primaryInfoChanged)

    Q_PROPERTY(QVariantList sidebarTop READ sidebarTop NOTIFY sidebarChanged)
    Q_PROPERTY(QVariantList sidebarFavourites READ sidebarFavourites NOTIFY sidebarChanged)
    Q_PROPERTY(QVariantList sidebarLocations READ sidebarLocations NOTIFY sidebarChanged)
    Q_PROPERTY(QVariantList pathSegments READ pathSegments NOTIFY stateChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY statusChanged)

    Q_PROPERTY(QVariantList columnModels READ columnModels NOTIFY columnsChanged)
    Q_PROPERTY(QStringList columnSelectedPaths READ columnSelectedPaths NOTIFY columnsChanged)

    Q_PROPERTY(bool hasClipboard READ hasClipboard NOTIFY clipboardChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)
    Q_PROPERTY(QString toastMessage READ toastMessage NOTIFY toastChanged)
    Q_PROPERTY(bool chooserMode READ chooserMode CONSTANT)
    Q_PROPERTY(bool allowMultiSelect READ allowMultiSelect CONSTANT)

public:
    explicit FinderBackend(TagStore *tagStore, const QString &initialPath = QString(), QObject *parent = nullptr);
    ~FinderBackend() override;

    FileModel *model() const { return m_model; }
    TagStore *tagStore() const { return m_tagStore; }

    QString currentPath() const;
    QString windowTitle() const;
    bool canGoBack() const;
    bool canGoForward() const;
    bool canGoUp() const;
    bool isTrash() const;
    bool isVirtual() const;

    int viewMode() const { return m_viewMode; }
    void setViewMode(int mode);

    int iconSize() const { return m_iconSize; }
    void setIconSize(int px);

    bool showInspector() const { return m_showInspector; }
    void setShowInspector(bool show);

    QVariantList tabs() const;
    int activeTabIndex() const { return m_activeTab; }

    QStringList selectedPaths() const { return m_selectedPaths; }
    QString primaryPath() const { return m_selectedPaths.isEmpty() ? QString() : m_selectedPaths.last(); }
    QVariantMap primaryInfo() const { return m_primaryInfo; }

    QVariantList sidebarTop() const { return m_sidebarTop; }
    QVariantList sidebarFavourites() const { return m_sidebarFavourites; }
    QVariantList sidebarLocations() const { return m_sidebarLocations; }
    QVariantList pathSegments() const;
    QString statusText() const;

    QVariantList columnModels() const;
    QStringList columnSelectedPaths() const { return m_columnSelectedPaths; }

    bool hasClipboard() const;
    bool canUndo() const { return !m_undoStack.isEmpty(); }
    QString toastMessage() const { return m_toastMessage; }
    bool chooserMode() const { return m_chooserMode; }
    bool allowMultiSelect() const { return m_allowMultiSelect; }
    void setChooserMode(bool enabled, bool allowMultiSelect = true);
    void setFileFilter(const QStringList &globs, const QStringList &mimes, bool directoriesOnly);
    void clearFileFilter();

    // Navigation & Tabs
    Q_INVOKABLE void navigateTo(const QString &path, bool recordHistory = true);
    Q_INVOKABLE void goBack();
    Q_INVOKABLE void goForward();
    Q_INVOKABLE void goUp();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void newTab(const QString &path = QString());
    Q_INVOKABLE void closeTab(int index);
    Q_INVOKABLE void switchTab(int index);

    // Column view interaction
    Q_INVOKABLE void selectInColumn(int colIndex, const QString &entryPath);

    // Selection
    Q_INVOKABLE void selectOnly(const QString &path);
    Q_INVOKABLE void toggleSelect(const QString &path);
    Q_INVOKABLE void selectRangeTo(const QString &path);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE bool isSelected(const QString &path) const;

    // Inspection & Preview
    Q_INVOKABLE QVariantMap inspectPath(const QString &path) const;
    Q_INVOKABLE QString pdfPageUrl(const QString &path, int page, int width) const;
    Q_INVOKABLE QString stepSiblingPath(const QString &currentFilePath, int delta) const;

    // File operations
    Q_INVOKABLE void openPath(const QString &path);
    Q_INVOKABLE void openInTerminal(const QString &dirPath = QString());
    Q_INVOKABLE QString createNewFolder(const QString &baseName = QStringLiteral("untitled folder"));
    Q_INVOKABLE bool renamePath(const QString &oldPath, const QString &newName);
    Q_INVOKABLE bool duplicatePaths(const QStringList &paths);
    Q_INVOKABLE bool compressPaths(const QStringList &paths);
    Q_INVOKABLE bool isArchivePath(const QString &path) const;
    Q_INVOKABLE bool extractArchive(const QString &archivePath);
    Q_INVOKABLE void extractArchiveAsync(const QString &archivePath);
    Q_INVOKABLE void copyToClipboard(const QStringList &paths, bool cut = false);
    Q_INVOKABLE bool pasteFromClipboard();
    Q_INVOKABLE void copyPathString(const QString &path);
    Q_INVOKABLE bool moveToTrash(const QStringList &paths);
    Q_INVOKABLE bool restoreFromTrash(const QStringList &paths);
    Q_INVOKABLE bool emptyTrash();
    Q_INVOKABLE bool undoLastAction();

    // Tags & Tahoe Folder Colors
    Q_INVOKABLE void toggleTagOnPaths(const QStringList &paths, const QString &tagId);
    Q_INVOKABLE void setFolderColorOnPath(const QString &path, const QString &colorId);
    Q_INVOKABLE QString tagColorHex(const QString &tagId) const;

    // Window & macOS desktop actions
    Q_INVOKABLE void minimizeWindow();
    Q_INVOKABLE void zoomWindow();
    Q_INVOKABLE void newFinderWindow(const QString &path = QString());

    void setPrefsPathForTesting(const QString &path);
    void setTrashDirForTesting(const QString &path);

signals:
    void stateChanged();
    void viewModeChanged();
    void iconSizeChanged();
    void inspectorChanged();
    void tabsChanged();
    void selectionChanged();
    void primaryInfoChanged();
    void sidebarChanged();
    void statusChanged();
    void columnsChanged();
    void clipboardChanged();
    void undoChanged();
    void toastChanged();
    void fileActivatedInChooser(const QString &path);

private:
    void rebuildSidebar();
    void rebuildColumns();
    void clearColumns();
    void updatePrimaryInfo();
    void showToast(const QString &msg);
    void loadPrefs();
    void savePrefs() const;
    QString trashBaseDir() const;
    QString titleForPath(const QString &path) const;
    QString uniqueTargetPath(const QString &dir, const QString &baseName, const QString &ext, bool addCopySuffix) const;
    bool copyRecursively(const QString &src, const QString &dst) const;
    bool movePath(const QString &src, const QString &dst) const;

    TagStore *m_tagStore = nullptr;
    FileModel *m_model = nullptr;

    QVector<TabState> m_tabs;
    int m_activeTab = 0;

    int m_viewMode = 0; // Default to macOS 26 Tahoe Icon View
    int m_iconSize = 76;
    bool m_showInspector = false;

    QStringList m_selectedPaths;
    QString m_selectionAnchor;
    QVariantMap m_primaryInfo;

    QVariantList m_sidebarTop;
    QVariantList m_sidebarFavourites;
    QVariantList m_sidebarLocations;

    QVector<FileModel *> m_columnModels;
    QStringList m_columnSelectedPaths;
    QString m_columnRootPath;

    QStringList m_clipboardPaths;
    bool m_clipboardCut = false;

    QVector<UndoRecord> m_undoStack;
    QString m_toastMessage;
    QTimer m_toastTimer;
    QString m_prefsPath;
    QString m_trashDirOverride;
    bool m_chooserMode = false;
    bool m_allowMultiSelect = true;
    bool m_filterActive = false;
    bool m_filterDirsOnly = false;
    QStringList m_filterGlobs;
    QStringList m_filterMimes;
};
