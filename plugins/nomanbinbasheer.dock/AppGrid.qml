import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// macOS 26 Tahoe Applications Launcher (Liquid Glass — Dark & Light).
// Matches shipping macOS 26 Tahoe:
//  - Clear smoked Dark Liquid Glass (or airy Light Liquid Glass) floating over an unblurred desktop
//  - Crisp luminous Fresnel perimeter rim & subtle ambient drop shadow
//  - Open borderless top header: App Store "A" glyph + "Applications" TextInput + circular "•••" View menu
//  - Flat, borderless horizontally-scrollable glass category pills
//  - Top 5-app Suggestions row separated by a hairline divider above the A–Z 5-column Grid (or spacious List)
//  - No heavy default highlight box on open; subtle Liquid Glass focus on hover, typing, or arrow-key navigation
Item {
  id: root

  property var appLibrary: null
  property var dock: null

  property bool opened: false
  property bool dragging: false
  property var dragEntry: null
  property point dragPoint
  property var uninstallEntry: null
  property var menuEntry: null
  property point menuPoint
  property bool viewMenuOpen: false

  property string filterText: ""
  property string activeCategory: ""
  property bool listView: false
  onListViewChanged: {
    Qt.callLater(function() {
      if (root.listView && list) list.positionViewAtBeginning()
      else if (!root.listView && grid) grid.positionViewAtBeginning()
    })
  }
  property int selectedIndex: 0
  property bool keyboardNavActive: false
  property var apps: []
  property var suggestedApps: []

  readonly property bool showSuggestions: root.filterText.trim() === "" && root.activeCategory === "" && root.suggestedApps.length > 0
  readonly property int suggestionOffset: showSuggestions ? root.suggestedApps.length : 0
  readonly property int totalNavItems: suggestionOffset + root.apps.length

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property color themeBg: Commons.Color.menu.background
  readonly property color themeFg: Commons.Color.menu.text
  readonly property bool isDark: (themeBg.r * 0.299 + themeBg.g * 0.587 + themeBg.b * 0.114) < 0.5
  readonly property string sfSuffix: isDark ? "" : "-dark"

  // Authentic macOS 26 Tahoe Liquid Glass material tokens
  // Card alpha (0.46 dark / 0.58 light) sits above Hyprland ignore_alpha=0.32 for rich refractive blur,
  // while letting wallpaper & underlying windows glow softly through the glass.
  readonly property color glassCardFill: isDark
    ? Qt.rgba(0.055, 0.072, 0.112, 0.46)
    : Qt.rgba(0.95, 0.96, 0.99, 0.58)
  readonly property color glassOuterRim: isDark
    ? Qt.rgba(1, 1, 1, 0.28)
    : Qt.rgba(1, 1, 1, 0.88)
  readonly property color glassInnerHairline: isDark
    ? Qt.rgba(1, 1, 1, 0.14)
    : Qt.rgba(0, 0, 0, 0.09)
  readonly property color glassPillInactive: isDark
    ? Qt.rgba(1, 1, 1, 0.10)
    : Qt.rgba(1, 1, 1, 0.52)
  readonly property color glassPillHover: isDark
    ? Qt.rgba(1, 1, 1, 0.17)
    : Qt.rgba(1, 1, 1, 0.72)
  readonly property color glassPillActive: isDark
    ? Qt.rgba(1, 1, 1, 0.27)
    : Qt.rgba(1, 1, 1, 0.92)
  readonly property color glassTileSelected: isDark
    ? Qt.rgba(1, 1, 1, 0.13)
    : Qt.rgba(1, 1, 1, 0.44)
  readonly property color glassTileHover: isDark
    ? Qt.rgba(1, 1, 1, 0.09)
    : Qt.rgba(1, 1, 1, 0.32)
  readonly property color glassTileBorder: isDark
    ? Qt.rgba(1, 1, 1, 0.20)
    : Qt.rgba(1, 1, 1, 0.65)
  readonly property color glassPopoverFill: isDark
    ? Qt.rgba(0.085, 0.102, 0.148, 0.88)
    : Qt.rgba(0.97, 0.98, 1.0, 0.94)
  readonly property color primaryText: isDark ? "#F5F7FA" : "#1D1D1F"
  readonly property color appleBlue: "#0A84FF"

  // Exact macOS 26 Tahoe category capsules (clicking active pill toggles back to all apps)
  readonly property var categoryTabs: [
    { id: "utilities", label: "Utilities" },
    { id: "productivity", label: "Productivity & Finance" },
    { id: "social", label: "Social" },
    { id: "development", label: "Developer Tools" },
    { id: "internet", label: "Internet" },
    { id: "creative", label: "Creativity" }
  ]

  // Exact macOS 26 Tahoe Applications proportions (5 columns, compact floating card)
  readonly property int iconSize: Math.round(62 * Style.fontScale)
  readonly property int labelHeight: Math.ceil(labelMetrics.height)
  readonly property int cellPadding: Style.space(8)
  readonly property int cellWidth: Math.round(iconSize * 2.02)
  readonly property int cellHeight: cellPadding * 2 + iconSize + Style.space(6) + labelHeight
  readonly property int maxColumns: 5
  readonly property int visibleRows: 4
  readonly property int sideInset: Style.space(18)
  readonly property int headerBarHeight: Style.space(52)
  readonly property int categoryRowHeight: Style.space(44)
  readonly property int topChromeHeight: headerBarHeight + 1 + categoryRowHeight
  readonly property int screenMargin: Style.space(48)

  readonly property int cardWidth: Math.min(panel.width - screenMargin * 2, maxColumns * cellWidth + sideInset * 2)
  readonly property int columns: Math.max(1, Math.floor((cardWidth - sideInset * 2) / cellWidth))
  readonly property int gridWidth: columns * cellWidth
  readonly property int cardHeight: Math.min(panel.height - screenMargin * 2, topChromeHeight + visibleRows * cellHeight + Style.space(26))

  function classifyEntry(entry) {
    if (!entry) return "utilities"
    var cats = []
    if (entry.categories) {
      for (var i = 0; i < entry.categories.length; i++) cats.push(String(entry.categories[i] || "").toLowerCase())
    }
    var catStr = cats.join(" ")
    var name = String((root.appLibrary ? root.appLibrary.entryName(entry) : entry.name) || "").toLowerCase()
    var id = String(entry.id || "").toLowerCase()
    var combined = name + " " + id + " " + catStr

    if (/development|ide|programming|terminal|console|shell|code|cursor|ghostty|alacritty|kitty|foot|docker|github|claude|codex|antigravity|cmake|git|opencode|nvim|vim|helix/.test(combined))
      return "development"
    if (/chat|instantmessaging|discord|slack|telegram|signal|whatsapp|social|email|mail|hey|zoom|meet/.test(combined))
      return "social"
    if (/webbrowser|browser|network|chrome|chromium|firefox|brave|safari|zen|chatgpt|maps|web/.test(combined))
      return "internet"
    if (/graphics|audio|video|music|photography|figma|kdenlive|obs|pinta|gimp|blender|spotify|cliamp|flowtunes|fantasi|omaview|fizzy|game/.test(combined))
      return "creative"
    if (/office|productivity|basecamp|obsidian|notes|omawrite|plain|libreoffice|1password|bitwarden|calendar|document|xournal|hubstaff/.test(combined))
      return "productivity"
    return "utilities"
  }

  function buildSuggestions(allEntries) {
    var out = []
    var seen = ({})
    var byId = ({})
    for (var i = 0; i < allEntries.length; i++) {
      var e = allEntries[i]
      if (e && e.id) byId[String(e.id).toLowerCase()] = e
    }

    // 1. Prefer pinned / ordered Dock apps (most-used everyday apps on this Mac-style desktop)
    var pinIds = []
    if (root.dock) {
      if (root.dock.order && root.dock.order.length > 0) {
        for (var o = 0; o < root.dock.order.length; o++) pinIds.push(String(root.dock.order[o]))
      }
      var cfgPins = DockModel.pinnedIds(root.dock.dockConfig || ({}), root.dock.defaultDockConfig || ({}))
      for (var p = 0; p < cfgPins.length; p++) pinIds.push(String(cfgPins[p]))
    }
    for (var k = 0; k < pinIds.length && out.length < root.maxColumns; k++) {
      var key = pinIds[k].toLowerCase()
      var match = byId[key]
      if (!match && key.indexOf(".desktop") < 0) match = byId[key + ".desktop"]
      if (match && !seen[match.id]) {
        seen[match.id] = true
        out.push(match)
      }
    }

    // 2. Fallback to common everyday apps if fewer than 5 pinned entries matched
    var preferred = ["google-chrome", "chromium", "t3-code", "org.gnome.nautilus", "ghostty", "alacritty", "figma", "1password", "discord", "obsidian"]
    for (var j = 0; j < preferred.length && out.length < root.maxColumns; j++) {
      for (var m = 0; m < allEntries.length && out.length < root.maxColumns; m++) {
        var cand = allEntries[m]
        var cid = String(cand.id || "").toLowerCase()
        var cname = String((root.appLibrary ? root.appLibrary.entryName(cand) : cand.name) || "").toLowerCase()
        if (!seen[cand.id] && (cid.indexOf(preferred[j]) >= 0 || cname.indexOf(preferred[j]) >= 0)) {
          seen[cand.id] = true
          out.push(cand)
          break
        }
      }
    }

    for (var f = 0; f < allEntries.length && out.length < root.maxColumns; f++) {
      if (!seen[allEntries[f].id]) {
        seen[allEntries[f].id] = true
        out.push(allEntries[f])
      }
    }
    return out
  }

  function entryAt(navIndex) {
    if (navIndex < 0 || navIndex >= root.totalNavItems) return null
    if (root.showSuggestions) {
      if (navIndex < root.suggestionOffset) return root.suggestedApps[navIndex]
      return root.apps[navIndex - root.suggestionOffset]
    }
    return root.apps[navIndex]
  }

  function open() {
    root.selectedIndex = 0
    root.keyboardNavActive = false
    root.activeCategory = ""
    root.viewMenuOpen = false
    if (root.appLibrary) {
      root.appLibrary.refreshIcons()
      root.appLibrary.refreshVersions()
    }
    root.filterText = ""
    if (searchInput.text !== "") searchInput.text = ""
    root.rebuild()
    root.opened = true
    Qt.callLater(function() {
      searchInput.forceActiveFocus()
      searchInput.cursorPosition = searchInput.text.length
    })
  }

  function close() {
    if (root.dragging && root.dock) root.dock.endExternalDrag()
    root.opened = false
    root.uninstallEntry = null
    root.dragging = false
    root.dragEntry = null
    root.menuEntry = null
    root.viewMenuOpen = false
  }

  function dragTo(entry, point) {
    if (!root.dragging) {
      root.menuEntry = null
      root.viewMenuOpen = false
      root.dragEntry = entry
      root.dragging = true
    }
    root.dragPoint = point
    if (root.dock) root.dock.moveExternalDrag(panel.screen, point.x, point.y)
  }

  function dropDrag() {
    var entry = root.dragEntry
    if (entry && root.dock) root.dock.dropExternalDrag(panel.screen, root.dragPoint.x, root.dragPoint.y, String(entry.id || ""))
    root.close()
  }

  function requestUninstall(entry) {
    if (!entry) return
    root.menuEntry = null
    root.viewMenuOpen = false
    uninstallConfirm.selectedIndex = 1
    root.uninstallEntry = entry
  }

  function cancelUninstall() {
    root.uninstallEntry = null
    Qt.callLater(function() { searchInput.forceActiveFocus() })
  }

  function confirmUninstall() {
    var entry = root.uninstallEntry
    root.uninstallEntry = null
    Qt.callLater(function() { searchInput.forceActiveFocus() })
    if (entry && root.appLibrary) root.appLibrary.remove(entry.id, root.appLibrary.entryName(entry))
  }

  function openMenu(entry, point) {
    root.viewMenuOpen = false
    root.menuEntry = entry
    root.menuPoint = point
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function rebuild() {
    root.appsStale = false
    var rows = root.appLibrary ? root.appLibrary.sortedEntries(root.filterText) : []
    var entries = rows.map(function(row) { return row.entry })
    if (root.filterText.trim() === "") {
      root.suggestedApps = root.buildSuggestions(entries)
    }
    if (root.activeCategory !== "" && root.filterText.trim() === "") {
      entries = entries.filter(function(e) { return root.classifyEntry(e) === root.activeCategory })
    }
    root.apps = entries
    root.selectedIndex = root.totalNavItems > 0 ? Math.max(0, Math.min(root.selectedIndex, root.totalNavItems - 1)) : 0
    if (grid) grid.positionViewAtBeginning()
    if (list) list.positionViewAtBeginning()
  }

  function refresh() {
    var pos = root.listView ? list.contentY : grid.contentY
    root.rebuild()
    if (root.listView) {
      list.forceLayout()
      list.contentY = Math.max(0, Math.min(pos, Math.max(0, list.contentHeight - list.height)))
    } else {
      grid.forceLayout()
      grid.contentY = Math.max(0, Math.min(pos, Math.max(0, grid.contentHeight - grid.height)))
    }
  }

  function setFilter(text) {
    if (root.filterText === text) return
    root.filterText = text
    if (searchInput.text !== text) searchInput.text = text
    root.selectedIndex = 0
    root.keyboardNavActive = text.trim().length > 0
    root.rebuild()
  }

  function toggleCategory(catId) {
    root.activeCategory = (root.activeCategory === catId) ? "" : catId
    root.selectedIndex = 0
    root.keyboardNavActive = false
    root.rebuild()
    searchInput.forceActiveFocus()
  }

  function select(delta) {
    if (root.totalNavItems === 0) return
    root.keyboardNavActive = true
    root.selectedIndex = Math.max(0, Math.min(root.totalNavItems - 1, root.selectedIndex + delta))
    var mainIdx = root.selectedIndex - root.suggestionOffset
    if (mainIdx < 0) {
      if (root.listView) list.positionViewAtBeginning()
      else grid.positionViewAtBeginning()
    } else {
      if (root.listView) list.positionViewAtIndex(mainIdx, ListView.Contain)
      else grid.positionViewAtIndex(mainIdx, GridView.Contain)
    }
  }

  function launch(navIndex) {
    var entry = root.entryAt(navIndex)
    if (!entry || !root.appLibrary) return
    root.close()
    if (root.dock) root.dock.launchEntry(entry)
    else root.appLibrary.launch(entry.id, root.appLibrary.entryName(entry))
  }

  FontMetrics {
    id: labelMetrics
    font.family: root.uiFont
    font.pixelSize: Style.space(12)
  }

  property bool appsStale: false

  Connections {
    target: root.appLibrary
    function onAppsChanged() {
      if (root.opened) root.refresh()
      else root.appsStale = true
    }
    function onRemovalNeedsTerminal() {
      if (root.opened) root.close()
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omarchy-dock-apps"

    // Transparent dismiss layer: desktop stays 100% sharp, unblurred, and undimmed
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: {
        if (root.menuEntry) root.menuEntry = null
        else if (root.viewMenuOpen) root.viewMenuOpen = false
        else root.close()
      }
    }

    Item {
      id: cardStage
      width: root.cardWidth
      height: root.cardHeight
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.max(Style.space(42), Math.round((parent.height - height) * 0.44))

      property real shownProgress: (root.opened && !root.dragging) ? 1 : 0
      Behavior on shownProgress {
        id: cardAnim
        NumberAnimation {
          duration: Style.duration(cardAnim.targetValue > 0 ? 170 : 110)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      opacity: shownProgress
      scale: 0.96 + 0.04 * shownProgress

      // Soft ambient elevation shadow (combined alpha ~0.22 stays strictly below Hyprland ignore_alpha=0.32
      // so Hyprland blurs ONLY the Liquid Glass card and never bleeds blur onto the shadow)
      Rectangle {
        x: -14; y: -4
        width: parent.width + 28; height: parent.height + 32
        radius: Style.space(38)
        color: Qt.rgba(0, 0, 0, root.isDark ? 0.06 : 0.04)
      }
      Rectangle {
        x: -7; y: -1
        width: parent.width + 14; height: parent.height + 16
        radius: Style.space(32)
        color: Qt.rgba(0, 0, 0, root.isDark ? 0.08 : 0.06)
      }
      Rectangle {
        x: -2; y: 1
        width: parent.width + 4; height: parent.height + 6
        radius: Style.space(28)
        color: Qt.rgba(0, 0, 0, root.isDark ? 0.10 : 0.08)
      }

      // macOS 26 Tahoe Liquid Glass Floating Card
      Rectangle {
        id: card
        anchors.fill: parent
        radius: Style.space(26)
        color: root.glassCardFill
        border.width: 1
        border.color: root.glassOuterRim

        // Liquid Glass Fresnel specular highlight gradient (top & bottom refraction sheen)
        Rectangle {
          anchors.fill: parent
          anchors.margins: 1
          radius: Math.max(4, parent.radius - 1)
          gradient: Gradient {
            GradientStop { position: 0.0; color: root.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.56) }
            GradientStop { position: 0.12; color: root.isDark ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(1, 1, 1, 0.16) }
            GradientStop { position: 0.88; color: Qt.rgba(1, 1, 1, 0.01) }
            GradientStop { position: 1.0; color: root.isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.28) }
          }
        }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: {
            root.menuEntry = null
            root.viewMenuOpen = false
            searchInput.forceActiveFocus()
          }
        }

        ConfirmDialog {
          id: uninstallConfirm

          anchors.fill: parent
          opened: !!root.uninstallEntry
          z: 20
          message: Commons.I18n.t("common.uninstallConfirm").arg(root.uninstallEntry && root.appLibrary ? root.appLibrary.entryName(root.uninstallEntry) : "")
          confirmText: Commons.I18n.t("common.uninstall")
          background: root.glassPopoverFill
          foreground: root.primaryText
          scrim: Qt.rgba(0, 0, 0, 0.42)
          selectedBackground: root.appleBlue
          selectedText: "#FFFFFF"
          fontFamily: root.uiFont
          cornerRadius: Style.space(18)
          onCanceled: root.cancelUninstall()
          onConfirmed: root.confirmUninstall()
        }

        ColumnLayout {
          anchors.fill: parent
          spacing: 0

          // ── 1. Exact macOS 26 Tahoe Borderless Top Header Bar ────────────
          // App Store "A" glyph | open "Applications" TextInput | clear "x" | circular "•••" View menu
          Item {
            Layout.fillWidth: true
            Layout.preferredHeight: root.headerBarHeight

            // App Store "A" glyph (Apple SF style)
            Image {
              id: appStoreGlyph
              anchors.left: parent.left
              anchors.leftMargin: root.sideInset
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(22)
              height: Style.space(22)
              sourceSize: Qt.size(64, 64)
              source: root.sfDir + "appstore-a" + root.sfSuffix + ".svg"
              fillMode: Image.PreserveAspectFit
              opacity: 0.80
              smooth: true
              mipmap: true
            }

            // Open borderless Applications search TextInput
            TextInput {
              id: searchInput
              anchors.left: appStoreGlyph.right
              anchors.leftMargin: Style.space(11)
              anchors.right: clearBtn.visible ? clearBtn.left : moreBtn.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              height: parent.height
              verticalAlignment: TextInput.AlignVCenter
              color: root.primaryText
              selectionColor: Qt.rgba(0.04, 0.52, 1.0, 0.35)
              selectedTextColor: root.primaryText
              font.family: root.uiFont
              font.pixelSize: Style.space(20)
              font.weight: Font.Normal
              clip: true
              selectByMouse: true
              cursorVisible: activeFocus
              cursorDelegate: Rectangle {
                width: 2
                height: Style.space(24)
                radius: 1
                color: root.isDark ? Qt.rgba(1, 1, 1, 0.88) : Qt.rgba(0, 0, 0, 0.78)
                visible: searchInput.activeFocus && searchInput.cursorVisible
                SequentialAnimation on opacity {
                  loops: Animation.Infinite
                  running: searchInput.activeFocus
                  NumberAnimation { from: 1.0; to: 1.0; duration: 520 }
                  NumberAnimation { from: 0.0; to: 0.0; duration: 520 }
                }
              }

              onTextChanged: root.setFilter(text)

              Keys.onPressed: function(event) {
                if (root.uninstallEntry) {
                  if (uninstallConfirm.handleKey(event)) event.accepted = true
                  return
                }
                var rkey = Util.readingKey(event)
                var noSel = (searchInput.selectedText === "")
                var atEnd = (searchInput.cursorPosition === searchInput.text.length)

                if (event.key === Qt.Key_Escape) {
                  if (root.menuEntry) root.menuEntry = null
                  else if (root.viewMenuOpen) root.viewMenuOpen = false
                  else if (searchInput.text.length > 0) searchInput.text = ""
                  else if (root.activeCategory !== "") root.toggleCategory(root.activeCategory)
                  else root.close()
                  event.accepted = true
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  root.launch(root.selectedIndex)
                  event.accepted = true
                } else if (event.key === Qt.Key_Down) {
                  root.select(root.listView ? 1 : root.columns)
                  event.accepted = true
                } else if (event.key === Qt.Key_Up) {
                  root.select(root.listView ? -1 : -root.columns)
                  event.accepted = true
                } else if (event.key === Qt.Key_Tab) {
                  root.select(1)
                  event.accepted = true
                } else if (event.key === Qt.Key_Backtab) {
                  root.select(-1)
                  event.accepted = true
                } else if (rkey === Qt.Key_Right && noSel && atEnd) {
                  // Works both when search is empty and while filtering (e.g. "chro" -> Chromium -> Google Chrome)
                  root.select(1)
                  event.accepted = true
                } else if (rkey === Qt.Key_Left && noSel && (searchInput.text.length === 0 || (atEnd && root.selectedIndex > 0))) {
                  root.select(-1)
                  event.accepted = true
                } else if (event.key === Qt.Key_1 && (event.modifiers & Qt.ControlModifier)) {
                  root.listView = false
                  root.viewMenuOpen = false
                  event.accepted = true
                } else if (event.key === Qt.Key_2 && (event.modifiers & Qt.ControlModifier)) {
                  root.listView = true
                  root.viewMenuOpen = false
                  event.accepted = true
                } else if (event.key === Qt.Key_Delete && searchInput.text.length === 0) {
                  root.requestUninstall(root.entryAt(root.selectedIndex))
                  event.accepted = true
                }
              }

              Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: searchInput.text.length === 0
                textFormat: Text.PlainText
                text: "Applications"
                color: root.primaryText
                opacity: 0.48
                font.family: root.uiFont
                font.pixelSize: Style.space(20)
                elide: Text.ElideRight
                renderType: Text.NativeRendering
              }
            }

            // Clear button (only shown when text is typed)
            Item {
              id: clearBtn
              visible: searchInput.text.length > 0
              anchors.right: moreBtn.left
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(22)
              height: Style.space(22)

              Image {
                anchors.centerIn: parent
                width: Style.space(16)
                height: Style.space(16)
                sourceSize: Qt.size(48, 48)
                source: root.sfDir + "xmark-circle-fill.svg"
                fillMode: Image.PreserveAspectFit
                opacity: clearMa.containsMouse ? 0.85 : 0.45
                smooth: true
                mipmap: true
              }

              MouseArea {
                id: clearMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  searchInput.text = ""
                  searchInput.forceActiveFocus()
                }
              }
            }

            // Circular "•••" View Options Menu Button (exact macOS 26 Tahoe top-right button)
            Rectangle {
              id: moreBtn
              anchors.right: parent.right
              anchors.rightMargin: root.sideInset - Style.space(2)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(28)
              height: Style.space(28)
              radius: width / 2
              color: (root.viewMenuOpen || moreMa.containsMouse) ? root.glassPillHover : "transparent"

              Image {
                anchors.centerIn: parent
                width: Style.space(22)
                height: Style.space(22)
                sourceSize: Qt.size(64, 64)
                source: root.sfDir + "ellipsis-circle" + root.sfSuffix + ".svg"
                fillMode: Image.PreserveAspectFit
                opacity: (root.viewMenuOpen || moreMa.containsMouse) ? 0.96 : 0.72
                smooth: true
                mipmap: true
              }

              MouseArea {
                id: moreMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.menuEntry = null
                  root.viewMenuOpen = !root.viewMenuOpen
                }
              }
            }
          }

          // Subtle header hairline divider (inset matching macOS 26 Tahoe)
          Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: root.sideInset
            Layout.rightMargin: root.sideInset
            Layout.preferredHeight: 1
            color: root.glassInnerHairline
          }

          // ── 2. Flat, Borderless Scrollable Glass Category Pills ──────────
          Item {
            Layout.fillWidth: true
            Layout.preferredHeight: root.categoryRowHeight

            Flickable {
              id: catFlick
              anchors.fill: parent
              anchors.leftMargin: root.sideInset
              anchors.rightMargin: root.sideInset
              contentWidth: catRow.implicitWidth
              contentHeight: height
              clip: true
              flickableDirection: Flickable.HorizontalFlick
              boundsBehavior: Flickable.StopAtBounds

              Row {
                id: catRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(7)

                Repeater {
                  model: root.categoryTabs
                  delegate: Rectangle {
                    id: catPill
                    required property var modelData
                    readonly property bool active: root.activeCategory === modelData.id

                    height: Style.space(26)
                    width: catLbl.implicitWidth + Style.space(22)
                    radius: height / 2
                    color: active ? root.glassPillActive : (catMa.containsMouse ? root.glassPillHover : root.glassPillInactive)
                    border.width: 0

                    Behavior on color { ColorAnimation { duration: 110 } }

                    Text {
                      id: catLbl
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: catPill.modelData.label
                      color: root.primaryText
                      opacity: catPill.active ? 0.98 : (catMa.containsMouse ? 0.92 : 0.78)
                      font.family: root.uiFont
                      font.pixelSize: Style.space(12)
                      font.weight: catPill.active ? Font.DemiBold : Font.Medium
                      renderType: Text.NativeRendering
                    }

                    MouseArea {
                      id: catMa
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.toggleCategory(catPill.modelData.id)
                    }
                  }
                }
              }
            }
          }

          // ── 3. Main Content Area (Grid Mode or List Mode) ────────────────
          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.bottomMargin: Style.space(12)

            // Grid Mode (with macOS 26 Tahoe top 5-app Suggestions header + hairline divider)
            GridView {
              id: grid
              visible: !root.listView
              objectName: "appGrid"

              anchors.top: parent.top
              anchors.bottom: parent.bottom
              anchors.horizontalCenter: parent.horizontalCenter
              width: root.gridWidth
              cellWidth: root.cellWidth
              cellHeight: root.cellHeight
              model: root.apps
              clip: true
              boundsBehavior: Flickable.StopAtBounds

              header: Item {
                width: grid.width
                height: root.showSuggestions ? (root.cellHeight + Style.space(17)) : 0
                visible: root.showSuggestions

                Row {
                  id: suggestGridRow
                  anchors.top: parent.top
                  anchors.left: parent.left
                  spacing: 0

                  Repeater {
                    model: root.showSuggestions ? root.suggestedApps : []
                    delegate: AppGridTile {
                      required property int index
                      required property var modelData
                      tileEntry: modelData
                      navIndex: index
                      width: root.cellWidth
                      height: root.cellHeight
                    }
                  }
                }

                // Exact Tahoe horizontal hairline separating top Suggestions row from A–Z grid
                Rectangle {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: -root.sideInset
                  anchors.rightMargin: -root.sideInset
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: Style.space(8)
                  height: 1
                  color: root.glassInnerHairline
                }
              }

              delegate: AppGridTile {
                required property int index
                required property var modelData
                tileEntry: modelData
                navIndex: root.suggestionOffset + index
                width: grid.cellWidth
                height: grid.cellHeight
              }
            }

            // List Mode (exact macOS 26 Tahoe spacious List View with top Suggestions + hairline)
            ListView {
              id: list
              visible: root.listView
              anchors.fill: parent
              anchors.leftMargin: root.sideInset - Style.space(6)
              anchors.rightMargin: root.sideInset - Style.space(6)
              model: root.apps
              clip: true
              spacing: Style.space(3)
              boundsBehavior: Flickable.StopAtBounds

              header: Item {
                width: list.width
                height: root.showSuggestions ? (root.suggestedApps.length * Style.space(45) + Style.space(14)) : 0
                visible: root.showSuggestions

                Column {
                  id: suggestListCol
                  anchors.top: parent.top
                  anchors.left: parent.left
                  anchors.right: parent.right
                  spacing: Style.space(3)

                  Repeater {
                    model: root.showSuggestions ? root.suggestedApps : []
                    delegate: AppListRow {
                      required property int index
                      required property var modelData
                      rowEntry: modelData
                      navIndex: index
                      width: suggestListCol.width
                    }
                  }
                }

                Rectangle {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.leftMargin: Style.space(6)
                  anchors.rightMargin: Style.space(6)
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: Style.space(7)
                  height: 1
                  color: root.glassInnerHairline
                }
              }

              delegate: AppListRow {
                required property int index
                required property var modelData
                rowEntry: modelData
                navIndex: root.suggestionOffset + index
                width: list.width
              }
            }

            // Subtle macOS Tahoe overlay scrollbar
            Rectangle {
              readonly property var scroller: root.listView ? list : grid
              readonly property bool canScroll: scroller.contentHeight > scroller.height + 2
              readonly property real ratio: canScroll ? Math.max(0.08, scroller.height / scroller.contentHeight) : 1
              readonly property real progress: canScroll ? Math.max(0, Math.min(1, scroller.contentY / (scroller.contentHeight - scroller.height))) : 0

              visible: canScroll
              anchors.right: parent.right
              anchors.rightMargin: Style.space(5)
              y: Math.round(progress * (parent.height - height))
              width: Style.space(4)
              height: Math.round(parent.height * ratio)
              radius: width / 2
              color: root.isDark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0, 0, 0, 0.24)
              opacity: scroller.moving ? 0.90 : 0.32

              Behavior on opacity { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
            }

            Text {
              anchors.centerIn: parent
              visible: root.totalNavItems === 0
              textFormat: Text.PlainText
              text: root.filterText ? Commons.I18n.t("dock.noAppsMatch").arg(root.filterText) : "No apps in this category"
              color: root.primaryText
              opacity: 0.56
              font.family: root.uiFont
              font.pixelSize: Style.space(14.5)
            }
          }
        }

        // ── macOS 26 Tahoe "•••" View Options Popover Menu ──────────────────
        Rectangle {
          id: viewPopover
          visible: root.viewMenuOpen && !root.dragging
          z: 15
          anchors.top: parent.top
          anchors.topMargin: root.headerBarHeight - Style.space(4)
          anchors.right: parent.right
          anchors.rightMargin: root.sideInset - Style.space(4)
          width: Style.space(148)
          height: viewMenuCol.implicitHeight + Style.space(12)
          radius: Style.space(12)
          color: root.glassPopoverFill
          border.width: 1
          border.color: root.glassOuterRim

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
          }

          Column {
            id: viewMenuCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.space(6)
            spacing: Style.space(2)

            ViewMenuItem {
              label: "Grid"
              shortcutText: "⌃1"
              checked: !root.listView
              onTriggered: {
                root.listView = false
                root.viewMenuOpen = false
                searchInput.forceActiveFocus()
              }
            }

            ViewMenuItem {
              label: "List"
              shortcutText: "⌃2"
              checked: root.listView
              onTriggered: {
                root.listView = true
                root.viewMenuOpen = false
                searchInput.forceActiveFocus()
              }
            }
          }
        }
      }
    }

    // Dragged app icon under pointer
    Image {
      visible: root.dragging && !!root.dragEntry
      x: root.dragPoint.x - width / 2
      y: root.dragPoint.y - height / 2
      width: root.iconSize
      height: root.iconSize
      sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
      source: root.dragEntry && root.appLibrary ? root.appLibrary.iconSource(root.dragEntry.icon) : ""
      fillMode: Image.PreserveAspectFit
      smooth: true
      mipmap: true
    }

    // macOS Liquid Glass Right-Click Context Menu
    Rectangle {
      id: menu
      objectName: "appGridMenu"

      readonly property var entry: root.menuEntry
      readonly property bool pinned: !!entry && !!root.dock && root.dock.isPinned(String(entry.id || ""))

      visible: !!entry && !root.dragging
      width: Math.max(Style.space(170), menuColumn.implicitWidth) + Style.space(12)
      height: menuColumn.implicitHeight + Style.space(12)
      x: LayoutMirroring.enabled
        ? Math.max(Style.gapsOut, root.menuPoint.x - width)
        : Math.min(root.menuPoint.x, panel.width - width - Style.gapsOut)
      y: Math.min(root.menuPoint.y, panel.height - height - Style.gapsOut)
      radius: Style.space(12)
      color: root.glassPopoverFill
      border.width: 1
      border.color: root.glassOuterRim

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
      }

      Column {
        id: menuColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(6)
        spacing: Style.space(1)

        MenuRow {
          text: Commons.I18n.t("dock.open")
          onTriggered: {
            var entry = menu.entry
            root.close()
            if (entry && root.dock) root.dock.launchEntry(entry)
            else if (entry && root.appLibrary) root.appLibrary.launch(entry.id, root.appLibrary.entryName(entry))
          }
        }

        MenuRow {
          visible: !!root.dock
          text: menu.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
          onTriggered: {
            if (root.dock && menu.entry) root.dock.setPinned(String(menu.entry.id || ""), !menu.pinned)
            root.menuEntry = null
          }
        }

        MenuRow {
          text: Commons.I18n.t("dock.uninstall")
          onTriggered: root.requestUninstall(menu.entry)
        }
      }
    }
  }

  // Reusable macOS 26 Tahoe Grid App Tile
  component AppGridTile: Item {
    id: tile

    property var tileEntry: null
    property int navIndex: 0
    readonly property bool isFocused: root.keyboardNavActive && navIndex === root.selectedIndex
    readonly property bool showHighlight: isFocused || tileMouse.containsMouse

    Rectangle {
      anchors.fill: parent
      anchors.margins: Style.space(3)
      radius: Style.space(15)
      color: tile.isFocused ? root.glassTileSelected : (tileMouse.containsMouse ? root.glassTileHover : "transparent")
      border.width: tile.isFocused ? 1 : 0
      border.color: root.glassTileBorder
    }

    Column {
      anchors.centerIn: parent
      width: parent.width - root.cellPadding * 2
      spacing: Style.space(6)

      Image {
        id: tileIcon
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.iconSize
        height: root.iconSize
        sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
        source: tile.tileEntry && root.appLibrary ? root.appLibrary.iconSource(tile.tileEntry.icon) : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        scale: tileMouse.pressed ? 0.93 : (tileMouse.containsMouse ? 1.04 : 1.0)
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
      }

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: tile.tileEntry && root.appLibrary ? root.appLibrary.entryName(tile.tileEntry) : ""
        color: root.primaryText
        opacity: tile.showHighlight ? 1.0 : 0.90
        font.family: root.uiFont
        font.pixelSize: Style.space(12)
        font.weight: tile.isFocused ? Font.Medium : Font.Normal
        maximumLineCount: 1
        elide: Text.ElideRight
        renderType: Text.NativeRendering
      }
    }

    MouseArea {
      id: tileMouse

      property bool moved: false
      property real pressX: 0
      property real pressY: 0

      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton

      onEntered: {
        if (!root.menuEntry && !root.viewMenuOpen) root.selectedIndex = tile.navIndex
      }

      onPressed: function(event) {
        if (event.button === Qt.RightButton) {
          root.selectedIndex = tile.navIndex
          root.openMenu(tile.tileEntry, tileMouse.mapToItem(panel.contentItem, event.x, event.y))
          return
        }
        moved = false
        pressX = event.x
        pressY = event.y
      }

      onPositionChanged: function(event) {
        if (!(event.buttons & Qt.LeftButton)) return
        if (!moved) {
          var dx = event.x - pressX
          var dy = event.y - pressY
          if (dx * dx + dy * dy < Style.space(10) * Style.space(10)) return
          moved = true
        }
        if (root.dock && tile.tileEntry) root.dragTo(tile.tileEntry, tileMouse.mapToItem(panel.contentItem, event.x, event.y))
      }

      onReleased: function(event) {
        if (event.button !== Qt.LeftButton) return
        if (root.dragging) {
          root.dropDrag()
          return
        }
        if (moved) return
        if (root.menuEntry) { root.menuEntry = null; return }
        if (root.viewMenuOpen) { root.viewMenuOpen = false; return }
        root.launch(tile.navIndex)
      }

      onCanceled: {
        if (root.dragging) root.dropDrag()
      }
    }
  }

  // Reusable macOS 26 Tahoe List Row (spacious ~42px row, crisp 28px icon)
  component AppListRow: Rectangle {
    id: listRow

    property var rowEntry: null
    property int navIndex: 0
    readonly property bool isFocused: root.keyboardNavActive && navIndex === root.selectedIndex

    height: Style.space(42)
    radius: Style.space(10)
    color: isFocused ? root.glassTileSelected : (listRowMa.containsMouse ? root.glassTileHover : "transparent")
    border.width: isFocused ? 1 : 0
    border.color: root.glassTileBorder

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(12)
      spacing: Style.space(12)

      Image {
        Layout.preferredWidth: Style.space(28)
        Layout.preferredHeight: Style.space(28)
        Layout.maximumWidth: Style.space(28)
        Layout.maximumHeight: Style.space(28)
        Layout.alignment: Qt.AlignVCenter
        sourceSize: Qt.size(56, 56)
        source: listRow.rowEntry && root.appLibrary ? root.appLibrary.iconSource(listRow.rowEntry.icon) : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
      }

      Text {
        textFormat: Text.PlainText
        text: listRow.rowEntry && root.appLibrary ? root.appLibrary.entryName(listRow.rowEntry) : ""
        color: root.primaryText
        font.family: root.uiFont
        font.pixelSize: Style.space(13.5)
        font.weight: listRow.isFocused ? Font.DemiBold : Font.Medium
        elide: Text.ElideRight
        Layout.fillWidth: true
        renderType: Text.NativeRendering
      }

      Text {
        textFormat: Text.PlainText
        text: listRow.rowEntry && root.appLibrary ? root.appLibrary.version(listRow.rowEntry) : ""
        color: root.primaryText
        opacity: 0.44
        font.family: root.uiFont
        font.pixelSize: Style.space(11.5)
        renderType: Text.NativeRendering
      }
    }

    MouseArea {
      id: listRowMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onEntered: if (!root.menuEntry && !root.viewMenuOpen) root.selectedIndex = listRow.navIndex
      onClicked: function(event) {
        root.selectedIndex = listRow.navIndex
        if (event.button === Qt.RightButton) {
          root.openMenu(listRow.rowEntry, listRow.mapToItem(panel.contentItem, event.x, event.y))
          return
        }
        if (root.menuEntry) { root.menuEntry = null; return }
        if (root.viewMenuOpen) { root.viewMenuOpen = false; return }
        root.launch(listRow.navIndex)
      }
    }
  }

  // Tahoe "•••" Popover Menu Row
  component ViewMenuItem: Rectangle {
    id: vRow

    property string label: ""
    property string shortcutText: ""
    property bool checked: false
    signal triggered()

    width: parent ? parent.width : 0
    height: Style.space(28)
    radius: Style.space(7)
    color: vRowMa.containsMouse ? root.appleBlue : "transparent"

    Image {
      visible: vRow.checked
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(12)
      height: Style.space(12)
      sourceSize: Qt.size(32, 32)
      source: root.sfDir + "checkmark.svg"
      fillMode: Image.PreserveAspectFit
      opacity: vRowMa.containsMouse ? 1.0 : 0.88
      smooth: true
    }

    Text {
      anchors.left: parent.left
      anchors.leftMargin: Style.space(26)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: vRow.label
      color: vRowMa.containsMouse ? "#FFFFFF" : root.primaryText
      font.family: root.uiFont
      font.pixelSize: Style.space(12.5)
      font.weight: Font.Medium
    }

    Text {
      anchors.right: parent.right
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: vRow.shortcutText
      color: vRowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.85) : root.primaryText
      opacity: vRowMa.containsMouse ? 1.0 : 0.45
      font.family: root.uiFont
      font.pixelSize: Style.space(11)
    }

    MouseArea {
      id: vRowMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: vRow.triggered()
    }
  }

  component MenuRow: Rectangle {
    id: row

    property string text: ""
    signal triggered()

    width: parent ? parent.width : 0
    height: visible ? Style.space(27) : 0
    radius: Style.space(6)
    color: rowMouse.containsMouse ? root.appleBlue : "transparent"

    Text {
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.space(10)
      textFormat: Text.PlainText
      text: row.text
      color: rowMouse.containsMouse ? "#FFFFFF" : root.primaryText
      font.family: root.uiFont
      font.pixelSize: Style.space(12.5)
    }

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: row.triggered()
    }
  }
}
