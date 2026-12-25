#pragma once

#include "finderbackend.h"
#include "tagstore.h"
#include "theme.h"

#include <QDBusAbstractAdaptor>
#include <QDBusArgument>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QList>
#include <QObject>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

struct PortalFilterRule {
    uint type = 0; // 0 = glob pattern, 1 = MIME type
    QString pattern;
};

struct PortalFilter {
    QString name;
    QList<PortalFilterRule> rules;
};

struct PortalChoiceOption {
    QString id;
    QString label;
};

struct PortalChoice {
    QString id;
    QString label;
    QList<PortalChoiceOption> options;
    QString selected;
};

struct PortalChoiceResult {
    QString id;
    QString selected;
};

Q_DECLARE_METATYPE(PortalFilterRule)
Q_DECLARE_METATYPE(QList<PortalFilterRule>)
Q_DECLARE_METATYPE(PortalFilter)
Q_DECLARE_METATYPE(QList<PortalFilter>)
Q_DECLARE_METATYPE(PortalChoiceOption)
Q_DECLARE_METATYPE(QList<PortalChoiceOption>)
Q_DECLARE_METATYPE(PortalChoice)
Q_DECLARE_METATYPE(QList<PortalChoice>)
Q_DECLARE_METATYPE(PortalChoiceResult)
Q_DECLARE_METATYPE(QList<PortalChoiceResult>)

QDBusArgument &operator<<(QDBusArgument &arg, const PortalFilterRule &r);
const QDBusArgument &operator>>(const QDBusArgument &arg, PortalFilterRule &r);
QDBusArgument &operator<<(QDBusArgument &arg, const PortalFilter &f);
const QDBusArgument &operator>>(const QDBusArgument &arg, PortalFilter &f);
QDBusArgument &operator<<(QDBusArgument &arg, const PortalChoiceOption &o);
const QDBusArgument &operator>>(const QDBusArgument &arg, PortalChoiceOption &o);
QDBusArgument &operator<<(QDBusArgument &arg, const PortalChoice &c);
const QDBusArgument &operator>>(const QDBusArgument &arg, PortalChoice &c);
QDBusArgument &operator<<(QDBusArgument &arg, const PortalChoiceResult &r);
const QDBusArgument &operator>>(const QDBusArgument &arg, PortalChoiceResult &r);

void registerPortalMetaTypes();

struct ChooserSpec {
    QString mode; // "open", "save", "save_files"
    QString title;
    QString acceptLabel;
    QString initialFolder;
    QString saveFileName;
    QStringList saveFileNames;
    bool multiple = false;
    bool directory = false;
    QList<PortalFilter> filters;
    int activeFilterIndex = -1;
    QList<PortalChoice> choices;
};

// Per-dialog controller exposed to QML as `chooser` when tahoe-finder acts as a FileChooser.
class ChooserSession : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString mode READ mode CONSTANT)
    Q_PROPERTY(QString title READ title CONSTANT)
    Q_PROPERTY(QString effectiveAcceptLabel READ effectiveAcceptLabel NOTIFY stateChanged)
    Q_PROPERTY(bool multiple READ multiple CONSTANT)
    Q_PROPERTY(bool directory READ directory CONSTANT)
    Q_PROPERTY(bool isSaveMode READ isSaveMode CONSTANT)
    Q_PROPERTY(QString saveFileName READ saveFileName WRITE setSaveFileName NOTIFY saveFileNameChanged)
    Q_PROPERTY(QStringList saveFileNames READ saveFileNames CONSTANT)
    Q_PROPERTY(QVariantList filters READ filters NOTIFY filterChanged)
    Q_PROPERTY(int activeFilterIndex READ activeFilterIndex WRITE setActiveFilterIndex NOTIFY filterChanged)
    Q_PROPERTY(QString activeFilterName READ activeFilterName NOTIFY filterChanged)
    Q_PROPERTY(QVariantList choices READ choices NOTIFY choicesChanged)
    Q_PROPERTY(bool canAccept READ canAccept NOTIFY stateChanged)
    Q_PROPERTY(bool overwritePromptOpen READ overwritePromptOpen NOTIFY overwriteChanged)
    Q_PROPERTY(QString overwritePromptText READ overwritePromptText NOTIFY overwriteChanged)

public:
    explicit ChooserSession(const ChooserSpec &spec, FinderBackend *backend, QObject *parent = nullptr);

    QString mode() const { return m_spec.mode; }
    QString title() const { return m_spec.title; }
    bool multiple() const { return m_spec.multiple; }
    bool directory() const { return m_spec.directory; }
    bool isSaveMode() const { return m_spec.mode == QLatin1String("save") || m_spec.mode == QLatin1String("save_files"); }

    QString saveFileName() const { return m_saveFileName; }
    void setSaveFileName(const QString &name);
    QStringList saveFileNames() const { return m_spec.saveFileNames; }

    QVariantList filters() const;
    int activeFilterIndex() const { return m_activeFilterIndex; }
    void setActiveFilterIndex(int idx);
    QString activeFilterName() const;

    QVariantList choices() const;
    Q_INVOKABLE void setChoiceValue(const QString &id, const QString &value);

    bool canAccept() const;
    QString effectiveAcceptLabel() const;

    bool overwritePromptOpen() const { return m_overwriteOpen; }
    QString overwritePromptText() const { return m_overwriteText; }

    Q_INVOKABLE void tryAccept();
    Q_INVOKABLE void confirmOverwrite();
    Q_INVOKABLE void cancelOverwrite();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void handleWindowClosed();
    Q_INVOKABLE int saveStemLength() const;

    void abortFromPortal();

    static ChooserSpec parseOptions(const QString &mode, const QString &title, const QVariantMap &options);

signals:
    void stateChanged();
    void saveFileNameChanged();
    void filterChanged();
    void choicesChanged();
    void overwriteChanged();
    void closeRequested();
    void finished(uint response, const QVariantMap &results);

private:
    void applyActiveFilter();
    void onSelectionChanged();
    void onFileActivated(const QString &path);
    void completeWithPaths(const QStringList &paths);
    void finishOnce(uint response, const QVariantMap &results);
    QStringList selectedAcceptablePaths() const;
    QString currentRealDirectory() const;

    ChooserSpec m_spec;
    FinderBackend *m_backend = nullptr;
    QString m_saveFileName;
    int m_activeFilterIndex = -1;
    bool m_overwriteOpen = false;
    QString m_overwriteText;
    QStringList m_pendingOverwritePaths;
    bool m_finished = false;
};

// D-Bus Request handle registered at the portal caller's `handle` path so apps can abort dialogs.
class PortalRequestObject : public QObject {
    Q_OBJECT

public:
    explicit PortalRequestObject(const QString &objectPath, ChooserSession *session, QObject *parent = nullptr);
    ~PortalRequestObject() override;

    void closeFromPortal();

private:
    QString m_path;
    ChooserSession *m_session = nullptr;
};

class PortalRequestAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")

public:
    explicit PortalRequestAdaptor(PortalRequestObject *parent);

public slots:
    void Close();

private:
    PortalRequestObject *m_obj = nullptr;
};

// Resident D-Bus portal backend implementing org.freedesktop.impl.portal.FileChooser.
class PortalFileChooserHost : public QObject {
    Q_OBJECT

public:
    explicit PortalFileChooserHost(Theme *theme, TagStore *tagStore, QObject *parent = nullptr);
    ~PortalFileChooserHost() override;

    bool registerOnSessionBus();
    QQuickWindow *openStandaloneDialog(const ChooserSpec &spec, std::function<void(uint, const QVariantMap &)> onDone);

    uint handleOpenFile(const QDBusObjectPath &handle,
                        const QString &appId,
                        const QString &parentWindow,
                        const QString &title,
                        const QVariantMap &options,
                        const QDBusMessage &message,
                        QVariantMap &results);

    uint handleSaveFile(const QDBusObjectPath &handle,
                        const QString &appId,
                        const QString &parentWindow,
                        const QString &title,
                        const QVariantMap &options,
                        const QDBusMessage &message,
                        QVariantMap &results);

    uint handleSaveFiles(const QDBusObjectPath &handle,
                         const QString &appId,
                         const QString &parentWindow,
                         const QString &title,
                         const QVariantMap &options,
                         const QDBusMessage &message,
                         QVariantMap &results);

private:
    uint launchPortalRequest(const QString &mode,
                             const QDBusObjectPath &handle,
                             const QString &title,
                             const QVariantMap &options,
                             const QDBusMessage &message);

    Theme *m_theme = nullptr;
    TagStore *m_tagStore = nullptr;
    QQmlEngine m_engine;
};

class PortalFileChooserAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")

public:
    explicit PortalFileChooserAdaptor(PortalFileChooserHost *host);

public slots:
    uint OpenFile(const QDBusObjectPath &handle,
                  const QString &appId,
                  const QString &parentWindow,
                  const QString &title,
                  const QVariantMap &options,
                  const QDBusMessage &message,
                  QVariantMap &results);

    uint SaveFile(const QDBusObjectPath &handle,
                  const QString &appId,
                  const QString &parentWindow,
                  const QString &title,
                  const QVariantMap &options,
                  const QDBusMessage &message,
                  QVariantMap &results);

    uint SaveFiles(const QDBusObjectPath &handle,
                   const QString &appId,
                   const QString &parentWindow,
                   const QString &title,
                   const QVariantMap &options,
                   const QDBusMessage &message,
                   QVariantMap &results);

private:
    PortalFileChooserHost *m_host = nullptr;
};
