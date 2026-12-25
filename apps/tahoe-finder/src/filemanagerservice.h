#pragma once

#include <QDBusAbstractAdaptor>
#include <QObject>
#include <QStringList>

// Implements org.freedesktop.FileManager1 so "Show in Folder" / "Reveal in Finder"
// from Chrome, T3 Code, Electron, Discord, VS Code, etc. opens macOS 26 Tahoe Finder.
class FileManagerService : public QObject {
    Q_OBJECT

public:
    explicit FileManagerService(QObject *parent = nullptr);
    bool registerOnSessionBus();

    void showFolders(const QStringList &uris, const QString &startupId);
    void showItems(const QStringList &uris, const QString &startupId);
    void showItemProperties(const QStringList &uris, const QString &startupId);

private:
    static QString uriToLocalPath(const QString &uri);
    static void launchFinder(const QStringList &args);
};

class FileManager1Adaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.FileManager1")

public:
    explicit FileManager1Adaptor(FileManagerService *service);

public slots:
    void ShowFolders(const QStringList &URIs, const QString &StartupId);
    void ShowItems(const QStringList &URIs, const QString &StartupId);
    void ShowItemProperties(const QStringList &URIs, const QString &StartupId);

private:
    FileManagerService *m_service = nullptr;
};
