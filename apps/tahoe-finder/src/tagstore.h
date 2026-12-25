#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>

// Persistent macOS Finder tags & Tahoe custom folder tint colors.
class TagStore : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList availableTags READ availableTags CONSTANT)

public:
    explicit TagStore(QObject *parent = nullptr);
    explicit TagStore(const QString &storePath, QObject *parent = nullptr);

    QVariantList availableTags() const;

    QStringList tagsForPath(const QString &path) const;
    QStringList pathsWithTag(const QString &tagId) const;
    void toggleTag(const QString &path, const QString &tagId);
    void clearTags(const QString &path);

    QString folderColor(const QString &path) const;
    void setFolderColor(const QString &path, const QString &colorId);

    void pathMoved(const QString &oldPath, const QString &newPath);
    void pathRemoved(const QString &path);

    static QString colorHexForId(const QString &id);

signals:
    void changed();

private:
    void load();
    void save() const;
    static QString defaultStorePath();

    QString m_storePath;
    QHash<QString, QStringList> m_tags;
    QHash<QString, QString> m_folderColors;
};
