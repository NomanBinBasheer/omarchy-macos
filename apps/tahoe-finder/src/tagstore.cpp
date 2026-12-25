#include "tagstore.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QVariantMap>

namespace {
struct TagDef {
    const char *id;
    const char *label;
    const char *hex;
};

constexpr TagDef kTagDefs[] = {
    {"red", "Red", "#FF453A"},
    {"orange", "Orange", "#FF9F0A"},
    {"yellow", "Yellow", "#FFD60A"},
    {"green", "Green", "#30D158"},
    {"blue", "Blue", "#0A84FF"},
    {"purple", "Purple", "#BF5AF2"},
    {"gray", "Gray", "#8E8E93"},
};
} // namespace

TagStore::TagStore(QObject *parent)
    : TagStore(defaultStorePath(), parent)
{
}

TagStore::TagStore(const QString &storePath, QObject *parent)
    : QObject(parent)
    , m_storePath(storePath)
{
    load();
}

QString TagStore::defaultStorePath() {
    const QString cfg = qEnvironmentVariable("XDG_CONFIG_HOME");
    const QString base = cfg.isEmpty() ? QDir::homePath() + QStringLiteral("/.config") : cfg;
    return base + QStringLiteral("/tahoe-finder/tags.json");
}

QVariantList TagStore::availableTags() const {
    QVariantList out;
    for (const auto &def : kTagDefs) {
        QVariantMap m;
        m.insert(QStringLiteral("id"), QString::fromLatin1(def.id));
        m.insert(QStringLiteral("label"), QString::fromLatin1(def.label));
        m.insert(QStringLiteral("color"), QString::fromLatin1(def.hex));
        out.append(m);
    }
    return out;
}

QString TagStore::colorHexForId(const QString &id) {
    for (const auto &def : kTagDefs) {
        if (id == QLatin1String(def.id))
            return QString::fromLatin1(def.hex);
    }
    return {};
}

QStringList TagStore::tagsForPath(const QString &path) const {
    return m_tags.value(path);
}

QStringList TagStore::pathsWithTag(const QString &tagId) const {
    QStringList out;
    for (auto it = m_tags.constBegin(); it != m_tags.constEnd(); ++it) {
        if (it.value().contains(tagId) && QFileInfo::exists(it.key()))
            out.append(it.key());
    }
    out.sort();
    return out;
}

void TagStore::toggleTag(const QString &path, const QString &tagId) {
    if (path.isEmpty() || colorHexForId(tagId).isEmpty())
        return;
    QStringList list = m_tags.value(path);
    if (list.contains(tagId))
        list.removeAll(tagId);
    else
        list.append(tagId);

    if (list.isEmpty())
        m_tags.remove(path);
    else
        m_tags.insert(path, list);
    save();
    emit changed();
}

void TagStore::clearTags(const QString &path) {
    if (m_tags.remove(path) > 0) {
        save();
        emit changed();
    }
}

QString TagStore::folderColor(const QString &path) const {
    return m_folderColors.value(path);
}

void TagStore::setFolderColor(const QString &path, const QString &colorId) {
    if (path.isEmpty())
        return;
    if (colorId.isEmpty() || colorHexForId(colorId).isEmpty())
        m_folderColors.remove(path);
    else
        m_folderColors.insert(path, colorId);
    save();
    emit changed();
}

void TagStore::pathMoved(const QString &oldPath, const QString &newPath) {
    bool dirty = false;
    if (m_tags.contains(oldPath)) {
        m_tags.insert(newPath, m_tags.take(oldPath));
        dirty = true;
    }
    if (m_folderColors.contains(oldPath)) {
        m_folderColors.insert(newPath, m_folderColors.take(oldPath));
        dirty = true;
    }
    if (dirty) {
        save();
        emit changed();
    }
}

void TagStore::pathRemoved(const QString &path) {
    bool dirty = (m_tags.remove(path) > 0) || (m_folderColors.remove(path) > 0);
    if (dirty) {
        save();
        emit changed();
    }
}

void TagStore::load() {
    m_tags.clear();
    m_folderColors.clear();
    QFile file(m_storePath);
    if (!file.open(QIODevice::ReadOnly))
        return;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    if (!doc.isObject())
        return;
    const QJsonObject root = doc.object();
    const QJsonObject tagsObj = root.value(QStringLiteral("tags")).toObject();
    for (auto it = tagsObj.constBegin(); it != tagsObj.constEnd(); ++it) {
        QStringList list;
        for (const QJsonValue &v : it.value().toArray())
            list.append(v.toString());
        if (!list.isEmpty())
            m_tags.insert(it.key(), list);
    }
    const QJsonObject colorsObj = root.value(QStringLiteral("folderColors")).toObject();
    for (auto it = colorsObj.constBegin(); it != colorsObj.constEnd(); ++it) {
        const QString cid = it.value().toString();
        if (!cid.isEmpty())
            m_folderColors.insert(it.key(), cid);
    }
}

void TagStore::save() const {
    QFileInfo fi(m_storePath);
    QDir().mkpath(fi.absolutePath());

    QJsonObject tagsObj;
    for (auto it = m_tags.constBegin(); it != m_tags.constEnd(); ++it) {
        QJsonArray arr;
        for (const QString &t : it.value())
            arr.append(t);
        tagsObj.insert(it.key(), arr);
    }
    QJsonObject colorsObj;
    for (auto it = m_folderColors.constBegin(); it != m_folderColors.constEnd(); ++it)
        colorsObj.insert(it.key(), it.value());

    QJsonObject root;
    root.insert(QStringLiteral("tags"), tagsObj);
    root.insert(QStringLiteral("folderColors"), colorsObj);

    QSaveFile out(m_storePath);
    out.setDirectWriteFallback(false);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return;
    out.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    out.commit();
}
