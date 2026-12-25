#include "finderbackend.h"
#include "filemodel.h"
#include "tagstore.h"
#include "thumbprovider.h"

#include <QClipboard>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QPointer>
#include <QProcess>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>
#include <QtConcurrent>

#include <poppler/qt6/poppler-qt6.h>

namespace {

QString defaultPrefsPath() {
    const QString cfg = qEnvironmentVariable("XDG_CONFIG_HOME");
    const QString base = cfg.isEmpty() ? QDir::homePath() + QStringLiteral("/.config") : cfg;
    return base + QStringLiteral("/tahoe-finder/prefs.json");
}

QVariantMap makeSidebarItem(const QString &label, const QString &path, const QString &icon, const QString &section) {
    return {
        {QStringLiteral("label"), label},
        {QStringLiteral("path"), path},
        {QStringLiteral("icon"), icon},
        {QStringLiteral("section"), section},
    };
}

} // namespace

FinderBackend::FinderBackend(TagStore *tagStore, const QString &initialPath, QObject *parent)
    : QObject(parent)
    , m_tagStore(tagStore)
    , m_model(new FileModel(tagStore, this))
    , m_prefsPath(defaultPrefsPath())
{
    m_toastTimer.setSingleShot(true);
    m_toastTimer.setInterval(2600);
    connect(&m_toastTimer, &QTimer::timeout, this, [this]() {
        m_toastMessage.clear();
        emit toastChanged();
    });

    loadPrefs();

    connect(m_model, &FileModel::countChanged, this, &FinderBackend::statusChanged);
    connect(m_model, &FileModel::currentPathChanged, this, &FinderBackend::statusChanged);
    connect(m_model, &FileModel::sortChanged, this, [this]() {
        for (FileModel *cm : m_columnModels) {
            cm->setSortBy(m_model->sortBy());
            cm->setSortAscending(m_model->sortAscending());
            cm->setFoldersFirst(m_model->foldersFirst());
            cm->setShowHidden(m_model->showHidden());
        }
        savePrefs();
    });
    if (m_tagStore) {
        connect(m_tagStore, &TagStore::changed, this, [this]() {
            updatePrimaryInfo();
        });
    }

    QString startDir = initialPath.trimmed();
    if (startDir.startsWith(QLatin1String("file://")))
        startDir = QUrl(startDir).toLocalFile();
    if (!startDir.isEmpty() && !startDir.startsWith(QLatin1String("recents://")) &&
        !startDir.startsWith(QLatin1String("trash://")) && !startDir.startsWith(QLatin1String("tag://"))) {
        QFileInfo fi(startDir);
        if (fi.exists() && !fi.isDir())
            startDir = fi.absolutePath();
        else if (!fi.exists())
            startDir = QDir::homePath();
        else
            startDir = fi.absoluteFilePath();
    }
    if (startDir.isEmpty())
        startDir = QDir::homePath();

    m_tabs.append(TabState{startDir, {}, {}});
    m_activeTab = 0;

    m_model->setEnableInlineExpansion(m_viewMode == 1);
    m_model->setPath(startDir);
    rebuildSidebar();
    if (m_viewMode == 2)
        rebuildColumns();
}

FinderBackend::~FinderBackend() {
    clearColumns();
}

void FinderBackend::setPrefsPathForTesting(const QString &path) {
    m_prefsPath = path;
}

void FinderBackend::setTrashDirForTesting(const QString &path) {
    m_trashDirOverride = path;
}

QString FinderBackend::trashBaseDir() const {
    if (!m_trashDirOverride.isEmpty())
        return m_trashDirOverride;
    const QString dataHome = qEnvironmentVariable("XDG_DATA_HOME");
    const QString base = dataHome.isEmpty() ? QDir::homePath() + QStringLiteral("/.local/share") : dataHome;
    return base + QStringLiteral("/Trash");
}

void FinderBackend::loadPrefs() {
    QFile f(m_prefsPath);
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    if (o.contains(QStringLiteral("viewMode")))
        m_viewMode = qBound(0, o.value(QStringLiteral("viewMode")).toInt(0), 3);
    if (o.contains(QStringLiteral("iconSize")))
        m_iconSize = qBound(48, o.value(QStringLiteral("iconSize")).toInt(76), 128);
    if (o.contains(QStringLiteral("showInspector")))
        m_showInspector = o.value(QStringLiteral("showInspector")).toBool(false);
    if (o.contains(QStringLiteral("sortBy")))
        m_model->setSortBy(o.value(QStringLiteral("sortBy")).toString(QStringLiteral("name")));
    if (o.contains(QStringLiteral("sortAscending")))
        m_model->setSortAscending(o.value(QStringLiteral("sortAscending")).toBool(true));
    if (o.contains(QStringLiteral("foldersFirst")))
        m_model->setFoldersFirst(o.value(QStringLiteral("foldersFirst")).toBool(false));
    if (o.contains(QStringLiteral("showHidden")))
        m_model->setShowHidden(o.value(QStringLiteral("showHidden")).toBool(false));
}

void FinderBackend::savePrefs() const {
    QFileInfo fi(m_prefsPath);
    QDir().mkpath(fi.absolutePath());
    QJsonObject o;
    o.insert(QStringLiteral("viewMode"), m_viewMode);
    o.insert(QStringLiteral("iconSize"), m_iconSize);
    o.insert(QStringLiteral("showInspector"), m_showInspector);
    o.insert(QStringLiteral("sortBy"), m_model->sortBy());
    o.insert(QStringLiteral("sortAscending"), m_model->sortAscending());
    o.insert(QStringLiteral("foldersFirst"), m_model->foldersFirst());
    o.insert(QStringLiteral("showHidden"), m_model->showHidden());

    QSaveFile out(m_prefsPath);
    out.setDirectWriteFallback(false);
    if (out.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        out.write(QJsonDocument(o).toJson(QJsonDocument::Indented));
        out.commit();
    }
}

QString FinderBackend::currentPath() const {
    return (m_activeTab >= 0 && m_activeTab < m_tabs.size()) ? m_tabs.at(m_activeTab).path : QDir::homePath();
}

QString FinderBackend::titleForPath(const QString &path) const {
    if (path == QLatin1String("recents://"))
        return QStringLiteral("Recents");
    if (path == QLatin1String("trash://"))
        return QStringLiteral("Trash");
    if (path.startsWith(QLatin1String("tag://"))) {
        const QString id = path.mid(6);
        return id.isEmpty() ? QStringLiteral("Tags") : (id.at(0).toUpper() + id.mid(1));
    }
    if (path == QLatin1String("/"))
        return QStringLiteral("Macintosh HD");
    return QFileInfo(path).fileName();
}

QString FinderBackend::windowTitle() const {
    return titleForPath(currentPath());
}

bool FinderBackend::canGoBack() const {
    return m_activeTab >= 0 && m_activeTab < m_tabs.size() && !m_tabs.at(m_activeTab).backStack.isEmpty();
}

bool FinderBackend::canGoForward() const {
    return m_activeTab >= 0 && m_activeTab < m_tabs.size() && !m_tabs.at(m_activeTab).forwardStack.isEmpty();
}

bool FinderBackend::isTrash() const {
    return currentPath() == QLatin1String("trash://");
}

bool FinderBackend::isVirtual() const {
    const QString p = currentPath();
    return p.startsWith(QLatin1String("recents://")) ||
           p.startsWith(QLatin1String("trash://")) ||
           p.startsWith(QLatin1String("tag://"));
}

bool FinderBackend::canGoUp() const {
    return !isVirtual() && currentPath() != QLatin1String("/");
}

void FinderBackend::setViewMode(int mode) {
    const int clamped = qBound(0, mode, 3);
    if (m_viewMode == clamped)
        return;
    m_viewMode = clamped;
    m_model->setEnableInlineExpansion(m_viewMode == 1);
    if (m_viewMode == 2)
        rebuildColumns();
    else
        clearColumns();
    savePrefs();
    emit viewModeChanged();
}

void FinderBackend::setIconSize(int px) {
    const int clamped = qBound(48, px, 128);
    if (m_iconSize == clamped)
        return;
    m_iconSize = clamped;
    savePrefs();
    emit iconSizeChanged();
}

void FinderBackend::setShowInspector(bool show) {
    if (m_showInspector == show)
        return;
    m_showInspector = show;
    savePrefs();
    emit inspectorChanged();
}

QVariantList FinderBackend::tabs() const {
    QVariantList out;
    for (int i = 0; i < m_tabs.size(); ++i) {
        out.append(QVariantMap{
            {QStringLiteral("index"), i},
            {QStringLiteral("path"), m_tabs.at(i).path},
            {QStringLiteral("title"), titleForPath(m_tabs.at(i).path)},
            {QStringLiteral("active"), i == m_activeTab},
        });
    }
    return out;
}

void FinderBackend::navigateTo(const QString &path, bool recordHistory) {
    QString target = path.trimmed();
    if (target.isEmpty())
        return;
    if (target.startsWith(QLatin1String("file://")))
        target = QUrl(target).toLocalFile();
    if (!target.startsWith(QLatin1String("recents://")) &&
        !target.startsWith(QLatin1String("trash://")) &&
        !target.startsWith(QLatin1String("tag://"))) {
        if (target.startsWith(QLatin1String("~")))
            target = QDir::homePath() + target.mid(1);
        target = QDir::cleanPath(target);
        QFileInfo fi(target);
        if (!fi.exists()) {
            showToast(QStringLiteral("Folder not found: %1").arg(target));
            return;
        }
        if (!fi.isDir()) {
            openPath(target);
            return;
        }
        target = fi.absoluteFilePath();
    }

    TabState &tab = m_tabs[m_activeTab];
    if (target == tab.path)
        return;

    if (recordHistory && !tab.path.isEmpty()) {
        tab.backStack.append(tab.path);
        if (tab.backStack.size() > 50)
            tab.backStack.removeFirst();
        tab.forwardStack.clear();
    }
    tab.path = target;

    m_model->setSearchQuery(QString());
    m_model->setPath(target);
    clearSelection();

    if (m_viewMode == 2)
        rebuildColumns();

    emit stateChanged();
    emit tabsChanged();
    emit statusChanged();
}

void FinderBackend::goBack() {
    if (!canGoBack())
        return;
    TabState &tab = m_tabs[m_activeTab];
    tab.forwardStack.append(tab.path);
    const QString prev = tab.backStack.takeLast();
    tab.path = prev;
    m_model->setSearchQuery(QString());
    m_model->setPath(prev);
    clearSelection();
    if (m_viewMode == 2)
        rebuildColumns();
    emit stateChanged();
    emit tabsChanged();
    emit statusChanged();
}

void FinderBackend::goForward() {
    if (!canGoForward())
        return;
    TabState &tab = m_tabs[m_activeTab];
    tab.backStack.append(tab.path);
    const QString next = tab.forwardStack.takeLast();
    tab.path = next;
    m_model->setSearchQuery(QString());
    m_model->setPath(next);
    clearSelection();
    if (m_viewMode == 2)
        rebuildColumns();
    emit stateChanged();
    emit tabsChanged();
    emit statusChanged();
}

void FinderBackend::goUp() {
    if (!canGoUp())
        return;
    QDir d(currentPath());
    if (d.cdUp())
        navigateTo(d.absolutePath());
}

void FinderBackend::refresh() {
    m_model->reload();
    for (FileModel *cm : m_columnModels)
        cm->reload();
    rebuildSidebar();
    updatePrimaryInfo();
    emit statusChanged();
}

void FinderBackend::newTab(const QString &path) {
    const QString target = path.isEmpty() ? currentPath() : path;
    m_tabs.append(TabState{target, {}, {}});
    m_activeTab = m_tabs.size() - 1;
    m_model->setSearchQuery(QString());
    m_model->setPath(target);
    clearSelection();
    if (m_viewMode == 2)
        rebuildColumns();
    emit tabsChanged();
    emit stateChanged();
    emit statusChanged();
}

void FinderBackend::closeTab(int index) {
    if (m_tabs.size() <= 1 || index < 0 || index >= m_tabs.size())
        return;
    m_tabs.removeAt(index);
    if (m_activeTab >= m_tabs.size())
        m_activeTab = m_tabs.size() - 1;
    m_model->setSearchQuery(QString());
    m_model->setPath(currentPath());
    clearSelection();
    if (m_viewMode == 2)
        rebuildColumns();
    emit tabsChanged();
    emit stateChanged();
    emit statusChanged();
}

void FinderBackend::switchTab(int index) {
    if (index < 0 || index >= m_tabs.size() || index == m_activeTab)
        return;
    m_activeTab = index;
    m_model->setSearchQuery(QString());
    m_model->setPath(currentPath());
    clearSelection();
    if (m_viewMode == 2)
        rebuildColumns();
    emit tabsChanged();
    emit stateChanged();
    emit statusChanged();
}

void FinderBackend::clearColumns() {
    for (FileModel *cm : m_columnModels)
        cm->deleteLater();
    m_columnModels.clear();
    m_columnSelectedPaths.clear();
    m_columnRootPath.clear();
    emit columnsChanged();
}

void FinderBackend::rebuildColumns() {
    for (FileModel *cm : m_columnModels)
        cm->deleteLater();
    m_columnModels.clear();
    m_columnSelectedPaths.clear();

    const QString cur = currentPath();
    m_columnRootPath = cur;

    auto *rootCol = new FileModel(m_tagStore, this);
    rootCol->setSortBy(m_model->sortBy());
    rootCol->setSortAscending(m_model->sortAscending());
    rootCol->setFoldersFirst(m_model->foldersFirst());
    rootCol->setShowHidden(m_model->showHidden());
    rootCol->setSearchQuery(m_model->searchQuery());
    if (m_filterActive)
        rootCol->setFileFilter(m_filterGlobs, m_filterMimes, m_filterDirsOnly);
    rootCol->setPath(cur);
    m_columnModels.append(rootCol);
    m_columnSelectedPaths.append(QString());
    emit columnsChanged();
}

QVariantList FinderBackend::columnModels() const {
    QVariantList out;
    out.reserve(m_columnModels.size());
    for (FileModel *cm : m_columnModels)
        out.append(QVariant::fromValue(cm));
    return out;
}

void FinderBackend::selectInColumn(int colIndex, const QString &entryPath) {
    if (colIndex < 0 || colIndex >= m_columnModels.size())
        return;

    // Trim columns to the right of colIndex
    while (m_columnModels.size() > colIndex + 1) {
        m_columnModels.takeLast()->deleteLater();
        m_columnSelectedPaths.removeLast();
    }
    m_columnSelectedPaths[colIndex] = entryPath;

    selectOnly(entryPath);

    QFileInfo fi(entryPath);
    if (fi.exists() && fi.isDir()) {
        auto *nextCol = new FileModel(m_tagStore, this);
        nextCol->setSortBy(m_model->sortBy());
        nextCol->setSortAscending(m_model->sortAscending());
        nextCol->setFoldersFirst(m_model->foldersFirst());
        nextCol->setShowHidden(m_model->showHidden());
        if (m_filterActive)
            nextCol->setFileFilter(m_filterGlobs, m_filterMimes, m_filterDirsOnly);
        nextCol->setPath(fi.absoluteFilePath());
        m_columnModels.append(nextCol);
        m_columnSelectedPaths.append(QString());
    }
    emit columnsChanged();
}

void FinderBackend::setChooserMode(bool enabled, bool allowMultiSelect) {
    m_chooserMode = enabled;
    m_allowMultiSelect = allowMultiSelect;
}

void FinderBackend::setFileFilter(const QStringList &globs, const QStringList &mimes, bool directoriesOnly) {
    m_filterGlobs = globs;
    m_filterMimes = mimes;
    m_filterDirsOnly = directoriesOnly;
    m_filterActive = directoriesOnly || !globs.isEmpty() || !mimes.isEmpty();
    m_model->setFileFilter(globs, mimes, directoriesOnly);
    for (FileModel *cm : m_columnModels)
        cm->setFileFilter(globs, mimes, directoriesOnly);
}

void FinderBackend::clearFileFilter() {
    m_filterActive = false;
    m_filterDirsOnly = false;
    m_filterGlobs.clear();
    m_filterMimes.clear();
    m_model->clearFileFilter();
    for (FileModel *cm : m_columnModels)
        cm->clearFileFilter();
}

void FinderBackend::selectOnly(const QString &path) {
    if (path.isEmpty()) {
        clearSelection();
        return;
    }
    m_selectedPaths = QStringList{path};
    m_selectionAnchor = path;
    updatePrimaryInfo();
    emit selectionChanged();
    emit statusChanged();
}

void FinderBackend::toggleSelect(const QString &path) {
    if (path.isEmpty())
        return;
    if (!m_allowMultiSelect) {
        selectOnly(path);
        return;
    }
    if (m_selectedPaths.contains(path))
        m_selectedPaths.removeAll(path);
    else
        m_selectedPaths.append(path);
    m_selectionAnchor = path;
    updatePrimaryInfo();
    emit selectionChanged();
    emit statusChanged();
}

void FinderBackend::selectRangeTo(const QString &path) {
    if (!m_allowMultiSelect) {
        selectOnly(path);
        return;
    }
    const int anchorIdx = m_model->indexOfPath(m_selectionAnchor);
    const int targetIdx = m_model->indexOfPath(path);
    if (anchorIdx < 0 || targetIdx < 0) {
        selectOnly(path);
        return;
    }
    const int lo = qMin(anchorIdx, targetIdx);
    const int hi = qMax(anchorIdx, targetIdx);
    m_selectedPaths.clear();
    for (int i = lo; i <= hi; ++i) {
        const QString p = m_model->pathAt(i);
        if (m_chooserMode && !m_model->matchesPath(p, QFileInfo(p).isDir()))
            continue;
        m_selectedPaths.append(p);
    }
    updatePrimaryInfo();
    emit selectionChanged();
    emit statusChanged();
}

void FinderBackend::selectAll() {
    if (!m_allowMultiSelect)
        return;
    if (m_chooserMode) {
        m_selectedPaths.clear();
        for (const QString &p : m_model->allPaths()) {
            const bool isDir = QFileInfo(p).isDir();
            if (m_filterDirsOnly ? isDir : (!isDir && m_model->matchesPath(p, false)))
                m_selectedPaths.append(p);
        }
    } else {
        m_selectedPaths = m_model->allPaths();
    }
    updatePrimaryInfo();
    emit selectionChanged();
    emit statusChanged();
}

void FinderBackend::clearSelection() {
    if (m_selectedPaths.isEmpty())
        return;
    m_selectedPaths.clear();
    m_selectionAnchor.clear();
    m_primaryInfo.clear();
    emit selectionChanged();
    emit primaryInfoChanged();
    emit statusChanged();
}

bool FinderBackend::isSelected(const QString &path) const {
    return m_selectedPaths.contains(path);
}

void FinderBackend::updatePrimaryInfo() {
    const QString p = primaryPath();
    m_primaryInfo = p.isEmpty() ? QVariantMap{} : inspectPath(p);
    emit primaryInfoChanged();
}

QVariantMap FinderBackend::inspectPath(const QString &path) const {
    QVariantMap m;
    if (path.isEmpty())
        return m;
    QFileInfo fi(path);
    if (!fi.exists() && !fi.isSymLink())
        return m;

    const bool isDir = fi.isDir();
    const QString mediaType = ThumbImageProvider::mediaTypeForPath(path, isDir);
    const qint64 mtime = fi.lastModified().toMSecsSinceEpoch();
    const QString fColor = (isDir && m_tagStore) ? m_tagStore->folderColor(path) : QString{};
    const QString b64Path = QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));

    m.insert(QStringLiteral("name"), fi.fileName());
    m.insert(QStringLiteral("path"), fi.absoluteFilePath());
    m.insert(QStringLiteral("parentDir"), fi.absolutePath());
    m.insert(QStringLiteral("isDir"), isDir);
    m.insert(QStringLiteral("isSymlink"), fi.isSymLink());
    m.insert(QStringLiteral("symlinkTarget"), fi.isSymLink() ? fi.symLinkTarget() : QString());
    m.insert(QStringLiteral("kind"), FileModel::kindForFile(fi, mediaType));
    m.insert(QStringLiteral("mediaType"), mediaType);
    m.insert(QStringLiteral("sizeText"), isDir ? QStringLiteral("--") : FileModel::formatBytes(fi.size()));
    m.insert(QStringLiteral("modifiedText"), FileModel::formatMacDate(fi.lastModified()));
    m.insert(QStringLiteral("createdText"), FileModel::formatMacDate(fi.birthTime().isValid() ? fi.birthTime() : fi.lastModified()));
    m.insert(QStringLiteral("permissions"), FileModel::permissionsString(fi));
    m.insert(QStringLiteral("fileUrl"), QUrl::fromLocalFile(fi.absoluteFilePath()).toString());
    m.insert(QStringLiteral("thumbUrl"), QStringLiteral("image://thumb/file?b64=%1&size=512&mtime=%2&color=%3")
                                             .arg(b64Path)
                                             .arg(mtime)
                                             .arg(fColor));
    m.insert(QStringLiteral("tags"), m_tagStore ? m_tagStore->tagsForPath(path) : QStringList{});
    m.insert(QStringLiteral("folderColor"), fColor);

    if (isDir) {
        QDir d(path);
        const int items = d.entryList(QDir::AllEntries | QDir::NoDotAndDotDot).size();
        m.insert(QStringLiteral("dimensions"), QStringLiteral("%1 %2").arg(items).arg(items == 1 ? QStringLiteral("item") : QStringLiteral("items")));
    } else if (mediaType == QLatin1String("image")) {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const QSize sz = reader.size();
        if (sz.isValid())
            m.insert(QStringLiteral("dimensions"), QStringLiteral("%1 × %2").arg(sz.width()).arg(sz.height()));
    } else if (mediaType == QLatin1String("pdf")) {
        std::unique_ptr<Poppler::Document> doc = Poppler::Document::load(path);
        if (doc && !doc->isLocked()) {
            m.insert(QStringLiteral("pdfPageCount"), doc->numPages());
            m.insert(QStringLiteral("dimensions"), QStringLiteral("%1 %2").arg(doc->numPages()).arg(doc->numPages() == 1 ? QStringLiteral("page") : QStringLiteral("pages")));
        }
    } else if (mediaType == QLatin1String("text")) {
        QFile tf(path);
        if (tf.open(QIODevice::ReadOnly)) {
            const QByteArray data = tf.read(24576);
            m.insert(QStringLiteral("textPreview"), QString::fromUtf8(data));
        }
    }
    return m;
}

QString FinderBackend::pdfPageUrl(const QString &path, int page, int width) const {
    const QString b64 = QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
    return QStringLiteral("image://thumb/pdfpage?b64=%1&page=%2&size=%3").arg(b64).arg(page).arg(width);
}

QString FinderBackend::stepSiblingPath(const QString &currentFilePath, int delta) const {
    const int idx = m_model->indexOfPath(currentFilePath);
    if (idx < 0 || m_model->rowCount() == 0)
        return currentFilePath;
    const int next = qBound(0, idx + delta, m_model->rowCount() - 1);
    return m_model->pathAt(next);
}

void FinderBackend::rebuildSidebar() {
    const QString home = QDir::homePath();
    const QString user = QFileInfo(home).fileName();

    m_sidebarTop.clear();
    m_sidebarTop.append(makeSidebarItem(QStringLiteral("Recents"), QStringLiteral("recents://"), QStringLiteral("sb-recents"), QStringLiteral("top")));

    m_sidebarFavourites.clear();
    struct FavCandidate { const char *label; QString rel; const char *icon; };
    const QVector<FavCandidate> favs = {
        {"Desktop", home + QStringLiteral("/Desktop"), "sb-desktop"},
        {"Documents", home + QStringLiteral("/Documents"), "sb-documents"},
        {"Downloads", home + QStringLiteral("/Downloads"), "sb-downloads"},
        {"Pictures", home + QStringLiteral("/Pictures"), "sb-pictures"},
        {"Movies", home + QStringLiteral("/Videos"), "sb-movies"},
        {"Music", home + QStringLiteral("/Music"), "sb-music"},
        {"Projects", home + QStringLiteral("/Projects"), "sb-projects"},
    };
    for (const auto &fc : favs) {
        if (QDir(fc.rel).exists())
            m_sidebarFavourites.append(makeSidebarItem(QString::fromLatin1(fc.label), fc.rel, QString::fromLatin1(fc.icon), QStringLiteral("favourites")));
    }

    m_sidebarLocations.clear();
    m_sidebarLocations.append(makeSidebarItem(user, home, QStringLiteral("sb-home"), QStringLiteral("locations")));
    m_sidebarLocations.append(makeSidebarItem(QStringLiteral("Macintosh HD"), QStringLiteral("/"), QStringLiteral("sb-drive"), QStringLiteral("locations")));

    // Discover mounted external volumes cleanly
    for (const QStorageInfo &vol : QStorageInfo::mountedVolumes()) {
        if (!vol.isValid() || !vol.isReady())
            continue;
        const QString root = vol.rootPath();
        if (root.startsWith(QLatin1String("/run/media/")) || root.startsWith(QLatin1String("/mnt/"))) {
            const QString label = vol.name().isEmpty() ? QFileInfo(root).fileName() : vol.name();
            m_sidebarLocations.append(makeSidebarItem(label, root, QStringLiteral("sb-drive"), QStringLiteral("locations")));
        }
    }
    m_sidebarLocations.append(makeSidebarItem(QStringLiteral("Trash"), QStringLiteral("trash://"), QStringLiteral("sb-trash"), QStringLiteral("locations")));

    emit sidebarChanged();
}

QVariantList FinderBackend::pathSegments() const {
    QVariantList out;
    const QString cur = currentPath();
    if (cur == QLatin1String("recents://")) {
        out.append(QVariantMap{{QStringLiteral("label"), QStringLiteral("Recents")}, {QStringLiteral("path"), cur}, {QStringLiteral("icon"), QStringLiteral("sb-recents")}});
        return out;
    }
    if (cur == QLatin1String("trash://")) {
        out.append(QVariantMap{{QStringLiteral("label"), QStringLiteral("Trash")}, {QStringLiteral("path"), cur}, {QStringLiteral("icon"), QStringLiteral("sb-trash")}});
        return out;
    }
    if (cur.startsWith(QLatin1String("tag://"))) {
        out.append(QVariantMap{{QStringLiteral("label"), titleForPath(cur)}, {QStringLiteral("path"), cur}, {QStringLiteral("icon"), QStringLiteral("tag")}});
        return out;
    }

    out.append(QVariantMap{{QStringLiteral("label"), QStringLiteral("Macintosh HD")}, {QStringLiteral("path"), QStringLiteral("/")}, {QStringLiteral("icon"), QStringLiteral("sb-drive")}});
    if (cur == QLatin1String("/"))
        return out;

    const QStringList parts = cur.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    QString accum;
    for (const QString &part : parts) {
        accum += QLatin1Char('/') + part;
        out.append(QVariantMap{
            {QStringLiteral("label"), part},
            {QStringLiteral("path"), accum},
            {QStringLiteral("icon"), QStringLiteral("folder")},
        });
    }
    return out;
}

QString FinderBackend::statusText() const {
    const int total = m_model->rowCount();
    const int sel = m_selectedPaths.size();

    QString countPart;
    if (sel > 0)
        countPart = QStringLiteral("%1 of %2 selected").arg(sel).arg(total);
    else
        countPart = QStringLiteral("%1 %2").arg(total).arg(total == 1 ? QStringLiteral("item") : QStringLiteral("items"));

    const QString storageTarget = isVirtual() ? QDir::homePath() : currentPath();
    const QStorageInfo storage(storageTarget);
    if (storage.isValid() && storage.bytesAvailable() > 0)
        return QStringLiteral("%1, %2 available").arg(countPart, FileModel::formatBytes(storage.bytesAvailable()));
    return countPart;
}

void FinderBackend::openPath(const QString &path) {
    if (path.isEmpty())
        return;
    if (path.startsWith(QLatin1String("recents://")) ||
        path.startsWith(QLatin1String("trash://")) ||
        path.startsWith(QLatin1String("tag://"))) {
        navigateTo(path);
        return;
    }
    QFileInfo fi(path);
    if (!fi.exists()) {
        showToast(QStringLiteral("Item no longer exists."));
        return;
    }
    if (fi.isDir()) {
        navigateTo(fi.absoluteFilePath());
        return;
    }
    if (m_chooserMode) {
        emit fileActivatedInChooser(fi.absoluteFilePath());
        return;
    }
    if (isArchivePath(fi.absoluteFilePath())) {
        extractArchiveAsync(fi.absoluteFilePath());
        return;
    }
    if (!QDesktopServices::openUrl(QUrl::fromLocalFile(fi.absoluteFilePath()))) {
        QProcess::startDetached(QStringLiteral("xdg-open"), {fi.absoluteFilePath()});
    }
}

void FinderBackend::openInTerminal(const QString &dirPath) {
    QString target = dirPath.isEmpty() ? currentPath() : dirPath;
    if (isVirtual() || !QFileInfo(target).isDir())
        target = QDir::homePath();

    // Respect Omarchy's terminal launcher, falling back cleanly to common terminals.
    if (!QStandardPaths::findExecutable(QStringLiteral("xdg-terminal-exec")).isEmpty()) {
        QProcess::startDetached(QStringLiteral("xdg-terminal-exec"), {}, target);
        return;
    }
    for (const QString &term : {QStringLiteral("ghostty"), QStringLiteral("alacritty"), QStringLiteral("kitty"), QStringLiteral("foot")}) {
        if (!QStandardPaths::findExecutable(term).isEmpty()) {
            QProcess::startDetached(term, {}, target);
            return;
        }
    }
    showToast(QStringLiteral("No terminal emulator found."));
}

QString FinderBackend::uniqueTargetPath(const QString &dir, const QString &baseName, const QString &ext, bool addCopySuffix) const {
    const QString suffix = ext.isEmpty() ? QString() : (QLatin1Char('.') + ext);
    QString candidate = dir + QLatin1Char('/') + baseName + (addCopySuffix ? QStringLiteral(" copy") : QString()) + suffix;
    if (!QFileInfo::exists(candidate))
        return candidate;
    for (int n = 2; n < 10000; ++n) {
        candidate = dir + QLatin1Char('/') + baseName +
                    (addCopySuffix ? QStringLiteral(" copy %1").arg(n) : QStringLiteral(" %1").arg(n)) + suffix;
        if (!QFileInfo::exists(candidate))
            return candidate;
    }
    return {};
}

QString FinderBackend::createNewFolder(const QString &baseName) {
    if (isVirtual()) {
        showToast(QStringLiteral("Cannot create a folder in this view."));
        return {};
    }
    const QString clean = baseName.trimmed().isEmpty() ? QStringLiteral("untitled folder") : baseName.trimmed();
    const QString target = uniqueTargetPath(currentPath(), clean, QString(), false);
    if (target.isEmpty() || !QDir().mkdir(target)) {
        showToast(QStringLiteral("Could not create folder."));
        return {};
    }
    m_model->reload();
    selectOnly(target);
    return target;
}

bool FinderBackend::renamePath(const QString &oldPath, const QString &newName) {
    const QString trimmed = newName.trimmed();
    if (trimmed.isEmpty() || trimmed.contains(QLatin1Char('/')) || trimmed == QLatin1String(".") || trimmed == QLatin1String("..")) {
        showToast(QStringLiteral("Invalid file name."));
        return false;
    }
    QFileInfo fi(oldPath);
    if (!fi.exists() && !fi.isSymLink())
        return false;
    const QString target = fi.absolutePath() + QLatin1Char('/') + trimmed;
    if (target == oldPath)
        return true;
    if (QFileInfo::exists(target)) {
        showToast(QStringLiteral("\"%1\" already exists.").arg(trimmed));
        return false;
    }
    if (!QFile::rename(oldPath, target)) {
        showToast(QStringLiteral("Could not rename \"%1\".").arg(fi.fileName()));
        return false;
    }
    if (m_tagStore)
        m_tagStore->pathMoved(oldPath, target);

    m_undoStack.append(UndoRecord{UndoRecord::Rename, {{target, oldPath}}, {}});
    emit undoChanged();

    m_model->reload();
    if (m_viewMode == 2)
        rebuildColumns();
    selectOnly(target);
    return true;
}

bool FinderBackend::copyRecursively(const QString &src, const QString &dst) const {
    QFileInfo sfi(src);
    if (sfi.isSymLink())
        return QFile::link(sfi.symLinkTarget(), dst);
    if (!sfi.isDir())
        return QFile::copy(src, dst);

    if (!QDir().mkpath(dst))
        return false;
    QDir sdir(src);
    const QFileInfoList entries = sdir.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
    for (const QFileInfo &child : entries) {
        if (!copyRecursively(child.absoluteFilePath(), dst + QLatin1Char('/') + child.fileName()))
            return false;
    }
    return true;
}

bool FinderBackend::movePath(const QString &src, const QString &dst) const {
    if (QFile::rename(src, dst))
        return true;
    // Cross-filesystem move fallback: copy then remove original.
    if (!copyRecursively(src, dst))
        return false;
    QFileInfo fi(src);
    if (fi.isDir() && !fi.isSymLink())
        return QDir(src).removeRecursively();
    return QFile::remove(src);
}

bool FinderBackend::duplicatePaths(const QStringList &paths) {
    if (paths.isEmpty())
        return false;
    QString lastCreated;
    for (const QString &p : paths) {
        QFileInfo fi(p);
        if (!fi.exists())
            continue;
        const QString base = fi.isDir() ? fi.fileName() : fi.completeBaseName();
        const QString ext = fi.isDir() ? QString() : fi.suffix();
        const QString dst = uniqueTargetPath(fi.absolutePath(), base, ext, true);
        if (!dst.isEmpty() && copyRecursively(p, dst))
            lastCreated = dst;
    }
    if (lastCreated.isEmpty()) {
        showToast(QStringLiteral("Could not duplicate selection."));
        return false;
    }
    m_model->reload();
    selectOnly(lastCreated);
    return true;
}

bool FinderBackend::compressPaths(const QStringList &paths) {
    if (paths.isEmpty() || isVirtual())
        return false;
    QFileInfo first(paths.first());
    const QString parentDir = first.absolutePath();
    const QString baseName = paths.size() == 1 ? (first.isDir() ? first.fileName() : first.completeBaseName()) : QStringLiteral("Archive");
    const QString zipTarget = uniqueTargetPath(parentDir, baseName, QStringLiteral("zip"), false);
    if (zipTarget.isEmpty())
        return false;

    QStringList relNames;
    for (const QString &p : paths)
        relNames.append(QFileInfo(p).fileName());

    bool ok = false;
    if (!QStandardPaths::findExecutable(QStringLiteral("zip")).isEmpty()) {
        QProcess proc;
        proc.setWorkingDirectory(parentDir);
        QStringList args{QStringLiteral("-qr"), zipTarget};
        args.append(relNames);
        proc.start(QStringLiteral("zip"), args);
        ok = proc.waitForFinished(15000) && proc.exitCode() == 0;
    } else {
        QProcess proc;
        proc.setWorkingDirectory(parentDir);
        QStringList args{QStringLiteral("-m"), QStringLiteral("zipfile"), QStringLiteral("-c"), zipTarget};
        args.append(relNames);
        proc.start(QStringLiteral("python3"), args);
        ok = proc.waitForFinished(15000) && proc.exitCode() == 0;
    }

    if (!ok) {
        showToast(QStringLiteral("Compression failed."));
        return false;
    }
    m_model->reload();
    selectOnly(zipTarget);
    showToast(QStringLiteral("Created %1").arg(QFileInfo(zipTarget).fileName()));
    return true;
}

bool FinderBackend::isArchivePath(const QString &path) const {
    if (path.isEmpty())
        return false;
    const QFileInfo fi(path);
    if (fi.isDir())
        return false;
    const QString lower = fi.fileName().toLower();
    static const QStringList kArchiveExts = {
        QStringLiteral(".zip"),
        QStringLiteral(".tar"),
        QStringLiteral(".tar.gz"),
        QStringLiteral(".tgz"),
        QStringLiteral(".tar.xz"),
        QStringLiteral(".txz"),
        QStringLiteral(".tar.bz2"),
        QStringLiteral(".tbz2"),
        QStringLiteral(".tar.zst"),
        QStringLiteral(".tzst"),
        QStringLiteral(".7z"),
        QStringLiteral(".rar"),
    };
    for (const QString &ext : kArchiveExts) {
        if (lower.endsWith(ext) && lower.size() > ext.size())
            return true;
    }
    return false;
}

namespace {

QString archiveBaseStem(const QString &fileName) {
    const QString lower = fileName.toLower();
    static const QStringList kCompound = {
        QStringLiteral(".tar.gz"),
        QStringLiteral(".tar.xz"),
        QStringLiteral(".tar.bz2"),
        QStringLiteral(".tar.zst"),
    };
    for (const QString &ext : kCompound) {
        if (lower.endsWith(ext))
            return fileName.left(fileName.size() - ext.size());
    }
    const int dot = fileName.lastIndexOf(QLatin1Char('.'));
    return dot > 0 ? fileName.left(dot) : fileName;
}

QString extractArchiveWork(const QString &archivePath, QString *errorOut) {
    const QFileInfo fi(archivePath);
    if (!fi.exists() || fi.isDir()) {
        if (errorOut) *errorOut = QStringLiteral("Archive not found.");
        return {};
    }

    const QString parentDir = fi.absolutePath();
    const QString stageName = QStringLiteral(".tahoe-extract-%1").arg(QRandomGenerator::global()->generate(), 8, 16, QLatin1Char('0'));
    const QString stageDir = QDir(parentDir).filePath(stageName);
    if (!QDir().mkpath(stageDir)) {
        if (errorOut) *errorOut = QStringLiteral("Cannot write to folder.");
        return {};
    }

    bool ok = false;
    const QString lower = fi.fileName().toLower();
    const QString bsdtar = QStandardPaths::findExecutable(QStringLiteral("bsdtar"));
    const QString unzip = QStandardPaths::findExecutable(QStringLiteral("unzip"));
    const QString sevenZ = QStandardPaths::findExecutable(QStringLiteral("7z"));

    auto runTool = [&](const QString &bin, const QStringList &args) {
        QProcess proc;
        proc.setWorkingDirectory(stageDir);
        proc.start(bin, args);
        return proc.waitForFinished(120000) && proc.exitStatus() == QProcess::NormalExit && proc.exitCode() == 0;
    };

    if (lower.endsWith(QLatin1String(".7z")) || lower.endsWith(QLatin1String(".rar"))) {
        if (!sevenZ.isEmpty())
            ok = runTool(sevenZ, {QStringLiteral("x"), QStringLiteral("-y"), QStringLiteral("-o") + stageDir, fi.absoluteFilePath()});
        if (!ok && !bsdtar.isEmpty())
            ok = runTool(bsdtar, {QStringLiteral("-xf"), fi.absoluteFilePath(), QStringLiteral("-C"), stageDir});
    } else {
        if (!bsdtar.isEmpty())
            ok = runTool(bsdtar, {QStringLiteral("-xf"), fi.absoluteFilePath(), QStringLiteral("-C"), stageDir});
        if (!ok && lower.endsWith(QLatin1String(".zip")) && !unzip.isEmpty())
            ok = runTool(unzip, {QStringLiteral("-o"), QStringLiteral("-q"), fi.absoluteFilePath(), QStringLiteral("-d"), stageDir});
        if (!ok && !sevenZ.isEmpty())
            ok = runTool(sevenZ, {QStringLiteral("x"), QStringLiteral("-y"), QStringLiteral("-o") + stageDir, fi.absoluteFilePath()});
    }

    if (!ok) {
        QDir(stageDir).removeRecursively();
        if (errorOut) *errorOut = QStringLiteral("Could not extract %1.").arg(fi.fileName());
        return {};
    }

    // Ignore macOS resource-fork metadata folder when checking single-root promotion.
    QDir sdir(stageDir);
    const QFileInfoList entries = sdir.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden);
    QFileInfoList realEntries;
    for (const QFileInfo &e : entries) {
        if (e.fileName() == QLatin1String("__MACOSX") && entries.size() > 1)
            continue;
        realEntries.append(e);
    }

    auto uniqueDest = [&](const QString &base, const QString &ext) {
        QString cand = ext.isEmpty() ? QDir(parentDir).filePath(base) : QDir(parentDir).filePath(base + QLatin1Char('.') + ext);
        if (!QFileInfo::exists(cand))
            return cand;
        for (int i = 2; i < 1000; ++i) {
            cand = ext.isEmpty()
                ? QDir(parentDir).filePath(QStringLiteral("%1 %2").arg(base).arg(i))
                : QDir(parentDir).filePath(QStringLiteral("%1 %2.%3").arg(base).arg(i).arg(ext));
            if (!QFileInfo::exists(cand))
                return cand;
        }
        return QString();
    };

    QString finalPath;
    if (realEntries.size() == 1) {
        const QFileInfo single = realEntries.first();
        const QString base = single.isDir() ? single.fileName() : single.completeBaseName();
        const QString ext = single.isDir() ? QString() : single.suffix();
        finalPath = uniqueDest(base, ext);
        if (finalPath.isEmpty() || !QDir().rename(single.absoluteFilePath(), finalPath)) {
            QDir(stageDir).removeRecursively();
            if (errorOut) *errorOut = QStringLiteral("Could not move extracted item.");
            return {};
        }
        QDir(stageDir).removeRecursively();
    } else {
        const QString stem = archiveBaseStem(fi.fileName());
        finalPath = uniqueDest(stem.isEmpty() ? QStringLiteral("Extracted") : stem, QString());
        if (finalPath.isEmpty() || !QDir().rename(stageDir, finalPath)) {
            QDir(stageDir).removeRecursively();
            if (errorOut) *errorOut = QStringLiteral("Could not create extracted folder.");
            return {};
        }
    }

    return finalPath;
}

} // namespace

bool FinderBackend::extractArchive(const QString &archivePath) {
    QString err;
    const QString created = extractArchiveWork(archivePath, &err);
    if (created.isEmpty()) {
        showToast(err.isEmpty() ? QStringLiteral("Extraction failed.") : err);
        return false;
    }
    m_model->reload();
    selectOnly(created);
    showToast(QStringLiteral("Extracted to %1").arg(QFileInfo(created).fileName()));
    return true;
}

void FinderBackend::extractArchiveAsync(const QString &archivePath) {
    const QFileInfo fi(archivePath);
    if (!fi.exists() || fi.isDir())
        return;
    showToast(QStringLiteral("Extracting %1…").arg(fi.fileName()));

    QPointer<FinderBackend> self(this);
    const QString absPath = fi.absoluteFilePath();
    (void)QtConcurrent::run([self, absPath]() {
        QString err;
        const QString created = extractArchiveWork(absPath, &err);
        if (!self)
            return;
        QMetaObject::invokeMethod(
            self,
            [self, created, err]() {
                if (!self)
                    return;
                if (created.isEmpty()) {
                    self->showToast(err.isEmpty() ? QStringLiteral("Extraction failed.") : err);
                    return;
                }
                self->m_model->reload();
                self->selectOnly(created);
                self->showToast(QStringLiteral("Extracted to %1").arg(QFileInfo(created).fileName()));
            },
            Qt::QueuedConnection);
    });
}

bool FinderBackend::hasClipboard() const {
    if (!m_clipboardPaths.isEmpty())
        return true;
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        if (const QMimeData *md = cb->mimeData())
            return md->hasUrls();
    }
    return false;
}

void FinderBackend::copyToClipboard(const QStringList &paths, bool cut) {
    if (paths.isEmpty())
        return;
    m_clipboardPaths = paths;
    m_clipboardCut = cut;

    if (QClipboard *cb = QGuiApplication::clipboard()) {
        auto *md = new QMimeData();
        QList<QUrl> urls;
        QByteArray gnomePayload = cut ? "cut\n" : "copy\n";
        for (const QString &p : paths) {
            const QUrl u = QUrl::fromLocalFile(p);
            urls.append(u);
            gnomePayload += u.toEncoded() + "\n";
        }
        md->setUrls(urls);
        md->setData(QStringLiteral("x-special/gnome-copied-files"), gnomePayload);
        cb->setMimeData(md);
    }
    emit clipboardChanged();
    showToast(cut ? QStringLiteral("Cut %1 %2").arg(paths.size()).arg(paths.size() == 1 ? QStringLiteral("item") : QStringLiteral("items"))
                  : QStringLiteral("Copied %1 %2").arg(paths.size()).arg(paths.size() == 1 ? QStringLiteral("item") : QStringLiteral("items")));
}

bool FinderBackend::pasteFromClipboard() {
    if (isVirtual()) {
        showToast(QStringLiteral("Cannot paste into this view."));
        return false;
    }
    QStringList sources = m_clipboardPaths;
    bool isCut = m_clipboardCut;
    if (sources.isEmpty()) {
        if (QClipboard *cb = QGuiApplication::clipboard()) {
            if (const QMimeData *md = cb->mimeData()) {
                for (const QUrl &u : md->urls()) {
                    if (u.isLocalFile())
                        sources.append(u.toLocalFile());
                }
            }
        }
    }
    if (sources.isEmpty())
        return false;

    const QString destDir = currentPath();
    QString lastPasted;
    for (const QString &src : sources) {
        QFileInfo fi(src);
        if (!fi.exists())
            continue;
        if (isCut && fi.absolutePath() == destDir)
            continue;
        const QString base = fi.isDir() ? fi.fileName() : fi.completeBaseName();
        const QString ext = fi.isDir() ? QString() : fi.suffix();
        QString dst = destDir + QLatin1Char('/') + fi.fileName();
        if (QFileInfo::exists(dst))
            dst = uniqueTargetPath(destDir, base, ext, true);

        const bool ok = isCut ? movePath(src, dst) : copyRecursively(src, dst);
        if (ok) {
            if (isCut && m_tagStore)
                m_tagStore->pathMoved(src, dst);
            lastPasted = dst;
        }
    }
    if (isCut) {
        m_clipboardPaths.clear();
        m_clipboardCut = false;
        emit clipboardChanged();
    }
    if (lastPasted.isEmpty())
        return false;
    m_model->reload();
    selectOnly(lastPasted);
    return true;
}

void FinderBackend::copyPathString(const QString &path) {
    if (path.isEmpty())
        return;
    if (QClipboard *cb = QGuiApplication::clipboard())
        cb->setText(path);
    showToast(QStringLiteral("Path copied to clipboard"));
}

bool FinderBackend::moveToTrash(const QStringList &paths) {
    if (paths.isEmpty())
        return false;

    const QString trashBase = trashBaseDir();
    const QString filesDir = trashBase + QStringLiteral("/files");
    const QString infoDir = trashBase + QStringLiteral("/info");
    QDir().mkpath(filesDir);
    QDir().mkpath(infoDir);

    UndoRecord undo;
    undo.type = UndoRecord::Trash;

    for (const QString &src : paths) {
        QFileInfo fi(src);
        if (!fi.exists() && !fi.isSymLink())
            continue;

        const QString base = fi.isDir() ? fi.fileName() : fi.completeBaseName();
        const QString ext = fi.isDir() ? QString() : fi.suffix();
        const QString dst = uniqueTargetPath(filesDir, base, ext, false);
        if (dst.isEmpty())
            continue;

        const QString trashedName = QFileInfo(dst).fileName();
        const QString infoPath = infoDir + QLatin1Char('/') + trashedName + QStringLiteral(".trashinfo");

        QSaveFile infoFile(infoPath);
        infoFile.setDirectWriteFallback(false);
        if (infoFile.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            const QByteArray body =
                "[Trash Info]\nPath=" + QUrl::toPercentEncoding(fi.absoluteFilePath(), "/") +
                "\nDeletionDate=" + QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-ddTHH:mm:ss")).toUtf8() + "\n";
            infoFile.write(body);
            infoFile.commit();
        }

        if (movePath(src, dst)) {
            undo.moves.append({dst, fi.absoluteFilePath()});
            undo.trashInfoFiles.append(infoPath);
            if (m_tagStore)
                m_tagStore->pathRemoved(src);
        } else {
            QFile::remove(infoPath);
        }
    }

    if (undo.moves.isEmpty()) {
        showToast(QStringLiteral("Could not move to Trash."));
        return false;
    }

    m_undoStack.append(undo);
    emit undoChanged();
    clearSelection();
    m_model->reload();
    if (m_viewMode == 2)
        rebuildColumns();
    showToast(QStringLiteral("Moved %1 %2 to Trash").arg(undo.moves.size()).arg(undo.moves.size() == 1 ? QStringLiteral("item") : QStringLiteral("items")));
    return true;
}

bool FinderBackend::restoreFromTrash(const QStringList &paths) {
    if (paths.isEmpty())
        return false;
    const QString infoDir = trashBaseDir() + QStringLiteral("/info");
    int restored = 0;
    for (const QString &trashedPath : paths) {
        const QString fname = QFileInfo(trashedPath).fileName();
        const QString infoPath = infoDir + QLatin1Char('/') + fname + QStringLiteral(".trashinfo");
        QString origPath = QDir::homePath() + QLatin1Char('/') + fname;
        QFile inf(infoPath);
        if (inf.open(QIODevice::ReadOnly | QIODevice::Text)) {
            while (!inf.atEnd()) {
                const QString line = QString::fromUtf8(inf.readLine()).trimmed();
                if (line.startsWith(QLatin1String("Path="))) {
                    origPath = QUrl::fromPercentEncoding(line.mid(5).toUtf8());
                    break;
                }
            }
        }
        QDir().mkpath(QFileInfo(origPath).absolutePath());
        QString dst = origPath;
        if (QFileInfo::exists(dst)) {
            QFileInfo ofi(origPath);
            dst = uniqueTargetPath(ofi.absolutePath(), ofi.isDir() ? ofi.fileName() : ofi.completeBaseName(),
                                   ofi.isDir() ? QString() : ofi.suffix(), true);
        }
        if (movePath(trashedPath, dst)) {
            QFile::remove(infoPath);
            ++restored;
        }
    }
    m_model->reload();
    clearSelection();
    if (restored > 0)
        showToast(QStringLiteral("Put back %1 %2").arg(restored).arg(restored == 1 ? QStringLiteral("item") : QStringLiteral("items")));
    return restored > 0;
}

bool FinderBackend::emptyTrash() {
    const QString filesDir = trashBaseDir() + QStringLiteral("/files");
    const QString infoDir = trashBaseDir() + QStringLiteral("/info");
    for (const QString &dirPath : {filesDir, infoDir}) {
        QDir d(dirPath);
        for (const QFileInfo &fi : d.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System)) {
            if (fi.isDir() && !fi.isSymLink())
                QDir(fi.absoluteFilePath()).removeRecursively();
            else
                QFile::remove(fi.absoluteFilePath());
        }
    }
    m_model->reload();
    clearSelection();
    showToast(QStringLiteral("Trash emptied"));
    return true;
}

bool FinderBackend::undoLastAction() {
    if (m_undoStack.isEmpty())
        return false;
    const UndoRecord rec = m_undoStack.takeLast();
    emit undoChanged();

    bool anyOk = false;
    for (const auto &mv : rec.moves) {
        QDir().mkpath(QFileInfo(mv.second).absolutePath());
        if (movePath(mv.first, mv.second)) {
            if (m_tagStore)
                m_tagStore->pathMoved(mv.first, mv.second);
            anyOk = true;
        }
    }
    for (const QString &inf : rec.trashInfoFiles)
        QFile::remove(inf);

    m_model->reload();
    if (m_viewMode == 2)
        rebuildColumns();
    if (anyOk)
        showToast(rec.type == UndoRecord::Trash ? QStringLiteral("Restored from Trash") : QStringLiteral("Undo rename"));
    return anyOk;
}

void FinderBackend::toggleTagOnPaths(const QStringList &paths, const QString &tagId) {
    if (!m_tagStore)
        return;
    for (const QString &p : paths)
        m_tagStore->toggleTag(p, tagId);
}

void FinderBackend::setFolderColorOnPath(const QString &path, const QString &colorId) {
    if (!m_tagStore)
        return;
    m_tagStore->setFolderColor(path, colorId);
}

QString FinderBackend::tagColorHex(const QString &tagId) const {
    return TagStore::colorHexForId(tagId);
}

void FinderBackend::minimizeWindow() {
    const QString cfg = qEnvironmentVariable("XDG_CONFIG_HOME");
    const QString base = cfg.isEmpty() ? QDir::homePath() + QStringLiteral("/.config") : cfg;
    const QString snap = base + QStringLiteral("/omarchy/bin/macos-window-snap");
    if (QFileInfo::exists(snap))
        QProcess::startDetached(snap, {QStringLiteral("minimize")});
}

void FinderBackend::zoomWindow() {
    const QString cfg = qEnvironmentVariable("XDG_CONFIG_HOME");
    const QString base = cfg.isEmpty() ? QDir::homePath() + QStringLiteral("/.config") : cfg;
    const QString snap = base + QStringLiteral("/omarchy/bin/macos-window-snap");
    if (QFileInfo::exists(snap))
        QProcess::startDetached(snap, {QStringLiteral("zoom")});
}

void FinderBackend::newFinderWindow(const QString &path) {
    const QString target = path.isEmpty() ? currentPath() : path;
    QProcess::startDetached(QCoreApplication::applicationFilePath(), {target});
}

void FinderBackend::showToast(const QString &msg) {
    m_toastMessage = msg;
    emit toastChanged();
    m_toastTimer.start();
}
