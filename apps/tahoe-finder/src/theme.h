#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QObject>
#include <QString>

// Follows Omarchy's active theme (dark or light) live via colors.toml,
// exposing authentic macOS 26 Tahoe Liquid Glass surface & rim tokens.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool isDark READ isDark NOTIFY changed)
    Q_PROPERTY(QString uiFont READ uiFont CONSTANT)
    Q_PROPERTY(QString monoFont READ monoFont CONSTANT)

    // macOS 26 Tahoe Liquid Glass material tokens
    Q_PROPERTY(QColor windowShell READ windowShell NOTIFY changed)
    Q_PROPERTY(QColor windowBorder READ windowBorder NOTIFY changed)
    Q_PROPERTY(QColor sidebarGlass READ sidebarGlass NOTIFY changed)
    Q_PROPERTY(QColor sidebarRim READ sidebarRim NOTIFY changed)
    Q_PROPERTY(QColor sidebarRowHover READ sidebarRowHover NOTIFY changed)
    Q_PROPERTY(QColor sidebarRowActive READ sidebarRowActive NOTIFY changed)
    Q_PROPERTY(QColor canvasBg READ canvasBg NOTIFY changed)
    Q_PROPERTY(QColor canvasAltRow READ canvasAltRow NOTIFY changed)
    Q_PROPERTY(QColor hairline READ hairline NOTIFY changed)
    Q_PROPERTY(QColor pillGlass READ pillGlass NOTIFY changed)
    Q_PROPERTY(QColor pillGlassHover READ pillGlassHover NOTIFY changed)
    Q_PROPERTY(QColor pillGlassActive READ pillGlassActive NOTIFY changed)
    Q_PROPERTY(QColor pillRim READ pillRim NOTIFY changed)
    Q_PROPERTY(QColor popoverBg READ popoverBg NOTIFY changed)
    Q_PROPERTY(QColor inspectorBg READ inspectorBg NOTIFY changed)
    Q_PROPERTY(QColor textPrimary READ textPrimary NOTIFY changed)
    Q_PROPERTY(QColor textSecondary READ textSecondary NOTIFY changed)
    Q_PROPERTY(QColor textTertiary READ textTertiary NOTIFY changed)
    Q_PROPERTY(QColor accent READ accent NOTIFY changed)
    Q_PROPERTY(QColor accentSoft READ accentSoft NOTIFY changed)
    Q_PROPERTY(QColor iconSelectBacking READ iconSelectBacking NOTIFY changed)

public:
    explicit Theme(QObject *parent = nullptr);

    bool isDark() const { return m_isDark; }
    QString uiFont() const { return QStringLiteral("Adwaita Sans"); }
    QString monoFont() const { return QStringLiteral("JetBrainsMono Nerd Font"); }

    QColor windowShell() const;
    QColor windowBorder() const;
    QColor sidebarGlass() const;
    QColor sidebarRim() const;
    QColor sidebarRowHover() const;
    QColor sidebarRowActive() const;
    QColor canvasBg() const;
    QColor canvasAltRow() const;
    QColor hairline() const;
    QColor pillGlass() const;
    QColor pillGlassHover() const;
    QColor pillGlassActive() const;
    QColor pillRim() const;
    QColor popoverBg() const;
    QColor inspectorBg() const;
    QColor textPrimary() const;
    QColor textSecondary() const;
    QColor textTertiary() const;
    QColor accent() const { return QColor(QStringLiteral("#0A84FF")); }
    QColor accentSoft() const;
    QColor iconSelectBacking() const;

    void setColorsPathForTesting(const QString &path);
    void reload();

signals:
    void changed();

private:
    void rearmWatcher();
    QString defaultColorsPath() const;

    QString m_colorsPath;
    QFileSystemWatcher m_watcher;
    bool m_isDark = true;
};
