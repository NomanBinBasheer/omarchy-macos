#include "filemodel.h"
#include "tagstore.h"
#include "thumbprovider.h"

#include <QCollator>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QLocale>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QUrl>
#include <algorithm>

FileModel::FileModel(TagStore *tagStore, QObject *parent)
    : QAbstractListModel(parent)
    , m_tagStore(tagStore)
{
    m_reloadDebounce.setSingleShot(true);
    m_reloadDebounce.setInterval(120);
    connect(&m_reloadDebounce, &QTimer::timeout, this, &FileModel::reload);

    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this]() {
        m_reloadDebounce.start();
    });
    if (m_tagStore) {
        connect(m_tagStore, &TagStore::changed, this, [this]() {
            m_reloadDebounce.start();
        });
    }
}

int FileModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : m_rows.size();
}

QVariant FileModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_rows.size())
        return {};
    const FileRow &r = m_rows.at(index.row());
    switch (role) {
    case NameRole: return r.name;
    case PathRole: return r.path;
    case IsDirRole: return r.isDir;
    case IsSymlinkRole: return r.isSymlink;
    case IsHiddenRole: return r.isHidden;
    case SizeRole: return r.size;
    case SizeTextRole: return r.sizeText;
    case ModifiedMsRole: return r.modifiedMs;
    case ModifiedTextRole: return r.modifiedText;
    case CreatedTextRole: return r.createdText;
    case KindRole: return r.kind;
    case MediaTypeRole: return r.mediaType;
    case ThumbUrlRole: return r.thumbUrl;
    case SmallThumbUrlRole: return r.smallThumbUrl;
    case TagsRole: return r.tags;
    case FolderColorRole: return r.folderColor;
    case IndentLevelRole: return r.indentLevel;
    case IsExpandedRole: return r.isExpanded;
    case PermissionsRole: return r.permissions;
    case MatchesFilterRole: return r.matchesFilter;
    default: return {};
    }
}

QHash<int, QByteArray> FileModel::roleNames() const {
    return {
        {NameRole, "name"},
        {PathRole, "path"},
        {IsDirRole, "isDir"},
        {IsSymlinkRole, "isSymlink"},
        {IsHiddenRole, "isHidden"},
        {SizeRole, "size"},
        {SizeTextRole, "sizeText"},
        {ModifiedMsRole, "modifiedMs"},
        {ModifiedTextRole, "modifiedText"},
        {CreatedTextRole, "createdText"},
        {KindRole, "kind"},
        {MediaTypeRole, "mediaType"},
        {ThumbUrlRole, "thumbUrl"},
        {SmallThumbUrlRole, "smallThumbUrl"},
        {TagsRole, "tags"},
        {FolderColorRole, "folderColor"},
        {IndentLevelRole, "indentLevel"},
        {IsExpandedRole, "isExpanded"},
        {PermissionsRole, "permissions"},
        {MatchesFilterRole, "matchesFilter"},
    };
}

QString FileModel::formatBytes(qint64 bytes) {
    if (bytes < 0)
        return QStringLiteral("--");
    if (bytes < 1000)
        return QStringLiteral("%1 bytes").arg(bytes);
    const double kb = bytes / 1000.0;
    if (kb < 1000.0)
        return QStringLiteral("%1 KB").arg(qRound(kb));
    const double mb = kb / 1000.0;
    if (mb < 1000.0)
        return QStringLiteral("%1 MB").arg(mb, 0, 'f', mb < 10.0 ? 1 : 0);
    const double gb = mb / 1000.0;
    if (gb < 1000.0)
        return QStringLiteral("%1 GB").arg(gb, 0, 'f', gb < 10.0 ? 2 : 1);
    const double tb = gb / 1000.0;
    return QStringLiteral("%1 TB").arg(tb, 0, 'f', 2);
}

QString FileModel::formatMacDate(const QDateTime &dt) {
    if (!dt.isValid())
        return QStringLiteral("--");
    const QDate today = QDate::currentDate();
    const QString timeStr = dt.toString(QStringLiteral("h:mm AP"));
    if (dt.date() == today)
        return QStringLiteral("Today, %1").arg(timeStr);
    if (dt.date() == today.addDays(-1))
        return QStringLiteral("Yesterday, %1").arg(timeStr);
    return dt.toString(QStringLiteral("MMM d, yyyy 'at' h:mm AP"));
}

QString FileModel::kindForFile(const QFileInfo &fi, const QString &mediaType) {
    if (fi.isDir())
        return QStringLiteral("Folder");
    const QString ext = fi.suffix().toLower();
    if (ext == QLatin1String("png")) return QStringLiteral("PNG image");
    if (ext == QLatin1String("jpg") || ext == QLatin1String("jpeg")) return QStringLiteral("JPEG image");
    if (ext == QLatin1String("webp")) return QStringLiteral("WebP image");
    if (ext == QLatin1String("gif")) return QStringLiteral("GIF image");
    if (ext == QLatin1String("svg")) return QStringLiteral("SVG image");
    if (ext == QLatin1String("mp4")) return QStringLiteral("MPEG-4 movie");
    if (ext == QLatin1String("mov")) return QStringLiteral("QuickTime movie");
    if (ext == QLatin1String("mkv")) return QStringLiteral("Matroska video");
    if (ext == QLatin1String("webm")) return QStringLiteral("WebM video");
    if (ext == QLatin1String("mp3")) return QStringLiteral("MP3 audio");
    if (ext == QLatin1String("wav")) return QStringLiteral("WAV audio");
    if (ext == QLatin1String("flac")) return QStringLiteral("FLAC audio");
    if (ext == QLatin1String("pdf")) return QStringLiteral("PDF Document");
    if (ext == QLatin1String("md") || ext == QLatin1String("markdown")) return QStringLiteral("Markdown");
    if (ext == QLatin1String("json")) return QStringLiteral("JSON");
    if (ext == QLatin1String("zip")) return QStringLiteral("ZIP archive");
    if (ext == QLatin1String("gz") || ext == QLatin1String("tar") || ext == QLatin1String("xz")) return QStringLiteral("Archive");
    if (ext == QLatin1String("sh") || ext == QLatin1String("bash") || ext == QLatin1String("zsh")) return QStringLiteral("Shell Script");
    if (ext == QLatin1String("py")) return QStringLiteral("Python Source");
    if (ext == QLatin1String("js") || ext == QLatin1String("ts") || ext == QLatin1String("tsx") || ext == QLatin1String("jsx"))
        return QStringLiteral("Source Code");
    if (ext == QLatin1String("cpp") || ext == QLatin1String("h") || ext == QLatin1String("c") || ext == QLatin1String("qml"))
        return QStringLiteral("Source Code");
    if (ext == QLatin1String("txt")) return QStringLiteral("Plain Text");
    if (ext == QLatin1String("desktop")) return QStringLiteral("Application");
    if (mediaType == QLatin1String("image")) return QStringLiteral("Image");
    if (mediaType == QLatin1String("video")) return QStringLiteral("Video");
    if (mediaType == QLatin1String("audio")) return QStringLiteral("Audio");

    static const QMimeDatabase db;
    const QString comment = db.mimeTypeForFile(fi).comment();
    if (!comment.isEmpty())
        return comment.at(0).toUpper() + comment.mid(1);
    return QStringLiteral("Document");
}

QString FileModel::permissionsString(const QFileInfo &fi) {
    const QFile::Permissions p = fi.permissions();
    QString s;
    s.reserve(9);
    s += (p & QFile::ReadOwner) ? QLatin1Char('r') : QLatin1Char('-');
    s += (p & QFile::WriteOwner) ? QLatin1Char('w') : QLatin1Char('-');
    s += (p & QFile::ExeOwner) ? QLatin1Char('x') : QLatin1Char('-');
    s += (p & QFile::ReadGroup) ? QLatin1Char('r') : QLatin1Char('-');
    s += (p & QFile::WriteGroup) ? QLatin1Char('w') : QLatin1Char('-');
    s += (p & QFile::ExeGroup) ? QLatin1Char('x') : QLatin1Char('-');
    s += (p & QFile::ReadOther) ? QLatin1Char('r') : QLatin1Char('-');
    s += (p & QFile::WriteOther) ? QLatin1Char('w') : QLatin1Char('-');
    s += (p & QFile::ExeOther) ? QLatin1Char('x') : QLatin1Char('-');
    return s;
}

void FileModel::setPath(const QString &path) {
    QString normalized = path;
    if (!normalized.startsWith(QLatin1String("recents://")) &&
        !normalized.startsWith(QLatin1String("trash://")) &&
        !normalized.startsWith(QLatin1String("tag://"))) {
        if (normalized.startsWith(QLatin1String("~")))
            normalized = QDir::homePath() + normalized.mid(1);
        normalized = QDir::cleanPath(normalized);
        if (normalized.isEmpty())
            normalized = QDir::homePath();
    }
    if (normalized == m_currentPath)
        return;
    m_currentPath = normalized;
    m_expandedDirs.clear();
    emit currentPathChanged();
    reload();
    rearmWatcher();
}

void FileModel::setSortBy(const QString &field) {
    if (m_sortBy == field)
        return;
    m_sortBy = field;
    emit sortChanged();
    reload();
}

void FileModel::setSortAscending(bool asc) {
    if (m_sortAscending == asc)
        return;
    m_sortAscending = asc;
    emit sortChanged();
    reload();
}

void FileModel::setFoldersFirst(bool first) {
    if (m_foldersFirst == first)
        return;
    m_foldersFirst = first;
    emit sortChanged();
    reload();
}

void FileModel::setShowHidden(bool show) {
    if (m_showHidden == show)
        return;
    m_showHidden = show;
    emit sortChanged();
    reload();
}

void FileModel::setSearchQuery(const QString &q) {
    if (m_searchQuery == q)
        return;
    m_searchQuery = q;
    emit searchQueryChanged();
    reload();
}

void FileModel::setEnableInlineExpansion(bool enable) {
    if (m_enableInlineExpansion == enable)
        return;
    m_enableInlineExpansion = enable;
    if (!enable)
        m_expandedDirs.clear();
    emit expansionChanged();
    reload();
}

void FileModel::toggleExpand(const QString &dirPath) {
    if (!m_enableInlineExpansion || dirPath.isEmpty())
        return;
    if (m_expandedDirs.contains(dirPath))
        m_expandedDirs.remove(dirPath);
    else
        m_expandedDirs.insert(dirPath);
    reload();
    rearmWatcher();
}

FileRow FileModel::buildRow(const QFileInfo &fi, int indent) const {
    FileRow r;
    r.name = fi.fileName();
    r.path = fi.absoluteFilePath();
    r.isDir = fi.isDir();
    r.isSymlink = fi.isSymLink();
    r.isHidden = fi.isHidden() || r.name.startsWith(QLatin1Char('.'));
    r.size = r.isDir ? -1 : fi.size();
    r.sizeText = r.isDir ? QStringLiteral("--") : formatBytes(r.size);
    const QDateTime mdt = fi.lastModified();
    const QDateTime cdt = fi.birthTime().isValid() ? fi.birthTime() : mdt;
    r.modifiedMs = mdt.toMSecsSinceEpoch();
    r.modifiedText = formatMacDate(mdt);
    r.createdText = formatMacDate(cdt);
    r.mediaType = ThumbImageProvider::mediaTypeForPath(r.path, r.isDir);
    r.kind = kindForFile(fi, r.mediaType);
    r.tags = m_tagStore ? m_tagStore->tagsForPath(r.path) : QStringList{};
    r.folderColor = (r.isDir && m_tagStore) ? m_tagStore->folderColor(r.path) : QString{};
    r.indentLevel = indent;
    r.isExpanded = r.isDir && m_enableInlineExpansion && m_expandedDirs.contains(r.path);
    r.permissions = permissionsString(fi);
    r.matchesFilter = matchesPath(r.path, r.isDir);

    const QString b64Path = QString::fromLatin1(r.path.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
    r.thumbUrl = QStringLiteral("image://thumb/file?b64=%1&size=192&mtime=%2&color=%3")
                     .arg(b64Path)
                     .arg(r.modifiedMs)
                     .arg(r.folderColor);
    r.smallThumbUrl = QStringLiteral("image://thumb/file?b64=%1&size=48&mtime=%2&color=%3")
                          .arg(b64Path)
                          .arg(r.modifiedMs)
                          .arg(r.folderColor);
    return r;
}

void FileModel::sortRows(QVector<FileRow> &rows) const {
    QCollator collator;
    collator.setNumericMode(true);
    collator.setCaseSensitivity(Qt::CaseInsensitive);

    std::stable_sort(rows.begin(), rows.end(), [&](const FileRow &a, const FileRow &b) {
        if (m_foldersFirst && a.isDir != b.isDir)
            return a.isDir;
        int cmp = 0;
        if (m_sortBy == QLatin1String("modified")) {
            cmp = (a.modifiedMs < b.modifiedMs) ? -1 : (a.modifiedMs > b.modifiedMs ? 1 : 0);
        } else if (m_sortBy == QLatin1String("size")) {
            cmp = (a.size < b.size) ? -1 : (a.size > b.size ? 1 : 0);
        } else if (m_sortBy == QLatin1String("kind")) {
            cmp = collator.compare(a.kind, b.kind);
        }
        if (cmp == 0)
            cmp = collator.compare(a.name, b.name);
        return m_sortAscending ? (cmp < 0) : (cmp > 0);
    });
}

void FileModel::populateDirectory(const QString &dirPath, int indent, QVector<FileRow> &out) {
    QDir dir(dirPath);
    if (!dir.exists()) {
        if (indent == 0)
            m_errorMessage = QStringLiteral("Folder not found: %1").arg(dirPath);
        return;
    }
    if (!QFileInfo(dirPath).isReadable()) {
        if (indent == 0)
            m_errorMessage = QStringLiteral("You don't have permission to view this folder.");
        return;
    }

    QDir::Filters filters = QDir::AllEntries | QDir::NoDotAndDotDot | QDir::System;
    if (m_showHidden)
        filters |= QDir::Hidden;

    const QFileInfoList list = dir.entryInfoList(filters);
    QVector<FileRow> local;
    local.reserve(list.size());
    const QString qLower = m_searchQuery.trimmed().toLower();

    for (const QFileInfo &fi : list) {
        if (!qLower.isEmpty() && !fi.fileName().toLower().contains(qLower))
            continue;
        local.append(buildRow(fi, indent));
    }

    sortRows(local);
    for (const FileRow &r : local) {
        out.append(r);
        if (r.isExpanded && indent < 4 && qLower.isEmpty()) {
            populateDirectory(r.path, indent + 1, out);
        }
    }
}

void FileModel::populateRecents(QVector<FileRow> &out) {
    const QString home = QDir::homePath();
    const QStringList roots = {
        home + QStringLiteral("/Desktop"),
        home + QStringLiteral("/Documents"),
        home + QStringLiteral("/Downloads"),
        home + QStringLiteral("/Pictures"),
        home + QStringLiteral("/Videos"),
        home + QStringLiteral("/Music"),
    };
    const QString qLower = m_searchQuery.trimmed().toLower();
    QVector<FileRow> candidates;
    for (const QString &root : roots) {
        if (!QDir(root).exists())
            continue;
        QDirIterator it(root, QDir::Files | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
        int scanned = 0;
        while (it.hasNext() && scanned < 450) {
            const QString p = it.next();
            if (p.contains(QLatin1String("/.git/")) || p.contains(QLatin1String("/node_modules/")))
                continue;
            QFileInfo fi(p);
            if (!m_showHidden && fi.fileName().startsWith(QLatin1Char('.')))
                continue;
            if (!qLower.isEmpty() && !fi.fileName().toLower().contains(qLower))
                continue;
            candidates.append(buildRow(fi, 0));
            ++scanned;
        }
    }
    std::stable_sort(candidates.begin(), candidates.end(), [](const FileRow &a, const FileRow &b) {
        return a.modifiedMs > b.modifiedMs;
    });
    if (candidates.size() > 80)
        candidates.resize(80);
    out = std::move(candidates);
}

void FileModel::populateTrash(QVector<FileRow> &out) {
    const QString dataHome = qEnvironmentVariable("XDG_DATA_HOME");
    const QString base = dataHome.isEmpty() ? QDir::homePath() + QStringLiteral("/.local/share") : dataHome;
    const QString trashFiles = base + QStringLiteral("/Trash/files");
    QDir().mkpath(trashFiles);
    populateDirectory(trashFiles, 0, out);
}

void FileModel::populateTag(const QString &tagId, QVector<FileRow> &out) {
    if (!m_tagStore)
        return;
    const QString qLower = m_searchQuery.trimmed().toLower();
    const QStringList paths = m_tagStore->pathsWithTag(tagId);
    QVector<FileRow> local;
    for (const QString &p : paths) {
        QFileInfo fi(p);
        if (!fi.exists())
            continue;
        if (!qLower.isEmpty() && !fi.fileName().toLower().contains(qLower))
            continue;
        local.append(buildRow(fi, 0));
    }
    sortRows(local);
    out = std::move(local);
}

void FileModel::reload() {
    const QString prevErr = m_errorMessage;
    m_errorMessage.clear();

    QVector<FileRow> next;
    if (m_currentPath == QLatin1String("recents://")) {
        populateRecents(next);
    } else if (m_currentPath == QLatin1String("trash://")) {
        populateTrash(next);
    } else if (m_currentPath.startsWith(QLatin1String("tag://"))) {
        populateTag(m_currentPath.mid(6), next);
    } else if (!m_currentPath.isEmpty()) {
        populateDirectory(m_currentPath, 0, next);
    }

    beginResetModel();
    m_rows = std::move(next);
    endResetModel();
    emit countChanged();

    if (prevErr != m_errorMessage)
        emit errorMessageChanged();
}

void FileModel::rearmWatcher() {
    if (!m_watcher.directories().isEmpty())
        m_watcher.removePaths(m_watcher.directories());

    if (m_currentPath == QLatin1String("trash://")) {
        const QString dataHome = qEnvironmentVariable("XDG_DATA_HOME");
        const QString base = dataHome.isEmpty() ? QDir::homePath() + QStringLiteral("/.local/share") : dataHome;
        const QString trashFiles = base + QStringLiteral("/Trash/files");
        if (QDir(trashFiles).exists())
            m_watcher.addPath(trashFiles);
        return;
    }
    if (m_currentPath.startsWith(QLatin1String("recents://")) ||
        m_currentPath.startsWith(QLatin1String("tag://")))
        return;

    if (QDir(m_currentPath).exists())
        m_watcher.addPath(m_currentPath);
    for (const QString &exp : m_expandedDirs) {
        if (QDir(exp).exists())
            m_watcher.addPath(exp);
    }
}

int FileModel::indexOfPath(const QString &path) const {
    for (int i = 0; i < m_rows.size(); ++i) {
        if (m_rows.at(i).path == path)
            return i;
    }
    return -1;
}

QVariantMap FileModel::get(int index) const {
    if (index < 0 || index >= m_rows.size())
        return {};
    const FileRow &r = m_rows.at(index);
    return {
        {QStringLiteral("name"), r.name},
        {QStringLiteral("path"), r.path},
        {QStringLiteral("isDir"), r.isDir},
        {QStringLiteral("isSymlink"), r.isSymlink},
        {QStringLiteral("size"), r.size},
        {QStringLiteral("sizeText"), r.sizeText},
        {QStringLiteral("modifiedMs"), r.modifiedMs},
        {QStringLiteral("modifiedText"), r.modifiedText},
        {QStringLiteral("createdText"), r.createdText},
        {QStringLiteral("kind"), r.kind},
        {QStringLiteral("mediaType"), r.mediaType},
        {QStringLiteral("thumbUrl"), r.thumbUrl},
        {QStringLiteral("smallThumbUrl"), r.smallThumbUrl},
        {QStringLiteral("tags"), r.tags},
        {QStringLiteral("folderColor"), r.folderColor},
        {QStringLiteral("indentLevel"), r.indentLevel},
        {QStringLiteral("isExpanded"), r.isExpanded},
        {QStringLiteral("permissions"), r.permissions},
        {QStringLiteral("matchesFilter"), r.matchesFilter},
    };
}

void FileModel::setFileFilter(const QStringList &globs, const QStringList &mimes, bool directoriesOnly) {
    m_filterGlobs = globs;
    m_filterMimes = mimes;
    m_directoriesOnly = directoriesOnly;
    m_filterActive = directoriesOnly || !globs.isEmpty() || !mimes.isEmpty();
    reload();
}

void FileModel::clearFileFilter() {
    m_filterActive = false;
    m_directoriesOnly = false;
    m_filterGlobs.clear();
    m_filterMimes.clear();
    reload();
}

bool FileModel::matchesPath(const QString &path, bool isDir) const {
    if (!m_filterActive)
        return true;
    if (isDir)
        return true;
    if (m_directoriesOnly)
        return false;
    if (m_filterGlobs.isEmpty() && m_filterMimes.isEmpty())
        return true;

    const QString fileName = QFileInfo(path).fileName();
    for (const QString &glob : m_filterGlobs) {
        if (glob == QLatin1String("*") || glob == QLatin1String("*.*"))
            return true;
        const QRegularExpression re = QRegularExpression::fromWildcard(glob, Qt::CaseInsensitive);
        if (re.match(fileName).hasMatch())
            return true;
    }

    if (!m_filterMimes.isEmpty()) {
        static const QMimeDatabase mimeDb;
        const QMimeType mt = mimeDb.mimeTypeForFile(path, QMimeDatabase::MatchExtension);
        const QString mtName = mt.name();
        for (const QString &want : m_filterMimes) {
            if (want == QLatin1String("*/*") || want == QLatin1String("application/octet-stream"))
                return true;
            if (want.endsWith(QLatin1String("/*"))) {
                const QString prefix = want.left(want.size() - 1);
                if (mtName.startsWith(prefix, Qt::CaseInsensitive))
                    return true;
            } else if (mtName.compare(want, Qt::CaseInsensitive) == 0 || mt.inherits(want)) {
                return true;
            }
        }
    }
    return false;
}

QString FileModel::pathAt(int index) const {
    return (index >= 0 && index < m_rows.size()) ? m_rows.at(index).path : QString{};
}

QStringList FileModel::allPaths() const {
    QStringList out;
    out.reserve(m_rows.size());
    for (const FileRow &r : m_rows)
        out.append(r.path);
    return out;
}
