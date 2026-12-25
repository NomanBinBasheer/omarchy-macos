#pragma once

#include <QAbstractListModel>
#include <QDateTime>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QSet>
#include <QTimer>
#include <QVector>

class TagStore;

struct FileRow {
    QString name;
    QString path;
    bool isDir = false;
    bool isSymlink = false;
    bool isHidden = false;
    qint64 size = 0;
    QString sizeText;
    qint64 modifiedMs = 0;
    QString modifiedText;
    QString createdText;
    QString kind;
    QString mediaType;
    QString thumbUrl;
    QString smallThumbUrl;
    QStringList tags;
    QString folderColor;
    int indentLevel = 0;
    bool isExpanded = false;
    QString permissions;
    bool matchesFilter = true;
};

// High-performance directory & virtual-view file list model with live fs watching,
// natural macOS sorting, List View inline folder expansion, search filtering, and tags.
class FileModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString currentPath READ currentPath NOTIFY currentPathChanged)
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    Q_PROPERTY(QString sortBy READ sortBy WRITE setSortBy NOTIFY sortChanged)
    Q_PROPERTY(bool sortAscending READ sortAscending WRITE setSortAscending NOTIFY sortChanged)
    Q_PROPERTY(bool foldersFirst READ foldersFirst WRITE setFoldersFirst NOTIFY sortChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY sortChanged)
    Q_PROPERTY(QString searchQuery READ searchQuery WRITE setSearchQuery NOTIFY searchQueryChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY errorMessageChanged)
    Q_PROPERTY(bool enableInlineExpansion READ enableInlineExpansion WRITE setEnableInlineExpansion NOTIFY expansionChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        PathRole,
        IsDirRole,
        IsSymlinkRole,
        IsHiddenRole,
        SizeRole,
        SizeTextRole,
        ModifiedMsRole,
        ModifiedTextRole,
        CreatedTextRole,
        KindRole,
        MediaTypeRole,
        ThumbUrlRole,
        SmallThumbUrlRole,
        TagsRole,
        FolderColorRole,
        IndentLevelRole,
        IsExpandedRole,
        PermissionsRole,
        MatchesFilterRole
    };

    explicit FileModel(TagStore *tagStore, QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString currentPath() const { return m_currentPath; }
    void setPath(const QString &path);
    void reload();

    QString sortBy() const { return m_sortBy; }
    void setSortBy(const QString &field);

    bool sortAscending() const { return m_sortAscending; }
    void setSortAscending(bool asc);

    bool foldersFirst() const { return m_foldersFirst; }
    void setFoldersFirst(bool first);

    bool showHidden() const { return m_showHidden; }
    void setShowHidden(bool show);

    QString searchQuery() const { return m_searchQuery; }
    void setSearchQuery(const QString &q);

    bool enableInlineExpansion() const { return m_enableInlineExpansion; }
    void setEnableInlineExpansion(bool enable);

    QString errorMessage() const { return m_errorMessage; }

    Q_INVOKABLE void toggleExpand(const QString &dirPath);
    Q_INVOKABLE int indexOfPath(const QString &path) const;
    Q_INVOKABLE QVariantMap get(int index) const;
    Q_INVOKABLE QString pathAt(int index) const;
    Q_INVOKABLE QStringList allPaths() const;

    void setFileFilter(const QStringList &globs, const QStringList &mimes, bool directoriesOnly);
    void clearFileFilter();
    bool matchesPath(const QString &path, bool isDir) const;

    static QString formatBytes(qint64 bytes);
    static QString formatMacDate(const QDateTime &dt);
    static QString kindForFile(const QFileInfo &fi, const QString &mediaType);
    static QString permissionsString(const QFileInfo &fi);

signals:
    void currentPathChanged();
    void countChanged();
    void sortChanged();
    void searchQueryChanged();
    void errorMessageChanged();
    void expansionChanged();

private:
    void populateDirectory(const QString &dirPath, int indent, QVector<FileRow> &out);
    void populateRecents(QVector<FileRow> &out);
    void populateTrash(QVector<FileRow> &out);
    void populateTag(const QString &tagId, QVector<FileRow> &out);
    FileRow buildRow(const QFileInfo &fi, int indent) const;
    void sortRows(QVector<FileRow> &rows) const;
    void rearmWatcher();

    TagStore *m_tagStore = nullptr;
    QString m_currentPath;
    QString m_sortBy = QStringLiteral("name");
    bool m_sortAscending = true;
    bool m_foldersFirst = false;
    bool m_showHidden = false;
    bool m_enableInlineExpansion = false;
    QString m_searchQuery;
    QString m_errorMessage;

    QSet<QString> m_expandedDirs;
    QVector<FileRow> m_rows;
    QFileSystemWatcher m_watcher;
    QTimer m_reloadDebounce;

    bool m_filterActive = false;
    bool m_directoriesOnly = false;
    QStringList m_filterGlobs;
    QStringList m_filterMimes;
};
