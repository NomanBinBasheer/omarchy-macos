#include "portalchooser.h"
#include "thumbprovider.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDir>
#include <QFileInfo>
#include <QQmlComponent>
#include <QQmlContext>
#include <QRegularExpression>
#include <QUrl>

QDBusArgument &operator<<(QDBusArgument &arg, const PortalFilterRule &r) {
    arg.beginStructure();
    arg << r.type << r.pattern;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, PortalFilterRule &r) {
    arg.beginStructure();
    arg >> r.type >> r.pattern;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const PortalFilter &f) {
    arg.beginStructure();
    arg << f.name << f.rules;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, PortalFilter &f) {
    arg.beginStructure();
    arg >> f.name >> f.rules;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const PortalChoiceOption &o) {
    arg.beginStructure();
    arg << o.id << o.label;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, PortalChoiceOption &o) {
    arg.beginStructure();
    arg >> o.id >> o.label;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const PortalChoice &c) {
    arg.beginStructure();
    arg << c.id << c.label << c.options << c.selected;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, PortalChoice &c) {
    arg.beginStructure();
    arg >> c.id >> c.label >> c.options >> c.selected;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const PortalChoiceResult &r) {
    arg.beginStructure();
    arg << r.id << r.selected;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, PortalChoiceResult &r) {
    arg.beginStructure();
    arg >> r.id >> r.selected;
    arg.endStructure();
    return arg;
}

void registerPortalMetaTypes() {
    static bool registered = false;
    if (registered)
        return;
    registered = true;
    qDBusRegisterMetaType<PortalFilterRule>();
    qDBusRegisterMetaType<QList<PortalFilterRule>>();
    qDBusRegisterMetaType<PortalFilter>();
    qDBusRegisterMetaType<QList<PortalFilter>>();
    qDBusRegisterMetaType<PortalChoiceOption>();
    qDBusRegisterMetaType<QList<PortalChoiceOption>>();
    qDBusRegisterMetaType<PortalChoice>();
    qDBusRegisterMetaType<QList<PortalChoice>>();
    qDBusRegisterMetaType<PortalChoiceResult>();
    qDBusRegisterMetaType<QList<PortalChoiceResult>>();
}

namespace {

QString decodePathBytes(const QVariant &v) {
    if (!v.isValid())
        return {};
    if (v.typeId() == QMetaType::QByteArray) {
        QByteArray ba = v.toByteArray();
        while (!ba.isEmpty() && ba.endsWith('\0'))
            ba.chop(1);
        return QString::fromUtf8(ba);
    }
    if (v.canConvert<QDBusArgument>()) {
        const QDBusArgument arg = v.value<QDBusArgument>();
        QByteArray ba;
        arg >> ba;
        while (!ba.isEmpty() && ba.endsWith('\0'))
            ba.chop(1);
        return QString::fromUtf8(ba);
    }
    return v.toString();
}

QStringList decodePathBytesList(const QVariant &v) {
    QStringList out;
    if (!v.isValid())
        return out;
    if (v.canConvert<QDBusArgument>()) {
        const QDBusArgument arg = v.value<QDBusArgument>();
        arg.beginArray();
        while (!arg.atEnd()) {
            QByteArray ba;
            arg >> ba;
            while (!ba.isEmpty() && ba.endsWith('\0'))
                ba.chop(1);
            const QString s = QString::fromUtf8(ba);
            if (!s.isEmpty())
                out.append(s);
        }
        arg.endArray();
        return out;
    }
    const QVariantList vl = v.toList();
    for (const QVariant &item : vl) {
        const QString s = decodePathBytes(item);
        if (!s.isEmpty())
            out.append(s);
    }
    return out;
}

bool filterEquals(const PortalFilter &a, const PortalFilter &b) {
    if (a.name != b.name || a.rules.size() != b.rules.size())
        return false;
    for (int i = 0; i < a.rules.size(); ++i) {
        if (a.rules[i].type != b.rules[i].type || a.rules[i].pattern != b.rules[i].pattern)
            return false;
    }
    return true;
}

bool filterMatchesAll(const PortalFilter &f) {
    for (const PortalFilterRule &r : f.rules) {
        if (r.pattern == QLatin1String("*") || r.pattern == QLatin1String("*.*") || r.pattern == QLatin1String("*/*"))
            return true;
    }
    return false;
}

QString cleanAcceptLabel(QString raw) {
    // Portal callers sometimes include GTK mnemonics like "_Open" or "_Save".
    raw.remove(QLatin1Char('_'));
    return raw.trimmed();
}

} // namespace

ChooserSpec ChooserSession::parseOptions(const QString &mode, const QString &title, const QVariantMap &options) {
    ChooserSpec spec;
    spec.mode = mode;
    spec.title = title.trimmed();
    if (spec.title.isEmpty()) {
        if (mode == QLatin1String("save") || mode == QLatin1String("save_files"))
            spec.title = QStringLiteral("Save");
        else if (options.value(QStringLiteral("directory")).toBool())
            spec.title = QStringLiteral("Select Folder");
        else
            spec.title = QStringLiteral("Open");
    }

    spec.acceptLabel = cleanAcceptLabel(options.value(QStringLiteral("accept_label")).toString());
    spec.multiple = options.value(QStringLiteral("multiple")).toBool();
    spec.directory = options.value(QStringLiteral("directory")).toBool();

    const QString curFolder = decodePathBytes(options.value(QStringLiteral("current_folder")));
    const QString curFile = decodePathBytes(options.value(QStringLiteral("current_file")));
    spec.saveFileName = options.value(QStringLiteral("current_name")).toString().trimmed();

    if (!curFile.isEmpty()) {
        const QFileInfo fi(curFile);
        if (spec.saveFileName.isEmpty())
            spec.saveFileName = fi.fileName();
        if (fi.dir().exists())
            spec.initialFolder = fi.absolutePath();
    }
    if (spec.initialFolder.isEmpty() && !curFolder.isEmpty() && QDir(curFolder).exists()) {
        spec.initialFolder = QDir(curFolder).absolutePath();
    }
    if (spec.initialFolder.isEmpty()) {
        const QString dl = QDir::homePath() + QStringLiteral("/Downloads");
        spec.initialFolder = QDir(dl).exists() ? dl : QDir::homePath();
    }

    if (mode == QLatin1String("save_files")) {
        spec.saveFileNames = decodePathBytesList(options.value(QStringLiteral("files")));
        spec.directory = true;
    }

    if (options.contains(QStringLiteral("filters"))) {
        const QVariant fv = options.value(QStringLiteral("filters"));
        if (fv.canConvert<QList<PortalFilter>>()) {
            spec.filters = fv.value<QList<PortalFilter>>();
        } else if (fv.canConvert<QDBusArgument>()) {
            const QDBusArgument arg = fv.value<QDBusArgument>();
            arg >> spec.filters;
        }
    }

    PortalFilter currentFilter;
    bool hasCurrentFilter = false;
    if (options.contains(QStringLiteral("current_filter"))) {
        const QVariant cfv = options.value(QStringLiteral("current_filter"));
        if (cfv.canConvert<PortalFilter>()) {
            currentFilter = cfv.value<PortalFilter>();
            hasCurrentFilter = !currentFilter.name.isEmpty() || !currentFilter.rules.isEmpty();
        } else if (cfv.canConvert<QDBusArgument>()) {
            const QDBusArgument arg = cfv.value<QDBusArgument>();
            arg >> currentFilter;
            hasCurrentFilter = !currentFilter.name.isEmpty() || !currentFilter.rules.isEmpty();
        }
    }

    if (hasCurrentFilter) {
        int found = -1;
        for (int i = 0; i < spec.filters.size(); ++i) {
            if (filterEquals(spec.filters[i], currentFilter)) {
                found = i;
                break;
            }
        }
        if (found < 0) {
            spec.filters.prepend(currentFilter);
            spec.activeFilterIndex = 0;
        } else {
            spec.activeFilterIndex = found;
        }
    } else if (!spec.filters.isEmpty()) {
        spec.activeFilterIndex = 0;
    }

    // Ensure the user can always pick "All Files" when filters are supplied.
    if (!spec.filters.isEmpty()) {
        bool hasAll = false;
        for (const PortalFilter &f : spec.filters) {
            if (filterMatchesAll(f)) {
                hasAll = true;
                break;
            }
        }
        if (!hasAll) {
            PortalFilter allFilter;
            allFilter.name = QStringLiteral("All Files");
            allFilter.rules.append(PortalFilterRule{0, QStringLiteral("*")});
            spec.filters.append(allFilter);
        }
    }

    if (options.contains(QStringLiteral("choices"))) {
        const QVariant cv = options.value(QStringLiteral("choices"));
        if (cv.canConvert<QList<PortalChoice>>()) {
            spec.choices = cv.value<QList<PortalChoice>>();
        } else if (cv.canConvert<QDBusArgument>()) {
            const QDBusArgument arg = cv.value<QDBusArgument>();
            arg >> spec.choices;
        }
    }

    return spec;
}

ChooserSession::ChooserSession(const ChooserSpec &spec, FinderBackend *backend, QObject *parent)
    : QObject(parent)
    , m_spec(spec)
    , m_backend(backend)
    , m_saveFileName(spec.saveFileName)
    , m_activeFilterIndex(spec.activeFilterIndex)
{
    m_backend->setChooserMode(true, spec.multiple && !isSaveMode());
    applyActiveFilter();

    connect(m_backend, &FinderBackend::selectionChanged, this, &ChooserSession::onSelectionChanged);
    connect(m_backend, &FinderBackend::stateChanged, this, &ChooserSession::stateChanged);
    connect(m_backend, &FinderBackend::fileActivatedInChooser, this, &ChooserSession::onFileActivated);
}

void ChooserSession::setSaveFileName(const QString &name) {
    if (m_saveFileName == name)
        return;
    m_saveFileName = name;
    emit saveFileNameChanged();
    emit stateChanged();
}

QVariantList ChooserSession::filters() const {
    QVariantList out;
    out.reserve(m_spec.filters.size());
    for (int i = 0; i < m_spec.filters.size(); ++i) {
        const PortalFilter &f = m_spec.filters[i];
        QStringList pats;
        for (const PortalFilterRule &r : f.rules)
            pats.append(r.pattern);
        out.append(QVariantMap{
            {QStringLiteral("index"), i},
            {QStringLiteral("name"), f.name},
            {QStringLiteral("summary"), pats.join(QStringLiteral(", "))},
        });
    }
    return out;
}

void ChooserSession::setActiveFilterIndex(int idx) {
    if (idx < 0 || idx >= m_spec.filters.size() || idx == m_activeFilterIndex)
        return;
    m_activeFilterIndex = idx;
    applyActiveFilter();

    // In Save mode, if the newly selected filter specifies a single concrete extension
    // like "*.png", gently update the Save As filename extension to match.
    if (m_spec.mode == QLatin1String("save") && !m_saveFileName.isEmpty()) {
        const PortalFilter &f = m_spec.filters[m_activeFilterIndex];
        QString singleExt;
        int extCount = 0;
        for (const PortalFilterRule &r : f.rules) {
            if (r.type == 0 && r.pattern.startsWith(QLatin1String("*.")) && r.pattern.size() > 2 && !r.pattern.mid(2).contains(QLatin1Char('*'))) {
                singleExt = r.pattern.mid(1); // ".png"
                ++extCount;
            }
        }
        if (extCount == 1) {
            const int stemLen = saveStemLength();
            const QString stem = m_saveFileName.left(stemLen);
            if (!stem.isEmpty())
                setSaveFileName(stem + singleExt);
        }
    }

    emit filterChanged();
    emit stateChanged();
}

QString ChooserSession::activeFilterName() const {
    if (m_activeFilterIndex >= 0 && m_activeFilterIndex < m_spec.filters.size())
        return m_spec.filters[m_activeFilterIndex].name;
    return QStringLiteral("All Files");
}

QVariantList ChooserSession::choices() const {
    QVariantList out;
    out.reserve(m_spec.choices.size());
    for (const PortalChoice &c : m_spec.choices) {
        QVariantList opts;
        for (const PortalChoiceOption &o : c.options) {
            opts.append(QVariantMap{
                {QStringLiteral("id"), o.id},
                {QStringLiteral("label"), o.label},
            });
        }
        out.append(QVariantMap{
            {QStringLiteral("id"), c.id},
            {QStringLiteral("label"), c.label},
            {QStringLiteral("isCheckbox"), c.options.isEmpty()},
            {QStringLiteral("options"), opts},
            {QStringLiteral("selected"), c.selected},
        });
    }
    return out;
}

void ChooserSession::setChoiceValue(const QString &id, const QString &value) {
    for (PortalChoice &c : m_spec.choices) {
        if (c.id == id) {
            if (c.selected == value)
                return;
            c.selected = value;
            emit choicesChanged();
            return;
        }
    }
}

void ChooserSession::applyActiveFilter() {
    if (!m_backend)
        return;
    if (m_spec.directory) {
        m_backend->setFileFilter({}, {}, true);
        return;
    }
    if (m_activeFilterIndex < 0 || m_activeFilterIndex >= m_spec.filters.size()) {
        m_backend->clearFileFilter();
        return;
    }
    const PortalFilter &f = m_spec.filters[m_activeFilterIndex];
    if (filterMatchesAll(f)) {
        m_backend->clearFileFilter();
        return;
    }
    QStringList globs;
    QStringList mimes;
    for (const PortalFilterRule &r : f.rules) {
        if (r.type == 0)
            globs.append(r.pattern);
        else if (r.type == 1)
            mimes.append(r.pattern);
    }
    m_backend->setFileFilter(globs, mimes, false);
}

QString ChooserSession::currentRealDirectory() const {
    const QString cur = m_backend ? m_backend->currentPath() : QString();
    if (!cur.isEmpty() && !cur.startsWith(QLatin1String("recents://")) && !cur.startsWith(QLatin1String("trash://")) && !cur.startsWith(QLatin1String("tag://"))) {
        if (QDir(cur).exists())
            return QDir(cur).absolutePath();
    }
    return QDir::homePath();
}

QStringList ChooserSession::selectedAcceptablePaths() const {
    QStringList out;
    if (!m_backend)
        return out;
    const QStringList sel = m_backend->selectedPaths();
    for (const QString &p : sel) {
        const QFileInfo fi(p);
        if (!fi.exists())
            continue;
        if (m_spec.directory) {
            if (fi.isDir())
                out.append(fi.absoluteFilePath());
        } else {
            if (!fi.isDir() && m_backend->model()->matchesPath(p, false))
                out.append(fi.absoluteFilePath());
        }
    }
    return out;
}

bool ChooserSession::canAccept() const {
    if (m_spec.mode == QLatin1String("save")) {
        const QString name = m_saveFileName.trimmed();
        if (name.isEmpty() || name == QLatin1String(".") || name == QLatin1String("..") || name.contains(QLatin1Char('/')))
            return false;
        return !m_backend->isVirtual();
    }
    if (m_spec.mode == QLatin1String("save_files")) {
        return !m_backend->isVirtual();
    }
    if (m_spec.directory) {
        return !selectedAcceptablePaths().isEmpty() || !m_backend->isVirtual();
    }
    // Open file mode: enable if matching files are selected OR a single folder is selected (clicking Open enters it).
    if (!selectedAcceptablePaths().isEmpty())
        return true;
    const QStringList sel = m_backend ? m_backend->selectedPaths() : QStringList{};
    if (sel.size() == 1 && QFileInfo(sel.first()).isDir())
        return true;
    return false;
}

QString ChooserSession::effectiveAcceptLabel() const {
    QString base = m_spec.acceptLabel;
    if (base.isEmpty()) {
        if (isSaveMode())
            base = QStringLiteral("Save");
        else if (m_spec.directory)
            base = QStringLiteral("Select");
        else
            base = QStringLiteral("Open");
    }
    if (m_spec.mode == QLatin1String("open") && m_spec.multiple) {
        const int n = selectedAcceptablePaths().size();
        if (n > 1)
            return QStringLiteral("%1 (%2)").arg(base).arg(n);
    }
    return base;
}

int ChooserSession::saveStemLength() const {
    const QString name = m_saveFileName;
    if (name.isEmpty())
        return 0;
    const int lastDot = name.lastIndexOf(QLatin1Char('.'));
    if (lastDot <= 0)
        return name.size();
    // Preserve compound archive extensions like .tar.gz / .tar.xz
    const QString lower = name.toLower();
    if (lower.endsWith(QLatin1String(".tar.gz")) || lower.endsWith(QLatin1String(".tar.xz")) || lower.endsWith(QLatin1String(".tar.bz2"))) {
        const int secondDot = name.lastIndexOf(QLatin1Char('.'), lastDot - 1);
        if (secondDot > 0)
            return secondDot;
    }
    return lastDot;
}

void ChooserSession::onSelectionChanged() {
    if (m_spec.mode == QLatin1String("save") && m_backend) {
        const QString p = m_backend->primaryPath();
        if (!p.isEmpty()) {
            const QFileInfo fi(p);
            if (fi.exists() && !fi.isDir())
                setSaveFileName(fi.fileName());
        }
    }
    emit stateChanged();
}

void ChooserSession::onFileActivated(const QString &path) {
    const QFileInfo fi(path);
    if (!fi.exists() || fi.isDir())
        return;

    if (m_spec.mode == QLatin1String("save")) {
        setSaveFileName(fi.fileName());
        tryAccept();
        return;
    }
    if (m_spec.mode == QLatin1String("open") && !m_spec.directory) {
        if (!m_backend->model()->matchesPath(path, false))
            return;
        m_backend->selectOnly(fi.absoluteFilePath());
        tryAccept();
    }
}

void ChooserSession::tryAccept() {
    if (m_finished)
        return;

    if (m_spec.mode == QLatin1String("save")) {
        const QString name = m_saveFileName.trimmed();
        if (name.isEmpty() || name == QLatin1String(".") || name == QLatin1String("..") || name.contains(QLatin1Char('/')))
            return;
        const QString dir = currentRealDirectory();
        const QString fullPath = QDir(dir).filePath(name);
        if (QFileInfo::exists(fullPath)) {
            m_pendingOverwritePaths = QStringList{fullPath};
            m_overwriteText = QStringLiteral("“%1” already exists. Replacing it will overwrite its current contents.").arg(name);
            m_overwriteOpen = true;
            emit overwriteChanged();
            return;
        }
        completeWithPaths(QStringList{fullPath});
        return;
    }

    if (m_spec.mode == QLatin1String("save_files")) {
        const QString dir = currentRealDirectory();
        QStringList targets;
        QStringList existing;
        for (const QString &rawName : m_spec.saveFileNames) {
            const QString clean = QFileInfo(rawName).fileName();
            if (clean.isEmpty())
                continue;
            const QString full = QDir(dir).filePath(clean);
            targets.append(full);
            if (QFileInfo::exists(full))
                existing.append(clean);
        }
        if (targets.isEmpty())
            targets.append(dir);
        if (!existing.isEmpty()) {
            m_pendingOverwritePaths = targets;
            m_overwriteText = existing.size() == 1
                ? QStringLiteral("“%1” already exists. Replacing it will overwrite its current contents.").arg(existing.first())
                : QStringLiteral("%1 files already exist in this folder. Replacing them will overwrite their contents.").arg(existing.size());
            m_overwriteOpen = true;
            emit overwriteChanged();
            return;
        }
        completeWithPaths(targets);
        return;
    }

    // Open mode
    if (m_spec.directory) {
        QStringList picked = selectedAcceptablePaths();
        if (picked.isEmpty())
            picked.append(currentRealDirectory());
        else if (!m_spec.multiple)
            picked = QStringList{picked.first()};
        completeWithPaths(picked);
        return;
    }

    QStringList picked = selectedAcceptablePaths();
    if (picked.isEmpty()) {
        // If a single folder is highlighted, Enter / Open navigates into it (macOS NSOpenPanel behavior).
        const QStringList sel = m_backend ? m_backend->selectedPaths() : QStringList{};
        if (sel.size() == 1 && QFileInfo(sel.first()).isDir())
            m_backend->navigateTo(sel.first());
        return;
    }
    if (!m_spec.multiple)
        picked = QStringList{picked.first()};
    completeWithPaths(picked);
}

void ChooserSession::confirmOverwrite() {
    if (!m_overwriteOpen)
        return;
    const QStringList paths = m_pendingOverwritePaths;
    m_overwriteOpen = false;
    m_pendingOverwritePaths.clear();
    m_overwriteText.clear();
    emit overwriteChanged();
    completeWithPaths(paths);
}

void ChooserSession::cancelOverwrite() {
    if (!m_overwriteOpen)
        return;
    m_overwriteOpen = false;
    m_pendingOverwritePaths.clear();
    m_overwriteText.clear();
    emit overwriteChanged();
}

void ChooserSession::cancel() {
    finishOnce(1, {});
    emit closeRequested();
}

void ChooserSession::handleWindowClosed() {
    finishOnce(1, {});
}

void ChooserSession::abortFromPortal() {
    finishOnce(2, {});
    emit closeRequested();
}

void ChooserSession::completeWithPaths(const QStringList &paths) {
    QStringList uris;
    uris.reserve(paths.size());
    for (const QString &p : paths)
        uris.append(QString::fromUtf8(QUrl::fromLocalFile(p).toEncoded()));

    QVariantMap results;
    results.insert(QStringLiteral("uris"), uris);
    results.insert(QStringLiteral("writable"), true);

    if (m_activeFilterIndex >= 0 && m_activeFilterIndex < m_spec.filters.size())
        results.insert(QStringLiteral("current_filter"), QVariant::fromValue(m_spec.filters[m_activeFilterIndex]));

    if (!m_spec.choices.isEmpty()) {
        QList<PortalChoiceResult> choiceOut;
        choiceOut.reserve(m_spec.choices.size());
        for (const PortalChoice &c : m_spec.choices)
            choiceOut.append(PortalChoiceResult{c.id, c.selected});
        results.insert(QStringLiteral("choices"), QVariant::fromValue(choiceOut));
    }

    finishOnce(0, results);
    emit closeRequested();
}

void ChooserSession::finishOnce(uint response, const QVariantMap &results) {
    if (m_finished)
        return;
    m_finished = true;
    emit finished(response, results);
}

// ── PortalRequestObject ──────────────────────────────────────────────────────

PortalRequestObject::PortalRequestObject(const QString &objectPath, ChooserSession *session, QObject *parent)
    : QObject(parent)
    , m_path(objectPath)
    , m_session(session)
{
    new PortalRequestAdaptor(this);
    if (!m_path.isEmpty())
        QDBusConnection::sessionBus().registerObject(m_path, this);
}

PortalRequestObject::~PortalRequestObject() {
    if (!m_path.isEmpty())
        QDBusConnection::sessionBus().unregisterObject(m_path);
}

void PortalRequestObject::closeFromPortal() {
    if (m_session)
        m_session->abortFromPortal();
}

PortalRequestAdaptor::PortalRequestAdaptor(PortalRequestObject *parent)
    : QDBusAbstractAdaptor(parent)
    , m_obj(parent) {}

void PortalRequestAdaptor::Close() {
    if (m_obj)
        m_obj->closeFromPortal();
}

// ── PortalFileChooserHost ────────────────────────────────────────────────────

PortalFileChooserHost::PortalFileChooserHost(Theme *theme, TagStore *tagStore, QObject *parent)
    : QObject(parent)
    , m_theme(theme)
    , m_tagStore(tagStore)
{
    registerPortalMetaTypes();
    m_engine.addImageProvider(QStringLiteral("thumb"), new ThumbImageProvider());
    new PortalFileChooserAdaptor(this);
}

PortalFileChooserHost::~PortalFileChooserHost() = default;

bool PortalFileChooserHost::registerOnSessionBus() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;
    if (!bus.registerService(QStringLiteral("org.freedesktop.impl.portal.desktop.folio")))
        return false;
    return bus.registerObject(QStringLiteral("/org/freedesktop/portal/desktop"), this);
}

QQuickWindow *PortalFileChooserHost::openStandaloneDialog(const ChooserSpec &spec, std::function<void(uint, const QVariantMap &)> onDone) {
    auto *ctx = new QQmlContext(m_engine.rootContext());
    auto *backend = new FinderBackend(m_tagStore, spec.initialFolder, ctx);
    auto *session = new ChooserSession(spec, backend, ctx);

    ctx->setContextProperty(QStringLiteral("theme"), m_theme);
    ctx->setContextProperty(QStringLiteral("backend"), backend);
    ctx->setContextProperty(QStringLiteral("chooser"), session);

    QQmlComponent comp(&m_engine, QUrl(QStringLiteral("qrc:/qml/Main.qml")));
    QObject *obj = comp.create(ctx);
    auto *win = qobject_cast<QQuickWindow *>(obj);
    if (!win) {
        qWarning() << "Failed to create Tahoe Chooser window:" << comp.errors();
        delete obj;
        delete ctx;
        if (onDone)
            onDone(2, {});
        return nullptr;
    }

    ctx->setParent(win);

    QObject::connect(session, &ChooserSession::finished, win, [onDone = std::move(onDone)](uint resp, const QVariantMap &res) {
        if (onDone)
            onDone(resp, res);
    });
    QObject::connect(session, &ChooserSession::closeRequested, win, [win]() {
        win->close();
        win->deleteLater();
    });
    QObject::connect(win, &QWindow::visibleChanged, session, [win, session](bool visible) {
        if (!visible) {
            session->handleWindowClosed();
            win->deleteLater();
        }
    });

    win->show();
    win->raise();
    win->requestActivate();
    return win;
}

uint PortalFileChooserHost::launchPortalRequest(const QString &mode,
                                                const QDBusObjectPath &handle,
                                                const QString &title,
                                                const QVariantMap &options,
                                                const QDBusMessage &message) {
    message.setDelayedReply(true);

    const ChooserSpec spec = ChooserSession::parseOptions(mode, title, options);
    const QDBusMessage savedMsg = message;
    const QString handlePath = handle.path();

    QQuickWindow *win = nullptr;
    auto *reqHolder = new QObject(this);

    win = openStandaloneDialog(spec, [savedMsg, reqHolder](uint response, const QVariantMap &results) {
        reqHolder->deleteLater();
        QDBusMessage reply = savedMsg.createReply({QVariant::fromValue(response), QVariant::fromValue(results)});
        QDBusConnection::sessionBus().send(reply);
    });

    if (win) {
        auto *session = win->findChild<ChooserSession *>();
        if (session && !handlePath.isEmpty())
            new PortalRequestObject(handlePath, session, reqHolder);
    }

    return 0;
}

uint PortalFileChooserHost::handleOpenFile(const QDBusObjectPath &handle,
                                           const QString &,
                                           const QString &,
                                           const QString &title,
                                           const QVariantMap &options,
                                           const QDBusMessage &message,
                                           QVariantMap &) {
    return launchPortalRequest(QStringLiteral("open"), handle, title, options, message);
}

uint PortalFileChooserHost::handleSaveFile(const QDBusObjectPath &handle,
                                           const QString &,
                                           const QString &,
                                           const QString &title,
                                           const QVariantMap &options,
                                           const QDBusMessage &message,
                                           QVariantMap &) {
    return launchPortalRequest(QStringLiteral("save"), handle, title, options, message);
}

uint PortalFileChooserHost::handleSaveFiles(const QDBusObjectPath &handle,
                                            const QString &,
                                            const QString &,
                                            const QString &title,
                                            const QVariantMap &options,
                                            const QDBusMessage &message,
                                            QVariantMap &) {
    return launchPortalRequest(QStringLiteral("save_files"), handle, title, options, message);
}

// ── PortalFileChooserAdaptor ─────────────────────────────────────────────────

PortalFileChooserAdaptor::PortalFileChooserAdaptor(PortalFileChooserHost *host)
    : QDBusAbstractAdaptor(host)
    , m_host(host) {}

uint PortalFileChooserAdaptor::OpenFile(const QDBusObjectPath &handle,
                                        const QString &appId,
                                        const QString &parentWindow,
                                        const QString &title,
                                        const QVariantMap &options,
                                        const QDBusMessage &message,
                                        QVariantMap &results) {
    return m_host->handleOpenFile(handle, appId, parentWindow, title, options, message, results);
}

uint PortalFileChooserAdaptor::SaveFile(const QDBusObjectPath &handle,
                                        const QString &appId,
                                        const QString &parentWindow,
                                        const QString &title,
                                        const QVariantMap &options,
                                        const QDBusMessage &message,
                                        QVariantMap &results) {
    return m_host->handleSaveFile(handle, appId, parentWindow, title, options, message, results);
}

uint PortalFileChooserAdaptor::SaveFiles(const QDBusObjectPath &handle,
                                         const QString &appId,
                                         const QString &parentWindow,
                                         const QString &title,
                                         const QVariantMap &options,
                                         const QDBusMessage &message,
                                         QVariantMap &results) {
    return m_host->handleSaveFiles(handle, appId, parentWindow, title, options, message, results);
}
