#include "theme.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextStream>

Theme::Theme(QObject *parent)
    : QObject(parent)
    , m_colorsPath(defaultColorsPath())
{
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this]() {
        reload();
        rearmWatcher();
    });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this]() {
        reload();
        rearmWatcher();
    });
    reload();
    rearmWatcher();
}

QString Theme::defaultColorsPath() const {
    const QString stateHome = qEnvironmentVariable("XDG_STATE_HOME");
    const QString base = stateHome.isEmpty()
        ? QDir::homePath() + QStringLiteral("/.local/state")
        : stateHome;
    return base + QStringLiteral("/omarchy/current/theme/colors.toml");
}

void Theme::setColorsPathForTesting(const QString &path) {
    m_colorsPath = path;
    reload();
    rearmWatcher();
}

void Theme::rearmWatcher() {
    if (!m_watcher.files().isEmpty())
        m_watcher.removePaths(m_watcher.files());
    if (!m_watcher.directories().isEmpty())
        m_watcher.removePaths(m_watcher.directories());

    QFileInfo fi(m_colorsPath);
    if (fi.exists()) {
        m_watcher.addPath(fi.absoluteFilePath());
        m_watcher.addPath(fi.absolutePath());
    } else {
        // Watch the nearest existing ancestor directory so theme installation is caught live.
        QDir dir(fi.absolutePath());
        while (!dir.exists() && dir.cdUp()) {}
        if (dir.exists())
            m_watcher.addPath(dir.absolutePath());
    }
}

void Theme::reload() {
    bool nextDark = true;
    QFile file(m_colorsPath);
    if (file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QTextStream in(&file);
        static const QRegularExpression bgRe(
            QStringLiteral("^\\s*background\\s*=\\s*[\"']?(#[0-9A-Fa-f]{6})[\"']?"));
        while (!in.atEnd()) {
            const QString line = in.readLine();
            const QRegularExpressionMatch m = bgRe.match(line);
            if (m.hasMatch()) {
                const QColor bg(m.captured(1));
                if (bg.isValid()) {
                    const double luma = bg.redF() * 0.299 + bg.greenF() * 0.587 + bg.blueF() * 0.114;
                    nextDark = luma < 0.5;
                }
                break;
            }
        }
    }

    if (nextDark != m_isDark) {
        m_isDark = nextDark;
        emit changed();
    }
}

// Authentic macOS 26 Tahoe Dark Mode & Light Mode Liquid Glass colors
QColor Theme::windowShell() const {
    return m_isDark ? QColor::fromRgbF(0.075, 0.088, 0.112, 0.72)
                    : QColor::fromRgbF(0.955, 0.962, 0.980, 0.80);
}
QColor Theme::windowBorder() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.18)
                    : QColor::fromRgbF(0.0, 0.0, 0.0, 0.13);
}
QColor Theme::sidebarGlass() const {
    // Translucent floating Liquid Glass sidebar card (matching tahoe_dark_finder_home.png)
    return m_isDark ? QColor::fromRgbF(0.130, 0.148, 0.184, 0.50)
                    : QColor::fromRgbF(0.985, 0.990, 1.0, 0.64);
}
QColor Theme::sidebarRim() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.17)
                    : QColor::fromRgbF(1.0, 1.0, 1.0, 0.92);
}
QColor Theme::sidebarRowHover() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.07)
                    : QColor::fromRgbF(0.0, 0.0, 0.0, 0.05);
}
QColor Theme::sidebarRowActive() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.13)
                    : QColor::fromRgbF(0.0, 0.0, 0.0, 0.085);
}
QColor Theme::canvasBg() const {
    return m_isDark ? QColor::fromRgbF(0.102, 0.112, 0.134, 0.93)
                    : QColor::fromRgbF(1.0, 1.0, 1.0, 0.95);
}
QColor Theme::canvasAltRow() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.028)
                    : QColor::fromRgbF(0.0, 0.0, 0.0, 0.026);
}
QColor Theme::hairline() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.085)
                    : QColor::fromRgbF(0.0, 0.0, 0.0, 0.075);
}
QColor Theme::pillGlass() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.085)
                    : QColor::fromRgbF(1.0, 1.0, 1.0, 0.76);
}
QColor Theme::pillGlassHover() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.145)
                    : QColor::fromRgbF(1.0, 1.0, 1.0, 0.92);
}
QColor Theme::pillGlassActive() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.21)
                    : QColor::fromRgbF(0.0, 0.0, 0.0, 0.09);
}
QColor Theme::pillRim() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.15)
                    : QColor::fromRgbF(0.0, 0.0, 0.0, 0.09);
}
QColor Theme::popoverBg() const {
    return m_isDark ? QColor::fromRgbF(0.115, 0.128, 0.158, 0.94)
                    : QColor::fromRgbF(0.98, 0.985, 1.0, 0.96);
}
QColor Theme::inspectorBg() const {
    return m_isDark ? QColor::fromRgbF(0.118, 0.128, 0.152, 0.92)
                    : QColor::fromRgbF(0.975, 0.980, 0.992, 0.95);
}
QColor Theme::textPrimary() const {
    return m_isDark ? QColor(QStringLiteral("#F3F5F8")) : QColor(QStringLiteral("#1D1D1F"));
}
QColor Theme::textSecondary() const {
    return m_isDark ? QColor::fromRgbF(0.95, 0.96, 0.98, 0.68)
                    : QColor::fromRgbF(0.11, 0.11, 0.12, 0.65);
}
QColor Theme::textTertiary() const {
    return m_isDark ? QColor::fromRgbF(0.95, 0.96, 0.98, 0.44)
                    : QColor::fromRgbF(0.11, 0.11, 0.12, 0.44);
}
QColor Theme::accentSoft() const {
    return m_isDark ? QColor::fromRgbF(0.04, 0.52, 1.0, 0.26)
                    : QColor::fromRgbF(0.04, 0.52, 1.0, 0.16);
}
QColor Theme::iconSelectBacking() const {
    return m_isDark ? QColor::fromRgbF(1.0, 1.0, 1.0, 0.12)
                    : QColor::fromRgbF(0.0, 0.0, 0.0, 0.08);
}
