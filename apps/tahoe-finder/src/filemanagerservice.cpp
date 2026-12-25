#include "filemanagerservice.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QUrl>

FileManagerService::FileManagerService(QObject *parent)
    : QObject(parent)
{
    new FileManager1Adaptor(this);
}

bool FileManagerService::registerOnSessionBus() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;
    if (!bus.registerService(QStringLiteral("org.freedesktop.FileManager1")))
        return false;
    return bus.registerObject(QStringLiteral("/org/freedesktop/FileManager1"), this);
}

QString FileManagerService::uriToLocalPath(const QString &uri) {
    const QUrl url(uri);
    if (url.isLocalFile())
        return url.toLocalFile();
    if (QFileInfo::exists(uri))
        return QFileInfo(uri).absoluteFilePath();
    return QDir::homePath();
}

void FileManagerService::launchFinder(const QStringList &args) {
    QProcess::startDetached(QCoreApplication::applicationFilePath(), args);
}

void FileManagerService::showFolders(const QStringList &uris, const QString &) {
    if (uris.isEmpty()) {
        launchFinder({});
        return;
    }
    for (const QString &uri : uris) {
        const QString p = uriToLocalPath(uri);
        const QFileInfo fi(p);
        launchFinder({fi.isDir() ? fi.absoluteFilePath() : fi.absolutePath()});
    }
}

void FileManagerService::showItems(const QStringList &uris, const QString &) {
    if (uris.isEmpty()) {
        launchFinder({});
        return;
    }
    const QString first = uriToLocalPath(uris.first());
    const QFileInfo fi(first);
    if (fi.exists())
        launchFinder({fi.isDir() ? fi.absoluteFilePath() : fi.absolutePath(), QStringLiteral("--select"), fi.absoluteFilePath()});
    else
        launchFinder({fi.absolutePath()});
}

void FileManagerService::showItemProperties(const QStringList &uris, const QString &) {
    if (uris.isEmpty()) {
        launchFinder({});
        return;
    }
    const QString first = uriToLocalPath(uris.first());
    const QFileInfo fi(first);
    if (fi.exists())
        launchFinder({fi.isDir() ? fi.absoluteFilePath() : fi.absolutePath(), QStringLiteral("--select"), fi.absoluteFilePath(), QStringLiteral("--info")});
    else
        launchFinder({fi.absolutePath()});
}

FileManager1Adaptor::FileManager1Adaptor(FileManagerService *service)
    : QDBusAbstractAdaptor(service)
    , m_service(service) {}

void FileManager1Adaptor::ShowFolders(const QStringList &URIs, const QString &StartupId) {
    m_service->showFolders(URIs, StartupId);
}

void FileManager1Adaptor::ShowItems(const QStringList &URIs, const QString &StartupId) {
    m_service->showItems(URIs, StartupId);
}

void FileManager1Adaptor::ShowItemProperties(const QStringList &URIs, const QString &StartupId) {
    m_service->showItemProperties(URIs, StartupId);
}
