# Tahoe Finder (`tahoe-finder`)

Native C++20 + Qt6 Quick **macOS 26 Tahoe Liquid Glass** file manager built for Omarchy + Hyprland.

## Features
- **Detached Floating Liquid Glass Sidebar** with inline macOS traffic lights (`Close` / `Minimize` / `Zoom`), `Recents`, `Favourites`, `Locations` (auto-detected volumes + Trash), and persistent color `Tags`.
- **Unified Liquid Glass Toolbar** with `< | >` history capsule, View Switcher (`Icon`, `List`, `Column`, `Gallery`), Sort/Group menu, Inspector / Tag / More capsule, and expandable Search pill.
- **All 4 macOS Finder Views**: Icon View (glossy MacTahoe folders, custom Tahoe folder tint colors, async photo/video/PDF thumbnails, live Icon Size Slider), List View (sortable columns + inline subfolder expansion), Column View (Miller columns + right preview column), and Gallery View (hero media stage + thumbnail filmstrip).
- **Spacebar Quick Look (`Space`)**: Floating Liquid Glass sheet supporting full-res images, lazy-loaded Qt6 Multimedia video/audio playback, multi-page Poppler PDF viewing, text/code preview, and Left/Right sibling stepping.
- **Full File Operations**: New Folder, Rename, Duplicate, Compress (`.zip`), Copy/Cut/Paste (`text/uri-list`), Freedesktop Trash + Undo (`Ctrl+Z`), Multi-Tab navigation (`Ctrl+T` / `Ctrl+W`), Path Bar breadcrumbs, and live Omarchy Dark/Light theme syncing.

## Keyboard Shortcuts
| Action | Shortcut |
|---|---|
| Icon / List / Column / Gallery View | `Ctrl+1` / `Ctrl+2` / `Ctrl+3` / `Ctrl+4` |
| Quick Look | `Space` |
| Open item / Go Up | `Enter` or `Ctrl+O` / `Backspace` or `Alt+Up` |
| Back / Forward | `Alt+Left` / `Alt+Right` |
| Toggle Preview Inspector | `Ctrl+Shift+P` |
| Search / Go to Folder | `Ctrl+F` / `Ctrl+Shift+G` or `Ctrl+L` |
| New Folder / Rename / Duplicate | `Ctrl+Shift+N` / `F2` / `Ctrl+D` |
| Copy / Cut / Paste | `Ctrl+C` / `Ctrl+X` / `Ctrl+V` |
| Move to Trash / Undo | `Delete` or `Ctrl+Backspace` / `Ctrl+Z` |
| Toggle Hidden Files | `Ctrl+Shift+.` or `Ctrl+H` |
| New Tab / Close Tab / New Window | `Ctrl+T` / `Ctrl+W` / `Ctrl+N` |

## Build & Test
```bash
./bin/build
./bin/test -V
cmake --install build --prefix ~/.local
```
