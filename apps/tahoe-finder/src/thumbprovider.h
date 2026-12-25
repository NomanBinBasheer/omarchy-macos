#pragma once

#include <QCache>
#include <QMutex>
#include <QQuickAsyncImageProvider>
#include <QThreadPool>

// Asynchronous thumbnail, PDF page, and MacTahoe icon provider.
// Runs all disk I/O, image decoding, ffmpegthumbnailer, and Poppler PDF rendering
// off the GUI thread so directory scrolling stays locked at 60fps.
class ThumbImageProvider : public QQuickAsyncImageProvider {
public:
    ThumbImageProvider();
    ~ThumbImageProvider() override;

    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;

    static QString cacheDir();
    static QString mediaTypeForPath(const QString &path, bool isDir);

private:
    QThreadPool m_pool;
    QMutex m_cacheMutex;
    QCache<QString, QImage> m_ramCache;
};
