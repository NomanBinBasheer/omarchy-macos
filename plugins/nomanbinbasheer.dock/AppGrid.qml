import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// macOS 26 Tahoe / 27 Spotlight Applications Launcher.
// Real TextInput search with blinking Apple Blue cursor, category pills,
// Grid/List toggle, full-color MacTahoe icons, and drag-to-Dock pinning.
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
  property string filterText: ""
  property string activeCategory: "all"
  property bool listView: false
  property int selectedIndex: 0
  property var apps: []

  readonly property string uiFont: "Adwaita Sans"
  readonly property color themeBg: Commons.Color.menu.background
  readonly property color themeFg: Commons.Color.menu.text
  readonly property bool isDark: (themeBg.r * 0.299 + themeBg.g * 0.587 + themeBg.b * 0.114) < 0.5
  readonly property color glassCardFill: isDark
    ? Qt.rgba(themeBg.r, themeBg.g, themeBg.b, 0.74)
    : Qt.rgba(0.96, 0.97, 0.99, 0.82)
  readonly property color glassOuterBorder: isDark
    ? Qt.rgba(0, 0, 0, 0.42)
    : Qt.rgba(0, 0, 0, 0.12)
  readonly property color glassInnerRim: isDark
    ? Qt.rgba(1, 1, 1, 0.22)
    : Qt.rgba(1, 1, 1, 0.78)
  readonly property color glassSearchFill: isDark
    ? Qt.rgba(1, 1, 1, 0.10)
    : Qt.rgba(0, 0, 0, 0.055)
  readonly property color glassPillInactive: isDark
    ? Qt.rgba(1, 1, 1, 0.055)
    : Qt.rgba(0, 0, 0, 0.04)
  readonly property color glassPillHover: isDark
    ? Qt.rgba(1, 1, 1, 0.11)
    : Qt.rgba(0, 0, 0, 0.075)
  readonly property color glassPillActive: isDark
    ? Qt.rgba(1, 1, 1, 0.22)
    : Qt.rgba(0, 0, 0, 0.12)
  readonly property color glassTileSelected: isDark
    ? Qt.rgba(1, 1, 1, 0.11)
    : Qt.rgba(0, 0, 0, 0.065)
  readonly property color glassTileBorder: isDark
    ? Qt.rgba(1, 1, 1, 0.18)
    : Qt.rgba(0, 0, 0, 0.10)
  readonly property color glassMenuFill: isDark
    ? Qt.rgba(themeBg.r, themeBg.g, themeBg.b, 0.92)
    : Qt.rgba(0.97, 0.98, 1.0, 0.95)
  readonly property color appleBlue: "#0A84FF"

  readonly property var categoryTabs: [
    { id: "all", label: "All" },
    { id: "productivity", label: "Productivity" },
    { id: "development", label: "Development" },
    { id: "internet", label: "Internet" },
    { id: "creative", label: "Creative" },
    { id: "social", label: "Social" },
    { id: "utilities", label: "Utilities" }
  ]

  readonly property int iconSize: Math.round(64 * Style.fontScale)
  readonly property int labelHeight: Math.ceil(labelMetrics.height) * 2
  readonly property int cellGutter: Style.space(6)
  readonly property int cellPadding: Style.space(12)
  readonly property int cellWidth: Math.round(iconSize * 2.08)
  readonly property int cellHeight: cellPadding * 2 + iconSize + Style.space(8) + labelHeight
  readonly property int maxColumns: 7
  readonly property int visibleRows: 4
  readonly property int contentMargin: Style.space(24)
  readonly property int inset: contentMargin + 2
  readonly property int searchHeight: Style.space(42)
  readonly property int categoryBarHeight: Style.space(30)
  readonly property int headerBlockHeight: searchHeight + Style.space(14) + categoryBarHeight + Style.space(10)
  readonly property int screenMargin: Style.space(42)

  readonly property int cardWidth: Math.min(panel.width - screenMargin * 2, maxColumns * cellWidth + inset * 2)
  readonly property int columns: Math.max(1, Math.floor((cardWidth - inset * 2) / cellWidth))
  readonly property int gridWidth: columns * cellWidth
  readonly property int cardHeight: Math.min(panel.height - screenMargin * 2, inset * 2 + headerBlockHeight + visibleRows * cellHeight)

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

  function open() {
    root.selectedIndex = 0
    root.activeCategory = "all"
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
  }

  function dragTo(entry, point) {
    if (!root.dragging) {
      root.menuEntry = null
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
    if (root.activeCategory !== "all" && root.filterText.trim() === "") {
      entries = entries.filter(function(e) { return root.classifyEntry(e) === root.activeCategory })
    }
    root.apps = entries
    root.selectedIndex = entries.length > 0 ? Math.max(0, Math.min(root.selectedIndex, entries.length - 1)) : 0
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
    root.rebuild()
  }

  function setCategory(catId) {
    root.activeCategory = catId
    root.selectedIndex = 0
    root.rebuild()
    searchInput.forceActiveFocus()
  }

  function select(delta) {
    if (root.apps.length === 0) return
    root.selectedIndex = Math.max(0, Math.min(root.apps.length - 1, root.selectedIndex + delta))
    if (root.listView) list.positionViewAtIndex(root.selectedIndex, ListView.Contain)
    else grid.positionViewAtIndex(root.selectedIndex, GridView.Contain)
  }

  function launch(index) {
    var entry = root.apps[index]
    if (!entry || !root.appLibrary) return
    root.close()
    if (root.dock) root.dock.launchEntry(entry)
    else root.appLibrary.launch(entry.id, root.appLibrary.entryName(entry))
  }

  FontMetrics {
    id: labelMetrics
    font.family: root.uiFont
    font.pixelSize: Style.space(12.5)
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

    // Soft translucent scrim behind floating Liquid Glass launcher
    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, root.isDark ? 0.34 : 0.22)
      opacity: root.dragging ? 0 : 1

      Behavior on opacity {
        id: scrimFade
        NumberAnimation { duration: Style.duration(scrimFade.targetValue > 0 ? 170 : 110); easing.type: Easing.OutCubic }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: {
        if (root.menuEntry) root.menuEntry = null
        else root.close()
      }
    }

    // macOS 26 Tahoe / 27 Liquid Glass Floating Applications Window
    Rectangle {
      id: card
      width: root.cardWidth
      height: root.cardHeight
      anchors.centerIn: parent
      radius: Style.space(28)
      color: root.glassCardFill
      border.width: 1
      border.color: root.glassOuterBorder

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
      scale: 0.95 + 0.05 * shownProgress

      // Inner Liquid Glass specular sheen & crisp 1px rim
      Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(4, parent.radius - 1)
        border.width: 1
        border.color: root.glassInnerRim
        gradient: Gradient {
          GradientStop { position: 0.0; color: root.isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.45) }
          GradientStop { position: 0.22; color: Qt.rgba(1, 1, 1, 0.025) }
          GradientStop { position: 1.0; color: root.isDark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(1, 1, 1, 0.14) }
        }
      }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: {
          root.menuEntry = null
          searchInput.forceActiveFocus()
        }
      }

      ConfirmDialog {
        id: uninstallConfirm

        anchors.fill: parent
        opened: !!root.uninstallEntry
        z: 10
        message: Commons.I18n.t("common.uninstallConfirm").arg(root.uninstallEntry && root.appLibrary ? root.appLibrary.entryName(root.uninstallEntry) : "")
        confirmText: Commons.I18n.t("common.uninstall")
        background: root.glassMenuFill
        foreground: root.themeFg
        scrim: Qt.rgba(0, 0, 0, 0.44)
        selectedBackground: root.appleBlue
        selectedText: "#FFFFFF"
        fontFamily: root.uiFont
        cornerRadius: Style.space(18)
        onCanceled: root.cancelUninstall()
        onConfirmed: root.confirmUninstall()
      }

      Column {
        width: root.gridWidth
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: root.contentMargin
        anchors.bottomMargin: root.contentMargin
        spacing: Style.space(10)

        // Top Bar: Centered macOS Spotlight Search Pill + Grid/List Segmented Switch
        Item {
          width: parent.width
          height: root.searchHeight

          // Real interactive Spotlight Search Pill with blinking cursor & I-beam pointer
          Rectangle {
            id: searchPill
            anchors.centerIn: parent
            width: Math.min(parent.width - Style.space(140), Style.space(450))
            height: root.searchHeight
            radius: height / 2
            color: root.glassSearchFill
            border.width: searchInput.activeFocus ? 1.5 : 1
            border.color: searchInput.activeFocus
              ? Qt.rgba(root.appleBlue.r, root.appleBlue.g, root.appleBlue.b, 0.78)
              : root.glassTileBorder

            Behavior on border.color { ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

            // Whole pill shows I-beam cursor and focuses the real TextInput on click
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.IBeamCursor
              onPressed: function(mouse) {
                searchInput.forceActiveFocus()
                mouse.accepted = false
              }
            }

            // Crisp vector magnifying glass icon
            Item {
              id: searchIcon
              anchors.left: parent.left
              anchors.leftMargin: Style.space(16)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(15)
              height: Style.space(15)
              opacity: (searchInput.activeFocus || root.filterText.length > 0) ? 0.90 : 0.55

              Rectangle {
                x: Style.space(1)
                y: Style.space(1)
                width: Style.space(10)
                height: Style.space(10)
                radius: width / 2
                color: "transparent"
                border.width: Math.max(1.5, Style.spaceReal(1.6))
                border.color: root.themeFg
                antialiasing: true
              }

              Rectangle {
                x: Style.space(10)
                y: Style.space(8.8)
                width: Math.max(1.5, Style.spaceReal(1.7))
                height: Style.space(5.2)
                radius: width / 2
                color: root.themeFg
                rotation: -45
                antialiasing: true
              }
            }

            // Real native TextInput with Apple Blue blinking caret & full selection/copy/paste!
            TextInput {
              id: searchInput
              anchors.left: searchIcon.right
              anchors.leftMargin: Style.space(10)
              anchors.right: clearBtn.visible ? clearBtn.left : parent.right
              anchors.rightMargin: Style.space(14)
              anchors.verticalCenter: parent.verticalCenter
              color: root.themeFg
              selectionColor: Qt.rgba(root.appleBlue.r, root.appleBlue.g, root.appleBlue.b, 0.38)
              selectedTextColor: "#FFFFFF"
              font.family: root.uiFont
              font.pixelSize: Style.space(15)
              font.weight: Font.Normal
              selectByMouse: true
              clip: true
              focus: true
              activeFocusOnTab: true
              cursorVisible: activeFocus

              cursorDelegate: Rectangle {
                id: macCursor
                width: 2
                radius: 1
                color: root.appleBlue
                visible: searchInput.activeFocus
                opacity: 1

                SequentialAnimation on opacity {
                  running: searchInput.activeFocus && root.opened
                  loops: Animation.Infinite
                  NumberAnimation { to: 1; duration: 480 }
                  NumberAnimation { to: 0; duration: 120 }
                  NumberAnimation { to: 0; duration: 360 }
                  NumberAnimation { to: 1; duration: 120 }
                }
              }

              onTextChanged: root.setFilter(text)

              Keys.onPressed: function(event) {
                if (root.uninstallEntry) {
                  if (uninstallConfirm.handleKey(event)) event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Escape) {
                  if (root.menuEntry) root.menuEntry = null
                  else if (searchInput.text.length > 0) searchInput.text = ""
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
                } else if (searchInput.text.length === 0 && Util.readingKey(event) === Qt.Key_Left) {
                  root.select(-1)
                  event.accepted = true
                } else if (searchInput.text.length === 0 && Util.readingKey(event) === Qt.Key_Right) {
                  root.select(1)
                  event.accepted = true
                } else if (event.key === Qt.Key_Delete && searchInput.text.length === 0) {
                  root.requestUninstall(root.apps[root.selectedIndex])
                  event.accepted = true
                }
              }

              // Placeholder text (sits behind cursor cleanly)
              Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: searchInput.text.length === 0
                textFormat: Text.PlainText
                text: "Search Applications"
                color: root.themeFg
                opacity: 0.44
                font.family: root.uiFont
                font.pixelSize: Style.space(15)
                elide: Text.ElideRight
                renderType: Text.NativeRendering
              }
            }

            // Clear filter pill button
            Rectangle {
              id: clearBtn
              visible: searchInput.text.length > 0
              anchors.right: parent.right
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(20)
              height: Style.space(20)
              radius: width / 2
              color: clearMa.containsMouse
                ? (root.isDark ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(0, 0, 0, 0.16))
                : (root.isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.09))

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "×"
                color: root.themeFg
                font.family: root.uiFont
                font.pixelSize: Style.space(13)
                font.weight: Font.Bold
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
          }

          // Top-Right macOS Tahoe Grid / List View Segmented Pill
          Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: root.cellGutter
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(64)
            height: Style.space(30)
            radius: height / 2
            color: root.glassPillInactive
            border.width: 1
            border.color: root.glassTileBorder

            Row {
              anchors.fill: parent
              anchors.margins: 2

              Rectangle {
                width: (parent.width) / 2
                height: parent.height
                radius: height / 2
                color: !root.listView ? root.glassPillActive : (gridBtnMa.containsMouse ? root.glassPillHover : "transparent")
                Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                // Crisp SF-style 2x2 grid glyph
                Grid {
                  anchors.centerIn: parent
                  columns: 2
                  spacing: Style.space(2)
                  opacity: !root.listView ? 1.0 : 0.52

                  Repeater {
                    model: 4
                    Rectangle {
                      width: Style.space(4.5)
                      height: Style.space(4.5)
                      radius: Style.space(1.2)
                      color: root.themeFg
                    }
                  }
                }

                MouseArea {
                  id: gridBtnMa
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: { root.listView = false; searchInput.forceActiveFocus() }
                }
              }

              Rectangle {
                width: (parent.width) / 2
                height: parent.height
                radius: height / 2
                color: root.listView ? root.glassPillActive : (listBtnMa.containsMouse ? root.glassPillHover : "transparent")
                Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                // Crisp SF-style 3-row list glyph
                Column {
                  anchors.centerIn: parent
                  spacing: Style.space(2.2)
                  opacity: root.listView ? 1.0 : 0.52

                  Repeater {
                    model: 3
                    Rectangle {
                      width: Style.space(11)
                      height: Math.max(1.5, Style.spaceReal(1.6))
                      radius: height / 2
                      color: root.themeFg
                    }
                  }
                }

                MouseArea {
                  id: listBtnMa
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: { root.listView = true; searchInput.forceActiveFocus() }
                }
              }
            }
          }
        }

        // macOS 26 Tahoe Horizontal Category Filter Pills Row
        Item {
          width: parent.width
          height: root.categoryBarHeight

          Row {
            anchors.centerIn: parent
            spacing: Style.space(6)

            Repeater {
              model: root.categoryTabs

              Rectangle {
                required property var modelData
                readonly property bool isActive: root.activeCategory === modelData.id && root.filterText.trim() === ""

                width: Math.ceil(catLabel.implicitWidth) + Style.space(22)
                height: Style.space(28)
                radius: height / 2
                color: isActive ? root.glassPillActive : (catMa.containsMouse ? root.glassPillHover : root.glassPillInactive)
                border.width: 1
                border.color: isActive ? root.glassInnerRim : root.glassTileBorder

                Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                Text {
                  id: catLabel
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: modelData.label
                  color: root.themeFg
                  opacity: isActive ? 1.0 : 0.72
                  font.family: root.uiFont
                  font.pixelSize: Style.space(12)
                  font.weight: isActive ? Font.DemiBold : Font.Medium
                  renderType: Text.NativeRendering
                }

                MouseArea {
                  id: catMa
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (root.filterText.trim() !== "") searchInput.text = ""
                    root.setCategory(modelData.id)
                  }
                }
              }
            }
          }
        }

        // Main App Grid / List Container
        Item {
          width: parent.width
          height: parent.height - root.headerBlockHeight

          // Grid Mode (macOS Tahoe Applications Grid)
          GridView {
            id: grid
            visible: !root.listView
            objectName: "appGrid"
            anchors.fill: parent
            model: root.apps
            clip: true
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds

            WheelHandler {
              acceptedDevices: PointerDevice.TouchPad
              target: null
              onWheel: function(event) {
                var bottom = grid.originY + Math.max(0, grid.contentHeight - grid.height)
                grid.contentY = Math.max(grid.originY, Math.min(bottom, grid.contentY - event.pixelDelta.y * Style.touchpadScrollFactor))
              }
            }

            delegate: Item {
              id: cell

              required property int index
              required property var modelData
              readonly property bool selected: index === root.selectedIndex
              readonly property bool hovered: cellMouse.containsMouse
              property point pressPoint
              property bool moved: false

              width: root.cellWidth
              height: root.cellHeight

              // Soft Liquid Glass hover/selection card
              Rectangle {
                anchors.fill: parent
                anchors.margins: Style.space(4)
                radius: Style.space(18)
                color: (cell.hovered || cell.selected) ? root.glassTileSelected : "transparent"
                border.width: cell.selected ? 1 : 0
                border.color: root.glassTileBorder
                opacity: cell.hovered || cell.selected ? 1 : 0

                Behavior on opacity { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
              }

              Image {
                id: icon
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.cellPadding
                width: root.iconSize
                height: root.iconSize
                sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
                source: root.appLibrary ? root.appLibrary.iconSource(cell.modelData.icon) : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: false
                smooth: true
                mipmap: true
                scale: cellMouse.pressed ? 0.93 : ((cell.hovered || cell.selected) ? 1.07 : 1.0)

                Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
              }

              Text {
                id: label
                anchors.top: icon.bottom
                anchors.topMargin: Style.space(8)
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - Style.space(16)
                textFormat: Text.PlainText
                text: root.appLibrary ? root.appLibrary.entryName(cell.modelData) : ""
                color: root.themeFg
                opacity: (cell.hovered || cell.selected) ? 1.0 : 0.88
                font.family: root.uiFont
                font.pixelSize: Style.space(12.5)
                font.weight: (cell.hovered || cell.selected) ? Font.DemiBold : Font.Medium
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignTop
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                renderType: Text.NativeRendering
              }

              MouseArea {
                id: cellMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: true
                onContainsMouseChanged: if (containsMouse && !root.dragging && !root.menuEntry) root.selectedIndex = cell.index
                onPressed: function(event) {
                  cell.moved = false
                  cell.pressPoint = Qt.point(event.x, event.y)
                }
                onPositionChanged: function(event) {
                  if (!(pressedButtons & Qt.LeftButton)) return
                  if (!cell.moved && Math.hypot(event.x - cell.pressPoint.x, event.y - cell.pressPoint.y) > Style.space(4)) cell.moved = true
                  if (cell.moved) root.dragTo(cell.modelData, cell.mapToItem(panel.contentItem, event.x, event.y))
                }
                onReleased: function(event) {
                  if (root.dragging && event.button === Qt.LeftButton) root.dropDrag()
                }
                onCanceled: if (root.dragging) root.close()
                onClicked: function(event) {
                  if (cell.moved) return
                  root.selectedIndex = cell.index
                  if (event.button === Qt.RightButton) {
                    root.openMenu(cell.modelData, cell.mapToItem(panel.contentItem, event.x, event.y))
                    return
                  }
                  if (root.menuEntry) {
                    root.menuEntry = null
                    return
                  }
                  root.launch(cell.index)
                }
              }
            }
          }

          // List Mode (macOS Tahoe Spotlight List View)
          ListView {
            id: list
            visible: root.listView
            anchors.fill: parent
            anchors.leftMargin: Style.space(8)
            anchors.rightMargin: Style.space(12)
            model: root.apps
            clip: true
            spacing: Style.space(3)
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
              id: listRow
              required property int index
              required property var modelData
              readonly property bool selected: index === root.selectedIndex

              width: list.width
              height: Style.space(48)
              radius: Style.space(12)
              color: (selected || listRowMa.containsMouse) ? root.glassTileSelected : "transparent"
              border.width: selected ? 1 : 0
              border.color: root.glassTileBorder

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(12)
                anchors.rightMargin: Style.space(14)
                spacing: Style.space(12)

                Image {
                  width: Style.space(32)
                  height: Style.space(32)
                  sourceSize: Qt.size(64, 64)
                  source: root.appLibrary ? root.appLibrary.iconSource(listRow.modelData.icon) : ""
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                  mipmap: true
                }

                Text {
                  textFormat: Text.PlainText
                  text: root.appLibrary ? root.appLibrary.entryName(listRow.modelData) : ""
                  color: root.themeFg
                  font.family: root.uiFont
                  font.pixelSize: Style.space(13.5)
                  font.weight: listRow.selected ? Font.DemiBold : Font.Medium
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                }

                Text {
                  textFormat: Text.PlainText
                  text: root.appLibrary ? root.appLibrary.version(listRow.modelData) : ""
                  color: root.themeFg
                  opacity: 0.45
                  font.family: root.uiFont
                  font.pixelSize: Style.space(11)
                }
              }

              MouseArea {
                id: listRowMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onContainsMouseChanged: if (containsMouse && !root.menuEntry) root.selectedIndex = listRow.index
                onClicked: function(event) {
                  root.selectedIndex = listRow.index
                  if (event.button === Qt.RightButton) {
                    root.openMenu(listRow.modelData, listRow.mapToItem(panel.contentItem, event.x, event.y))
                    return
                  }
                  if (root.menuEntry) { root.menuEntry = null; return }
                  root.launch(listRow.index)
                }
              }
            }
          }

          // Sleek macOS thin overlay scrollbar
          Rectangle {
            readonly property var scroller: root.listView ? list : grid
            readonly property bool canScroll: scroller.contentHeight > scroller.height + 2
            readonly property real ratio: canScroll ? Math.max(0.08, scroller.height / scroller.contentHeight) : 1
            readonly property real progress: canScroll ? Math.max(0, Math.min(1, scroller.contentY / (scroller.contentHeight - scroller.height))) : 0

            visible: canScroll
            anchors.right: parent.right
            anchors.rightMargin: 2
            y: Math.round(progress * (parent.height - height))
            width: Style.space(5)
            height: Math.round(parent.height * ratio)
            radius: width / 2
            color: root.isDark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0, 0, 0, 0.22)
            opacity: scroller.moving ? 0.9 : 0.35

            Behavior on opacity { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
          }

          Text {
            anchors.centerIn: parent
            visible: root.apps.length === 0
            textFormat: Text.PlainText
            text: root.filterText ? Commons.I18n.t("dock.noAppsMatch").arg(root.filterText) : "No apps in this category"
            color: root.themeFg
            opacity: 0.58
            font.family: root.uiFont
            font.pixelSize: Style.space(15)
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
      color: root.glassMenuFill
      border.width: 1
      border.color: root.glassTileBorder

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
      color: rowMouse.containsMouse ? "#FFFFFF" : root.themeFg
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
