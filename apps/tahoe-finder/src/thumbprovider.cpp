#include "thumbprovider.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QMimeDatabase>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QRunnable>
#include <QStandardPaths>
#include <QSvgRenderer>
#include <QUrlQuery>

#include <poppler/qt6/poppler-qt6.h>

namespace {

QString macTahoeBaseDir() {
    const QString dataHome = qEnvironmentVariable("XDG_DATA_HOME");
    const QString base = dataHome.isEmpty()
        ? QDir::homePath() + QStringLiteral("/.local/share")
        : dataHome;
    return base + QStringLiteral("/icons/MacTahoe");
}

QImage renderSvgFile(const QString &svgPath, int size) {
    if (svgPath.isEmpty() || !QFileInfo::exists(svgPath))
        return {};
    QSvgRenderer renderer(svgPath);
    if (!renderer.isValid())
        return {};
    QImage img(size, size, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.setRenderHint(QPainter::SmoothPixmapTransform, true);
    renderer.render(&p, QRectF(0, 0, size, size));
    return img;
}

QImage tintFolderImage(const QImage &src, const QString &colorId) {
    if (colorId.isEmpty() || src.isNull())
        return src;
    struct HueShift {
        const char *id;
        int hue;      // target HSV hue (0-359), -1 for grayscale
        double satMul;
    };
    static constexpr HueShift kShifts[] = {
        {"red", 3, 1.05},
        {"orange", 31, 1.08},
        {"yellow", 48, 1.10},
        {"green", 132, 0.96},
        {"blue", 206, 1.0},
        {"purple", 278, 0.95},
        {"gray", -1, 0.0},
    };
    int targetHue = -2;
    double satMul = 1.0;
    for (const auto &s : kShifts) {
        if (colorId == QLatin1String(s.id)) {
            targetHue = s.hue;
            satMul = s.satMul;
            break;
        }
    }
    if (targetHue == -2 || colorId == QLatin1String("blue"))
        return src;

    QImage out = src.convertToFormat(QImage::Format_ARGB32);
    for (int y = 0; y < out.height(); ++y) {
        QRgb *line = reinterpret_cast<QRgb *>(out.scanLine(y));
        for (int x = 0; x < out.width(); ++x) {
            const int a = qAlpha(line[x]);
            if (a == 0)
                continue;
            QColor c = QColor::fromRgba(line[x]);
            int h = 0, s = 0, v = 0;
            c.getHsv(&h, &s, &v);
            if (targetHue < 0) {
                s = static_cast<int>(s * 0.08);
            } else {
                h = targetHue;
                s = qBound(0, static_cast<int>(s * satMul), 255);
            }
            c.setHsv(h, s, v, a);
            line[x] = c.rgba();
        }
    }
    return out.convertToFormat(QImage::Format_ARGB32_Premultiplied);
}

QImage paintFallbackFolder(int size, const QString &colorId) {
    QColor topCol(QStringLiteral("#64C3FF"));
    QColor botCol(QStringLiteral("#2D95F0"));
    if (colorId == QLatin1String("red")) { topCol = QColor("#FF6961"); botCol = QColor("#D9382E"); }
    else if (colorId == QLatin1String("orange")) { topCol = QColor("#FFB340"); botCol = QColor("#E07B00"); }
    else if (colorId == QLatin1String("yellow")) { topCol = QColor("#FFE055"); botCol = QColor("#D9AC00"); }
    else if (colorId == QLatin1String("green")) { topCol = QColor("#4CD964"); botCol = QColor("#24A843"); }
    else if (colorId == QLatin1String("purple")) { topCol = QColor("#D084FF"); botCol = QColor("#9C42D6"); }
    else if (colorId == QLatin1String("gray")) { topCol = QColor("#AEAEB2"); botCol = QColor("#7C7C82"); }

    QImage img(size, size, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing, true);

    const qreal pad = size * 0.08;
    const qreal w = size - pad * 2;
    const qreal h = size * 0.68;
    const qreal topY = size * 0.16;

    // Back tab
    QPainterPath back;
    back.addRoundedRect(QRectF(pad, topY, w * 0.42, h * 0.35), size * 0.06, size * 0.06);
    back.addRoundedRect(QRectF(pad, topY + size * 0.07, w, h * 0.78), size * 0.08, size * 0.08);
    p.fillPath(back, topCol.darker(112));

    // Front glass face
    QLinearGradient grad(0, topY + size * 0.13, 0, topY + h);
    grad.setColorAt(0.0, topCol);
    grad.setColorAt(1.0, botCol);
    QPainterPath front;
    front.addRoundedRect(QRectF(pad, topY + size * 0.13, w, h * 0.87), size * 0.09, size * 0.09);
    p.fillPath(front, grad);
    p.setPen(QPen(QColor::fromRgbF(1, 1, 1, 0.35), qMax(1.0, size * 0.015)));
    p.drawPath(front);
    return img;
}

QImage matchTahoeSkyBlue(const QImage &src) {
    if (src.isNull())
        return src;
    // Calibrate MacTahoe's pastel default-folder.svg (#7CC1EA->#56A1D3) directly to
    // shipping macOS 26 Tahoe Dark Mode folder sky-blue (#60C2F1->#43ABE0), keeping
    // the crisp bright white top glass lip untouched.
    QImage out = src.convertToFormat(QImage::Format_ARGB32);
    for (int y = 0; y < out.height(); ++y) {
        QRgb *line = reinterpret_cast<QRgb *>(out.scanLine(y));
        for (int x = 0; x < out.width(); ++x) {
            const int a = qAlpha(line[x]);
            if (a == 0)
                continue;
            QColor c = QColor::fromRgba(line[x]);
            int h = 0, s = 0, v = 0;
            c.getHsv(&h, &s, &v);
            if (s > 36 && h >= 185 && h <= 225) {
                h = 199;
                s = qBound(0, static_cast<int>(s * 1.28), 215);
                v = qBound(0, static_cast<int>(v * 1.02), 252);
                c.setHsv(h, s, v, a);
                line[x] = c.rgba();
            }
        }
    }
    return out.convertToFormat(QImage::Format_ARGB32_Premultiplied);
}

QImage renderFolderIcon(const QString &path, int size, const QString &colorId) {
    const QString home = QDir::homePath();
    const QString lowerName = QFileInfo(path).fileName().toLower();
    const QString places = macTahoeBaseDir() + QStringLiteral("/places/scalable/");

    QString svgName = QStringLiteral("default-folder.svg");
    if (path == home) svgName = QStringLiteral("default-user-home.svg");
    else if (path == home + QStringLiteral("/Desktop") || lowerName == QLatin1String("desktop")) svgName = QStringLiteral("default-user-desktop.svg");
    else if (path == home + QStringLiteral("/Documents") || lowerName == QLatin1String("documents")) svgName = QStringLiteral("default-folder-documents.svg");
    else if (path == home + QStringLiteral("/Downloads") || lowerName == QLatin1String("downloads")) svgName = QStringLiteral("default-folder-download.svg");
    else if (path == home + QStringLiteral("/Pictures") || lowerName == QLatin1String("pictures")) svgName = QStringLiteral("default-folder-pictures.svg");
    else if (path == home + QStringLiteral("/Videos") || lowerName == QLatin1String("videos") || lowerName == QLatin1String("movies")) svgName = QStringLiteral("default-folder-video.svg");
    else if (path == home + QStringLiteral("/Music") || lowerName == QLatin1String("music")) svgName = QStringLiteral("default-folder-music.svg");
    else if (lowerName == QLatin1String("projects")) svgName = QStringLiteral("default-folder-projects.svg");
    else if (lowerName == QLatin1String("work") || lowerName == QLatin1String("code")) svgName = QStringLiteral("default-folder-code.svg");
    else if (lowerName == QLatin1String("public")) svgName = QStringLiteral("default-folder-publicshare.svg");

    QImage img = renderSvgFile(places + svgName, size);
    if (img.isNull())
        img = renderSvgFile(places + QStringLiteral("default-folder.svg"), size);
    if (img.isNull())
        return paintFallbackFolder(size, colorId);
    img = matchTahoeSkyBlue(img);
    return tintFolderImage(img, colorId);
}

QImage paintDocumentFallback(const QString &ext, int size) {
    QImage img(size, size, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing, true);

    const qreal w = size * 0.72;
    const qreal h = size * 0.86;
    const qreal x = (size - w) * 0.5;
    const qreal y = (size - h) * 0.5;
    const qreal fold = w * 0.26;
    const qreal r = size * 0.07;

    QPainterPath sheet;
    sheet.moveTo(x + r, y);
    sheet.lineTo(x + w - fold, y);
    sheet.lineTo(x + w, y + fold);
    sheet.lineTo(x + w, y + h - r);
    sheet.quadTo(x + w, y + h, x + w - r, y + h);
    sheet.lineTo(x + r, y + h);
    sheet.quadTo(x, y + h, x, y + h - r);
    sheet.lineTo(x, y + r);
    sheet.quadTo(x, y, x + r, y);
    sheet.closeSubpath();

    QLinearGradient bg(0, y, 0, y + h);
    bg.setColorAt(0.0, QColor(QStringLiteral("#F7F8FA")));
    bg.setColorAt(1.0, QColor(QStringLiteral("#E2E5EC")));
    p.fillPath(sheet, bg);
    p.setPen(QPen(QColor(0, 0, 0, 38), qMax(1.0, size * 0.015)));
    p.drawPath(sheet);

    // Folded corner
    QPainterPath corner;
    corner.moveTo(x + w - fold, y);
    corner.lineTo(x + w - fold, y + fold);
    corner.lineTo(x + w, y + fold);
    corner.closeSubpath();
    p.fillPath(corner, QColor(0, 0, 0, 26));

    // Extension badge
    const QString label = ext.left(5).toUpper();
    if (!label.isEmpty() && size >= 40) {
        QFont f(QStringLiteral("Adwaita Sans"));
        f.setPixelSize(qMax(9, static_cast<int>(size * 0.16)));
        f.setWeight(QFont::Bold);
        p.setFont(f);
        p.setPen(QColor(QStringLiteral("#4A5160")));
        p.drawText(QRectF(x, y + h * 0.52, w, h * 0.36), Qt::AlignCenter, label);
    }
    return img;
}

QImage renderMimeIcon(const QString &path, int size) {
    static const QMimeDatabase db;
    const QMimeType mt = db.mimeTypeForFile(path);
    const QString mimesDir = macTahoeBaseDir() + QStringLiteral("/mimes/scalable/");

    QStringList candidates;
    if (!mt.iconName().isEmpty())
        candidates << mt.iconName();
    if (!mt.genericIconName().isEmpty())
        candidates << mt.genericIconName();
    QString slashName = mt.name();
    slashName.replace(QLatin1Char('/'), QLatin1Char('-'));
    if (!slashName.isEmpty())
        candidates << slashName;

    const QString ext = QFileInfo(path).suffix().toLower();
    if (ext == QLatin1String("md") || ext == QLatin1String("markdown"))
        candidates.prepend(QStringLiteral("text-markdown"));
    else if (ext == QLatin1String("json"))
        candidates.prepend(QStringLiteral("application-json"));
    else if (ext == QLatin1String("sh") || ext == QLatin1String("bash") || ext == QLatin1String("zsh"))
        candidates.prepend(QStringLiteral("application-x-shellscript"));
    else if (ext == QLatin1String("py"))
        candidates.prepend(QStringLiteral("text-x-python"));
    else if (ext == QLatin1String("ts") || ext == QLatin1String("tsx") || ext == QLatin1String("js") || ext == QLatin1String("jsx"))
        candidates.prepend(QStringLiteral("text-javascript"));
    else if (ext == QLatin1String("zip") || ext == QLatin1String("tar") || ext == QLatin1String("gz") || ext == QLatin1String("7z"))
        candidates.prepend(QStringLiteral("application-archive-zip"));
    else if (ext == QLatin1String("pdf"))
        candidates.prepend(QStringLiteral("application-pdf"));

    for (const QString &cand : candidates) {
        const QString full = mimesDir + cand + QStringLiteral(".svg");
        if (QFileInfo::exists(full)) {
            QImage img = renderSvgFile(full, size);
            if (!img.isNull())
                return img;
        }
    }
    return paintDocumentFallback(ext, size);
}

QImage frameThumbnail(const QImage &raw, int targetSize, bool isVideo) {
    if (raw.isNull())
        return {};
    const int pad = qMax(2, targetSize / 16);
    const int avail = targetSize - pad * 2;
    QImage scaled = raw.scaled(avail, avail, Qt::KeepAspectRatio, Qt::SmoothTransformation);

    QImage canvas(targetSize, targetSize, QImage::Format_ARGB32_Premultiplied);
    canvas.fill(Qt::transparent);
    QPainter p(&canvas);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.setRenderHint(QPainter::SmoothPixmapTransform, true);

    const qreal x = (targetSize - scaled.width()) * 0.5;
    const qreal y = (targetSize - scaled.height()) * 0.5;
    const QRectF r(x, y, scaled.width(), scaled.height());
    const qreal rad = qMax(4.0, qMin(10.0, targetSize * 0.08));

    // Subtle macOS drop shadow under thumbnail
    p.setPen(Qt::NoPen);
    p.setBrush(QColor(0, 0, 0, 56));
    p.drawRoundedRect(r.translated(0, 1.5), rad, rad);

    QPainterPath clip;
    clip.addRoundedRect(r, rad, rad);
    p.save();
    p.setClipPath(clip);
    p.drawImage(r, scaled);

    if (isVideo && targetSize >= 48) {
        // Subtle play glyph badge in center of video thumbnails
        const qreal d = qBound(18.0, targetSize * 0.28, 36.0);
        const QRectF circle(r.center().x() - d * 0.5, r.center().y() - d * 0.5, d, d);
        p.setBrush(QColor(0, 0, 0, 145));
        p.setPen(QPen(QColor(255, 255, 255, 195), 1.3));
        p.drawEllipse(circle);

        QPainterPath tri;
        const qreal cx = circle.center().x();
        const qreal cy = circle.center().y();
        const qreal s = d * 0.24;
        tri.moveTo(cx - s * 0.65, cy - s);
        tri.lineTo(cx + s * 1.15, cy);
        tri.lineTo(cx - s * 0.65, cy + s);
        tri.closeSubpath();
        p.fillPath(tri, Qt::white);
    }
    p.restore();

    // Crisp hairline border around photo/video thumbnail
    p.setPen(QPen(QColor(255, 255, 255, 58), 1.0));
    p.setBrush(Qt::NoBrush);
    p.drawRoundedRect(r, rad, rad);
    return canvas;
}

QString diskCacheKey(const QString &path, qint64 mtime, qint64 fileSize, const QString &tag) {
    QCryptographicHash h(QCryptographicHash::Sha1);
    h.addData(path.toUtf8());
    h.addData(QByteArray::number(mtime));
    h.addData(QByteArray::number(fileSize));
    h.addData(tag.toUtf8());
    return QString::fromLatin1(h.result().toHex()) + QStringLiteral(".png");
}

QImage loadVideoThumbnail(const QString &path, qint64 mtime, qint64 fileSize, int size) {
    const QString cachePath = ThumbImageProvider::cacheDir() + QLatin1Char('/') +
                              diskCacheKey(path, mtime, fileSize, QStringLiteral("vid256"));
    if (QFileInfo::exists(cachePath)) {
        QImage cached(cachePath);
        if (!cached.isNull())
            return frameThumbnail(cached, size, true);
    }

    QDir().mkpath(ThumbImageProvider::cacheDir());
    bool ok = false;
    {
        QProcess proc;
        proc.start(QStringLiteral("ffmpegthumbnailer"),
                   {QStringLiteral("-i"), path, QStringLiteral("-o"), cachePath,
                    QStringLiteral("-s"), QStringLiteral("320"), QStringLiteral("-q"), QStringLiteral("8")});
        if (proc.waitForFinished(4000) && proc.exitCode() == 0 && QFileInfo::exists(cachePath))
            ok = true;
    }
    if (!ok) {
        QProcess proc;
        proc.start(QStringLiteral("ffmpeg"),
                   {QStringLiteral("-y"), QStringLiteral("-loglevel"), QStringLiteral("error"),
                    QStringLiteral("-ss"), QStringLiteral("00:00:01"), QStringLiteral("-i"), path,
                    QStringLiteral("-frames:v"), QStringLiteral("1"),
                    QStringLiteral("-vf"), QStringLiteral("scale=320:-1"), cachePath});
        if (proc.waitForFinished(5000) && proc.exitCode() == 0 && QFileInfo::exists(cachePath))
            ok = true;
    }
    if (ok) {
        QImage raw(cachePath);
        if (!raw.isNull())
            return frameThumbnail(raw, size, true);
    }
    return renderMimeIcon(path, size);
}

QImage loadPdfPage(const QString &path, int pageIndex, int targetWidth) {
    std::unique_ptr<Poppler::Document> doc = Poppler::Document::load(path);
    if (!doc || doc->isLocked() || doc->numPages() <= 0)
        return {};
    const int idx = qBound(0, pageIndex, doc->numPages() - 1);
    std::unique_ptr<Poppler::Page> page = doc->page(idx);
    if (!page)
        return {};
    doc->setRenderHint(Poppler::Document::Antialiasing, true);
    doc->setRenderHint(Poppler::Document::TextAntialiasing, true);

    const QSizeF pts = page->pageSizeF();
    const double dpi = pts.width() > 0 ? (static_cast<double>(targetWidth) * 72.0 / pts.width()) : 110.0;
    const double clampedDpi = qBound(36.0, dpi, 220.0);
    return page->renderToImage(clampedDpi, clampedDpi);
}

class ThumbResponse : public QQuickImageResponse {
public:
    ThumbResponse(QThreadPool *pool, QMutex *cacheMutex, QCache<QString, QImage> *ramCache,
                  const QString &id, const QSize &requestedSize)
    {
        auto *job = new Job(this, cacheMutex, ramCache, id, requestedSize);
        pool->start(job);
    }

    QQuickTextureFactory *textureFactory() const override {
        return m_image.isNull() ? nullptr : QQuickTextureFactory::textureFactoryForImage(m_image);
    }

    void complete(const QImage &img) {
        m_image = img;
        emit finished();
    }

private:
    class Job : public QRunnable {
    public:
        Job(ThumbResponse *resp, QMutex *mutex, QCache<QString, QImage> *cache,
            const QString &id, const QSize &reqSize)
            : m_resp(resp), m_mutex(mutex), m_cache(cache), m_id(id), m_reqSize(reqSize)
        {}

        void run() override {
            QImage result;
            const int qpos = m_id.indexOf(QLatin1Char('?'));
            const QString route = qpos >= 0 ? m_id.left(qpos) : m_id;
            const QUrlQuery query(qpos >= 0 ? m_id.mid(qpos + 1) : QString());

            QString path;
            const QString b64 = query.queryItemValue(QStringLiteral("b64"));
            if (!b64.isEmpty()) {
                path = QString::fromUtf8(QByteArray::fromBase64(b64.toUtf8(), QByteArray::Base64UrlEncoding));
            } else {
                path = QUrl::fromPercentEncoding(query.queryItemValue(QStringLiteral("path"), QUrl::FullyEncoded).toUtf8());
                if (path.contains(QLatin1String("%2F")) || path.contains(QLatin1String("%2f")))
                    path = QUrl::fromPercentEncoding(path.toUtf8());
            }
            const int size = qBound(24, query.queryItemValue(QStringLiteral("size")).toInt() > 0
                                            ? query.queryItemValue(QStringLiteral("size")).toInt()
                                            : (m_reqSize.width() > 0 ? m_reqSize.width() : 128),
                                    1400);

            if (route == QLatin1String("pdfpage")) {
                const int page = query.queryItemValue(QStringLiteral("page")).toInt();
                const QString ramKey = QStringLiteral("pdf:%1:%2:%3").arg(path).arg(page).arg(size);
                {
                    QMutexLocker lock(m_mutex);
                    if (QImage *hit = m_cache->object(ramKey))
                        result = *hit;
                }
                if (result.isNull()) {
                    result = loadPdfPage(path, page, size);
                    if (!result.isNull()) {
                        QMutexLocker lock(m_mutex);
                        m_cache->insert(ramKey, new QImage(result), 4);
                    }
                }
            } else {
                const QString mtimeStr = query.queryItemValue(QStringLiteral("mtime"));
                const QString folderColor = query.queryItemValue(QStringLiteral("color"));
                const QString ramKey = QStringLiteral("f:%1:%2:%3:%4").arg(path, mtimeStr, folderColor).arg(size);

                {
                    QMutexLocker lock(m_mutex);
                    if (QImage *hit = m_cache->object(ramKey))
                        result = *hit;
                }

                if (result.isNull()) {
                    QFileInfo fi(path);
                    const bool isDir = fi.isDir();
                    const QString mtype = ThumbImageProvider::mediaTypeForPath(path, isDir);

                    if (isDir) {
                        result = renderFolderIcon(path, size, folderColor);
                    } else if (mtype == QLatin1String("image")) {
                        if (fi.suffix().compare(QLatin1String("svg"), Qt::CaseInsensitive) == 0) {
                            QImage raw = renderSvgFile(path, size);
                            result = raw.isNull() ? renderMimeIcon(path, size) : frameThumbnail(raw, size, false);
                        } else {
                            QImageReader reader(path);
                            reader.setAutoTransform(true);
                            const QSize orig = reader.size();
                            if (orig.isValid() && (orig.width() > size || orig.height() > size)) {
                                reader.setScaledSize(orig.scaled(size, size, Qt::KeepAspectRatio));
                            }
                            QImage raw = reader.read();
                            result = raw.isNull() ? renderMimeIcon(path, size) : frameThumbnail(raw, size, false);
                        }
                    } else if (mtype == QLatin1String("video")) {
                        result = loadVideoThumbnail(path, fi.lastModified().toMSecsSinceEpoch(), fi.size(), size);
                    } else if (mtype == QLatin1String("pdf")) {
                        const QString cachePath = ThumbImageProvider::cacheDir() + QLatin1Char('/') +
                                                  diskCacheKey(path, fi.lastModified().toMSecsSinceEpoch(), fi.size(), QStringLiteral("pdf220"));
                        QImage raw;
                        if (QFileInfo::exists(cachePath))
                            raw = QImage(cachePath);
                        if (raw.isNull()) {
                            raw = loadPdfPage(path, 0, 220);
                            if (!raw.isNull()) {
                                QDir().mkpath(ThumbImageProvider::cacheDir());
                                raw.save(cachePath, "PNG");
                            }
                        }
                        result = raw.isNull() ? renderMimeIcon(path, size) : frameThumbnail(raw, size, false);
                    } else {
                        result = renderMimeIcon(path, size);
                    }

                    if (!result.isNull()) {
                        QMutexLocker lock(m_mutex);
                        m_cache->insert(ramKey, new QImage(result), 1);
                    }
                }
            }

            QMetaObject::invokeMethod(m_resp, [resp = m_resp, result]() {
                resp->complete(result);
            }, Qt::QueuedConnection);
        }

        ThumbResponse *m_resp;
        QMutex *m_mutex;
        QCache<QString, QImage> *m_cache;
        QString m_id;
        QSize m_reqSize;
    };

    QImage m_image;
};

} // namespace

ThumbImageProvider::ThumbImageProvider()
    : m_ramCache(600)
{
    m_pool.setMaxThreadCount(qBound(2, QThread::idealThreadCount() / 2, 6));
}

ThumbImageProvider::~ThumbImageProvider() {
    m_pool.waitForDone(2000);
}

QString ThumbImageProvider::cacheDir() {
    const QString cacheHome = qEnvironmentVariable("XDG_CACHE_HOME");
    const QString base = cacheHome.isEmpty()
        ? QDir::homePath() + QStringLiteral("/.cache")
        : cacheHome;
    return base + QStringLiteral("/tahoe-finder/thumbs");
}

QString ThumbImageProvider::mediaTypeForPath(const QString &path, bool isDir) {
    if (isDir)
        return QStringLiteral("folder");
    const QString ext = QFileInfo(path).suffix().toLower();
    static const QSet<QString> kImageExts = {
        "png", "jpg", "jpeg", "webp", "gif", "bmp", "tif", "tiff", "ico", "svg", "avif", "heic", "jfif"
    };
    static const QSet<QString> kVideoExts = {
        "mp4", "mkv", "mov", "webm", "avi", "m4v", "flv", "wmv", "mpg", "mpeg", "ogv"
    };
    static const QSet<QString> kAudioExts = {
        "mp3", "flac", "wav", "ogg", "m4a", "aac", "opus", "wma", "aiff"
    };
    static const QSet<QString> kArchiveExts = {
        "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar", "zst", "deb", "rpm", "dmg", "iso"
    };
    static const QSet<QString> kTextExts = {
        "txt", "md", "markdown", "json", "yaml", "yml", "toml", "ini", "conf", "cfg", "env",
        "sh", "bash", "zsh", "fish", "py", "js", "jsx", "ts", "tsx", "c", "h", "cpp", "hpp",
        "cc", "rs", "go", "java", "kt", "swift", "rb", "php", "html", "htm", "css", "scss",
        "xml", "svg", "qml", "lua", "sql", "csv", "log", "gitignore", "dockerfile", "cmake"
    };

    if (kImageExts.contains(ext)) return QStringLiteral("image");
    if (kVideoExts.contains(ext)) return QStringLiteral("video");
    if (kAudioExts.contains(ext)) return QStringLiteral("audio");
    if (ext == QLatin1String("pdf")) return QStringLiteral("pdf");
    if (kArchiveExts.contains(ext)) return QStringLiteral("archive");
    if (kTextExts.contains(ext)) return QStringLiteral("text");

    const QString base = QFileInfo(path).fileName().toLower();
    if (base == QLatin1String("readme") || base == QLatin1String("license") ||
        base == QLatin1String("makefile") || base == QLatin1String("cmakelists.txt"))
        return QStringLiteral("text");

    static const QMimeDatabase db;
    const QString mime = db.mimeTypeForFile(path, QMimeDatabase::MatchExtension).name();
    if (mime.startsWith(QLatin1String("text/"))) return QStringLiteral("text");
    if (mime.startsWith(QLatin1String("image/"))) return QStringLiteral("image");
    if (mime.startsWith(QLatin1String("video/"))) return QStringLiteral("video");
    if (mime.startsWith(QLatin1String("audio/"))) return QStringLiteral("audio");
    return QStringLiteral("other");
}

QQuickImageResponse *ThumbImageProvider::requestImageResponse(const QString &id, const QSize &requestedSize) {
    return new ThumbResponse(&m_pool, &m_cacheMutex, &m_ramCache, id, requestedSize);
}
