// One authentic macOS 26 Tahoe Liquid Glass notification banner.
// Layout.js decides where it goes and Service.qml animates it there;
// the card owns its glass material, squircle app icon, optional right-side
// media preview, typography, Liquid Glass action pills, and hover-reveal
// top-left circular close button.

import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

import "Security.js" as Security
import "Delivery.js" as Delivery
import "Store.js" as Store
import "Icons.js" as Icons
import "AppleIcons.js" as AppleIcons

Item {
  id: card

  property var row: ({})
  property var place: ({ xOffset: 0, y: 0, scale: 1, opacity: 1, z: 1, front: true, hidden: false })
  property var scene: null                   // owns the clock; without it the card stands still
  property bool expanded: false
  property bool sole: false                  // the only card on screen
  property bool paused: false
  property bool hovered: false
  property bool selected: false              // the keyboard's card
  property double now: Date.now()
  property real baseWidth: Style.space(368)
  property real minWidth: Style.space(220)
  property real maxWidth: Style.space(440)
  property var actions: []                   // what the sender put on the wire

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"

  // Adaptive dark / light theme detection from Omarchy's active palette
  readonly property color themeBg: Commons.Color.notifications.background
  readonly property bool isDark: (themeBg.r * 0.299 + themeBg.g * 0.587 + themeBg.b * 0.114) < 0.5
  readonly property color titleColor: isDark ? "#F7F8FC" : "#12141A"
  readonly property color bodyColor: isDark ? Qt.rgba(0.95, 0.96, 0.99, 0.80) : Qt.rgba(0.08, 0.09, 0.12, 0.76)
  readonly property color stampColor: isDark ? Qt.rgba(0.92, 0.94, 0.98, 0.48) : Qt.rgba(0.10, 0.12, 0.16, 0.46)
  readonly property color linkTint: isDark ? "#4DA3FF" : "#0066CC"

  // The pointer in the deck's coordinates: the deck owns hover, so cards and
  // their buttons work out what is under it themselves.
  property real hoverX: -1
  property real hoverY: -1
  readonly property real localHoverX: hoverX - x
  readonly property real localHoverY: hoverY - y

  function pointerOver(item) {
    if (!hovered) return false
    var origin = item.mapToItem(card, 0, 0)
    return localHoverX >= origin.x && localHoverX <= origin.x + item.width
        && localHoverY >= origin.y && localHoverY <= origin.y + item.height
  }

  // The card's internal crossfade duration.
  readonly property int fade: Style.duration(140)

  signal expired()
  signal activated()
  signal dismissed()
  signal codeCopied(string code)
  signal actionInvoked(string identifier)
  signal execInvoked(int index)
  signal linkOpened()

  readonly property bool critical: row.urgency === 2
  readonly property bool hasBody: String(row.body || "").length > 0
  readonly property var formatLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property string ageText: AppleIcons.formatTimestamp(row.ts, now, formatLocale, I18n)
  readonly property bool redacted: Store.redacted(row)

  // Sender's own attached image URL (screenshot, avatar, agent logo)
  readonly property string sentImageUrl: /^image:\/\/qsimage\/[0-9]+\/[0-9]+$/.test(String(row.image || ""))
                                         ? String(row.image) : Security.localImageUrl(row.image)
  readonly property bool hasMediaAttachment: AppleIcons.isMediaAttachment(row, sentImageUrl)
  readonly property var appleBadge: AppleIcons.resolve(row)

  // Strip a leading glyph prefix ("󰂚  Silenced") when we already show a clean
  // macOS squircle badge so we don't draw duplicate Nerd Font icons in the title.
  readonly property string cleanSummary: {
    var raw = redacted ? I18n.t("notifications.redactedSummary") : String(row.summary || "")
    if (Delivery.summaryStartsWithGlyph(raw)) {
      var trimmed = raw.replace(/^\s+/, "")
      var offset = 1
      var first = trimmed.charCodeAt(0)
      if (first >= 0xd800 && first <= 0xdbff && trimmed.length > 1) offset = 2
      return trimmed.slice(offset).replace(/^\s+/, "")
    }
    return raw
  }

  // Compact single-line status toast vs. full multi-line / rich banner
  readonly property bool compactSingleLine: !hasBody && allDeeds.length === 0 && !attachment.ready
  readonly property real padX: Style.space(13)
  readonly property real padY: compactSingleLine ? Style.space(10) : Style.space(12)
  readonly property real cardRadius: compactSingleLine ? Style.space(18) : Style.space(20)

  // Cards behind the front of a collapsed stack hide their text cleanly so
  // translucent Liquid Glass cards never bleed text through one another.
  property real contentOpacity: expanded || place.front ? 1 : 0
  Behavior on contentOpacity {
    id: contentFade
    enabled: !(card.scene && card.scene.jumping)
    NumberAnimation {
      duration: contentFade.targetValue > 0 ? card.fade : card.fade / 2
      easing.type: Easing.OutCubic
    }
  }

  // The body opens in an expanded deck, or on hover when alone on screen.
  readonly property bool bodyOpen: expanded || (hovered && sole)
  readonly property int bodyLines: bodyOpen ? 8 : 2

  // Every verification code the body carried.
  readonly property var foundCodes: {
    var all = String(row.codes || row.code || "").split(" ")
    var out = []
    for (var i = 0; i < all.length; i++) if (all[i]) out.push(all[i])
    return out
  }

  // Buttons an Omarchy sender asked for (--action), as commands the shell runs.
  readonly property var execActions: Security.parseExecActions(row.execActions) || []

  // Every button, in Delivery.deeds' order, with the code labels translated.
  readonly property var allDeeds: {
    var out = Delivery.deeds(row, actions)
    for (var i = 0; i < out.length; i++)
      if (out[i].kind === "code")
        out[i].label = foundCodes.length > 1 ? I18n.t("notifications.copyThisCode").arg(out[i].value)
                                             : I18n.t("notifications.copyCode")
    return out
  }

  readonly property bool hasVerificationCode: String(row.code || "").length > 0

  function doDeed(deed) {
    var kind = String(deed.kind || "")
    if (kind === "action") { actionInvoked(String(deed.value)); return }
    if (kind === "exec") { execInvoked(Number(deed.value)); return }
    codeCopied(String(deed.value))
    copiedCode = String(deed.value)
    tick.restart()
  }

  // The code last copied, ticked for a moment: copying is silent.
  property string copiedCode: ""
  Timer { id: tick; interval: 1400; onTriggered: card.copiedCode = "" }

  // Pausing holds the remaining time rather than restarting it.
  property real remaining: Number(row.duration || 0)
  readonly property bool ticking: Number(row.duration || 0) > 0 && !paused
  readonly property string arrival: String(row.ts) + ":" + String(row.duration)
  property bool reloading: false
  onArrivalChanged: {
    remaining = Number(row.duration || 0)
    thumb.failed = 0
    reloading = true
    Qt.callLater(function() { card.reloading = false })
  }

  Timer {
    interval: 500
    repeat: true
    running: card.ticking && card.remaining > 0
    onTriggered: {
      card.remaining -= interval
      if (card.remaining <= 0) card.expired()
    }
  }

  // Single-line status toasts hug their content smoothly (within [minWidth, baseWidth]);
  // multi-line, rich-media, and action banners keep the canonical macOS 356px column.
  readonly property bool dynamicWidth: compactSingleLine
  readonly property real naturalWidth: Math.ceil(
    padX * 2
    + thumb.width + layout.spacing
    + titleProbe.implicitWidth + 2
    + (card.hasVerificationCode ? Style.space(12) + Style.space(5) : 0)
    + (ageText.length > 0 ? stamp.implicitWidth + Style.space(10) : 0)
  )
  readonly property real targetWidth: dynamicWidth
      ? Math.min(baseWidth, Math.max(minWidth, naturalWidth))
      : baseWidth
  property real drawnWidth: targetWidth

  width: drawnWidth > 0 ? drawnWidth : targetWidth
  height: body.height

  LayoutMirroring.enabled: Commons.I18n.rightToLeft
  LayoutMirroring.childrenInherit: true

  // ---------------------------------------------------- height measurements
  // Summed explicitly so deedArea's height never feeds back into a loop.
  readonly property real textBlock:
      headline.height + (hasBody ? column.spacing + bodyBox.height : 0)
  readonly property real restingBlock:
      headline.height + (hasBody ? column.spacing + bodyBox.restHeight : 0)
  readonly property real leadingHeight: Math.max(thumb.height, attachment.ready ? attachment.slot : 0)
  readonly property real textOffset: Math.max(0, (leadingHeight - restingBlock) / 2)

  readonly property real fixedHeight:
      padY * 2 + Math.max(leadingHeight, textOffset + textBlock)

  readonly property real targetHeight: fixedHeight + deedArea.wanted
  property real drawnHeight: targetHeight

  y: scene ? scene.at(row.key, "y") : 0
  z: place.z
  scale: scene ? scene.at(row.key, "scale") : 1
  opacity: place.hidden ? 0 : (scene ? scene.at(row.key, "opacity") : 1)
  transformOrigin: Item.Top

  enabled: !place.hidden && !place.leaving

  // Authentic macOS 26 Tahoe Liquid Glass surface
  GlassPlate {
    id: plate
    width: body.width
    height: body.height
    radius: card.cardRadius
    isDark: card.isDark
    hovered: card.hovered && card.place.front
    selected: card.selected
    critical: card.critical
    behind: !card.expanded && !card.place.front
  }

  Item {
    id: body
    width: parent.width
    height: card.drawnHeight
    clip: true

    Row {
      id: layout
      anchors {
        left: parent.left
        top: parent.top
        leftMargin: card.padX
        topMargin: card.padY
      }
      width: Math.max(1, card.targetWidth - card.padX * 2)
      spacing: Style.space(10)

      // --------------------------------------------------- Leading App Squircle
      Item {
        id: thumb
        readonly property real slot: card.compactSingleLine ? Style.space(26) : Style.space(38)
        readonly property real cornerR: card.compactSingleLine ? Style.space(7) : Style.space(9.5)
        width: slot
        height: slot
        y: Math.max(0, (Math.max(card.restingBlock, attachment.ready ? attachment.slot : 0) - height) / 2)
        opacity: card.contentOpacity

        function entryIcon(icon) {
          var value = String(icon || "")
          if (value.charAt(0) === "/") return Util.fileUrl(value)
          if (!value) return ""
          var library = card.scene && card.scene.shell ? card.scene.shell.appLibrary : null
          var indexed = library && library.iconIndex && Object.prototype.hasOwnProperty.call(library.iconIndex, value)
            ? library.iconIndex[value] : ""
          if (indexed && library.userIconsPath && indexed.indexOf(library.userIconsPath) === 0)
            return library.iconSource(value)
          var themed = Quickshell.iconPath(value, true)
          if (themed) return themed
          return indexed ? library.iconSource(value) : ""
        }

        function firstOf(names, look) {
          for (var i = 0; i < names.length; i++) {
            var found = look(names[i])
            if (found) return found
          }
          return ""
        }

        // Only use sender's image in the leading slot when it's an avatar/logo
        // (not a screenshot/media attachment which goes in the right-side preview).
        readonly property string leadingSent: card.hasMediaAttachment ? "" : card.sentImageUrl

        readonly property var sources: {
          var appsRevision = DesktopEntries.applications.values.length
          var want = Icons.candidates(card.row)
          var found = [
            leadingSent,
            firstOf(want.themed, function(name) { return thumb.entryIcon(name) }),
            firstOf(want.entries, function(name) {
              var entry = DesktopEntries.heuristicLookup(name)
              return entry ? thumb.entryIcon(entry.icon) : ""
            })
          ]
          return found.filter(function(url, i) { return url && found.indexOf(url) === i })
        }
        readonly property string sourcesKey: sources.join("\n")
        property int failed: 0
        onSourcesKeyChanged: failed = 0

        // Prefer bespoke Apple Tahoe squircle for Omarchy system/utility alerts
        // unless the sender explicitly provided a custom logo/avatar (e.g. agent logo).
        readonly property bool preferAppleSquircle: !!card.appleBadge && leadingSent === ""
        readonly property string best: preferAppleSquircle ? "" : (sources[failed] || "")
        readonly property bool pictured: picture.status === Image.Ready && best !== ""
        readonly property bool photo: best !== "" && best === leadingSent
        readonly property bool mono: !photo && Icons.isSymbolic(best)
        readonly property bool showAppleBadge: !pictured && !!card.appleBadge
        readonly property bool showGlyphFallback: !pictured && !showAppleBadge && String(card.row.glyph || "").length > 0
        readonly property bool showLetterFallback: !pictured && !showAppleBadge && !showGlyphFallback

        // 1. Authentic macOS 26 Tahoe Gradient Squircle + SF Symbol SVG
        Rectangle {
          id: appleSquircle
          anchors.fill: parent
          visible: thumb.showAppleBadge
          radius: thumb.cornerR
          gradient: Gradient {
            GradientStop { position: 0.0; color: card.appleBadge ? card.appleBadge.top : "#545C6E" }
            GradientStop { position: 1.0; color: card.appleBadge ? card.appleBadge.bottom : "#303542" }
          }

          // Subtle top glass sheen & inner rim (macOS Tahoe app icon polish)
          Rectangle {
            anchors.fill: parent
            radius: parent.radius
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.24)
            gradient: Gradient {
              GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.20) }
              GradientStop { position: 0.42; color: "transparent" }
              GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.10) }
            }
          }

          Image {
            anchors.centerIn: parent
            readonly property real iconScale: card.appleBadge && card.appleBadge.scale ? card.appleBadge.scale : 0.56
            width: Math.round(parent.width * iconScale)
            height: Math.round(parent.height * iconScale)
            source: thumb.showAppleBadge ? (card.sfDir + card.appleBadge.svg) : ""
            sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
            smooth: true
            mipmap: true
          }
        }

        // 2. Fallback squircle backdrop (for symbolic icons, Nerd Font glyphs, or initial letter)
        Rectangle {
          anchors.fill: parent
          visible: thumb.showGlyphFallback || thumb.showLetterFallback || (thumb.pictured && thumb.mono)
          radius: thumb.cornerR
          gradient: Gradient {
            GradientStop { position: 0.0; color: card.isDark ? Qt.rgba(0.24, 0.26, 0.34, 0.92) : Qt.rgba(0.86, 0.88, 0.93, 0.95) }
            GradientStop { position: 1.0; color: card.isDark ? Qt.rgba(0.16, 0.18, 0.24, 0.92) : Qt.rgba(0.76, 0.79, 0.85, 0.95) }
          }
          border.width: 1
          border.color: card.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.08)

          Text {
            visible: thumb.showLetterFallback
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: String(card.row.source || card.row.app || "?").substring(0, 1).toUpperCase()
            color: card.titleColor
            font.family: card.uiFont
            font.pixelSize: Math.round(thumb.slot * 0.45)
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
          }

          Text {
            visible: thumb.showGlyphFallback
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: String(card.row.glyph || "")
            color: card.titleColor
            font.family: Delivery.omarchyGlyph(card.row.glyph) ? "omarchy" : Style.font.family
            font.pixelSize: Math.round(thumb.slot * 0.52)
          }
        }

        // 3. Real App Icon / Website Favicon / Agent Logo / Contact Avatar
        Rectangle {
          anchors.fill: parent
          visible: thumb.pictured && thumb.photo
          radius: thumb.cornerR
          color: card.isDark ? Qt.rgba(0.14, 0.16, 0.21, 0.85) : Qt.rgba(0.92, 0.93, 0.96, 0.90)
        }

        Image {
          id: picture
          anchors.fill: parent
          anchors.margins: thumb.mono ? Math.round(thumb.slot * 0.18) : 0
          visible: thumb.pictured
          source: card.reloading ? "" : thumb.best
          onStatusChanged: if (status === Image.Error && thumb.failed < thumb.sources.length) thumb.failed += 1
          fillMode: thumb.photo ? Image.PreserveAspectCrop : Image.PreserveAspectFit
          sourceSize.width: Math.ceil(thumb.slot * Screen.devicePixelRatio)
          sourceSize.height: Math.ceil(thumb.slot * Screen.devicePixelRatio)
          asynchronous: true
          smooth: true
          mipmap: true
          cache: !(thumb.photo && thumb.best.indexOf("file:") === 0)
          layer.enabled: visible
          layer.effect: MultiEffect {
            maskEnabled: !thumb.mono
            maskSource: thumbMask
            brightness: thumb.mono ? 1.0 : 0.0
            colorization: thumb.mono ? 1.0 : 0.0
            colorizationColor: card.titleColor
          }
        }

        Rectangle {
          id: thumbMask
          anchors.fill: parent
          visible: false
          layer.enabled: true
          radius: thumb.cornerR
          color: "black"
        }

        // Crisp subtle hairline border over rounded avatars/photos
        Rectangle {
          anchors.fill: parent
          visible: thumb.pictured && thumb.photo
          radius: thumb.cornerR
          color: "transparent"
          border.width: 1
          border.color: card.isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.10)
        }
      }

      // --------------------------------------------------- Title & Body Column
      Column {
        id: column
        y: card.textOffset
        width: Math.max(1, layout.width
               - thumb.width - layout.spacing
               - (attachment.ready ? attachment.slot + layout.spacing : 0))
        spacing: Style.space(2)

        Item {
          id: headline
          width: parent.width
          height: Math.max(title.implicitHeight, stamp.implicitHeight)
          opacity: card.contentOpacity

          Text {
            id: title
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.top: parent.top
            width: Math.max(1, parent.width
                   - (card.ageText.length > 0 ? stamp.implicitWidth + Style.space(8) : 0)
                   - (card.hasVerificationCode ? Style.space(12) + Style.space(5) : 0))
            text: card.cleanSummary
            color: card.titleColor
            font.family: card.uiFont
            font.pixelSize: Style.space(13)
            font.weight: Font.DemiBold
            font.letterSpacing: -0.12
            lineHeight: 1.18
            wrapMode: Text.Wrap
            maximumLineCount: card.bodyOpen ? 8 : 2
            elide: Text.ElideRight
            renderType: Text.NativeRendering
          }

          Text {
            id: titleProbe
            visible: false
            textFormat: Text.PlainText
            text: title.text
            font: title.font
          }

          // Subtle SF Key icon badge for 2FA verification codes
          Image {
            id: codeMark
            visible: card.hasVerificationCode
            anchors.verticalCenter: title.verticalCenter
            readonly property real titleInk: Math.min(title.implicitWidth, title.width)
            x: card.LayoutMirroring.enabled
               ? title.x + title.width - titleInk - Style.space(5) - width
               : title.x + titleInk + Style.space(5)
            width: Style.space(12)
            height: Style.space(12)
            source: visible ? card.sfDir + "key-fill.svg" : ""
            sourceSize: Qt.size(28, 28)
            opacity: 0.72
            smooth: true
            mipmap: true
          }

          // Calm macOS relative timestamp ("now", "2m ago", "8:38 PM", "Yesterday")
          Text {
            id: stamp
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: Style.space(1.5)
            visible: card.ageText.length > 0
            text: card.ageText
            color: card.stampColor
            font.family: card.uiFont
            font.pixelSize: Style.space(11)
            font.weight: Font.Normal
            renderType: Text.NativeRendering
          }
        }

        FontMetrics {
          id: metrics
          font.family: card.uiFont
          font.pixelSize: Style.space(12.5)
        }

        Text {
          id: bodyBox
          width: parent.width
          readonly property real restHeight: Math.ceil(Math.max(1, metrics.height * 1.24) * Math.min(2, lineCount))
          visible: card.hasBody
          opacity: card.contentOpacity

          textFormat: Text.StyledText
          text: card.redacted ? I18n.t("notifications.redactedBody") : String(card.row.bodyRich || "")
          color: card.bodyColor
          linkColor: card.linkTint
          font.family: card.uiFont
          font.pixelSize: Style.space(12.5)
          font.weight: Font.Normal
          lineHeight: 1.24
          wrapMode: Text.Wrap
          maximumLineCount: card.bodyLines
          elide: Text.ElideRight
          renderType: Text.NativeRendering
          onLinkActivated: function(url) { card.linkOpened(); Security.openExternalUrl(url) }
        }
      }

      // --------------------------------------------------- Right-Side Media Preview
      // Authentic macOS screenshot / rich media attachment thumbnail (44x44 rounded)
      Item {
        id: attachment
        readonly property real slot: Style.space(40)
        readonly property bool ready: card.hasMediaAttachment && attachImage.status === Image.Ready
        width: ready ? slot : 0
        height: ready ? slot : 0
        visible: ready
        y: Math.max(0, (Math.max(card.restingBlock, thumb.height) - height) / 2)
        opacity: card.contentOpacity

        Rectangle {
          anchors.fill: parent
          radius: Style.space(10)
          color: card.isDark ? Qt.rgba(0.16, 0.18, 0.24, 0.90) : Qt.rgba(0.90, 0.92, 0.95, 0.90)
        }

        Image {
          id: attachImage
          anchors.fill: parent
          source: (card.hasMediaAttachment && !card.reloading) ? card.sentImageUrl : ""
          fillMode: Image.PreserveAspectCrop
          sourceSize.width: Math.ceil(attachment.slot * Screen.devicePixelRatio * 2)
          sourceSize.height: Math.ceil(attachment.slot * Screen.devicePixelRatio * 2)
          asynchronous: true
          smooth: true
          mipmap: true
          cache: !(card.sentImageUrl.indexOf("file:") === 0)
          layer.enabled: attachment.ready
          layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: attachMask
          }
        }

        Rectangle {
          id: attachMask
          anchors.fill: parent
          visible: false
          layer.enabled: true
          radius: Style.space(10)
          color: "black"
        }

        Rectangle {
          anchors.fill: parent
          radius: Style.space(10)
          color: "transparent"
          border.width: 1
          border.color: card.isDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.12)
        }
      }
    }

    // --------------------------------------------------- Liquid Glass Action Pills
    Item {
      id: deedArea
      anchors {
        left: parent.left
        right: parent.right
        bottom: parent.bottom
        leftMargin: card.padX
        rightMargin: card.padX
        bottomMargin: Style.space(11)
      }

      readonly property bool shown: card.allDeeds.length > 0 && (card.expanded ? card.hovered : card.place.front)
      readonly property int columns: Math.max(1, Math.min(3, card.allDeeds.length))
      readonly property int rows: Math.ceil(card.allDeeds.length / columns)
      readonly property real btnHeight: Style.space(27)
      readonly property real colGap: Style.space(8)
      readonly property real rowGap: Style.space(7)
      readonly property real barHeight: rows * btnHeight + Math.max(0, rows - 1) * rowGap
      // Total extra height added to fixedHeight when actions are shown
      readonly property real wanted: shown ? (barHeight + Style.space(11)) : 0
      height: Math.max(0, card.drawnHeight - card.fixedHeight - Style.space(11))
      visible: card.drawnHeight > card.fixedHeight + 1
      clip: true

      Item {
        id: deedRow
        anchors.bottom: parent.bottom
        width: parent.width
        height: deedArea.barHeight
        opacity: deedArea.shown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: card.fade; easing.type: Easing.InOutQuad } }

        Repeater {
          model: card.allDeeds
          DeedButton {
            required property var modelData
            required property int index
            readonly property int line: Math.floor(index / deedArea.columns)
            readonly property int slot: index % deedArea.columns
            readonly property int perLine: line < deedArea.rows - 1 ? deedArea.columns
                                           : card.allDeeds.length - line * deedArea.columns
            readonly property real totalGap: Math.max(0, perLine - 1) * deedArea.colGap
            readonly property real btnW: (deedRow.width - totalGap) / perLine
            readonly property real startX: Math.round(slot * (btnW + deedArea.colGap))
            deed: modelData
            toast: card
            isDark: card.isDark
            uiFont: card.uiFont
            sfDir: card.sfDir
            hint: card.selected && index < 9 ? String(index + 1) : ""
            width: Math.round(btnW)
            x: card.LayoutMirroring.enabled ? deedRow.width - startX - width : startX
            y: line * (deedArea.btnHeight + deedArea.rowGap)
            height: deedArea.btnHeight
          }
        }
      }
    }

    // Under the content (z: -1) so action pills get clicks first.
    // Left click activates/focuses; right/middle click dismisses immediately.
    MouseArea {
      anchors.fill: parent
      z: -1
      hoverEnabled: false
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor

      onClicked: function(mouse) {
        if (mouse.button === Qt.LeftButton) card.activated()
        else card.dismissed()
      }
    }
  }

  // ----------------------------------------- Authentic macOS Top-Left Close Badge
  // Floats cleanly on the outer top-left corner of the Liquid Glass card on hover
  // (or keyboard selection) — identical to macOS Sonoma / Sequoia / 26 Tahoe!
  Item {
    id: closeBadge
    z: 30
    width: Style.space(22)
    height: Style.space(22)
    x: card.LayoutMirroring.enabled ? (card.width - width + Style.space(6)) : -Style.space(6)
    y: -Style.space(6)

    readonly property bool shown: (card.hovered || card.selected) && !card.place.leaving && card.contentOpacity > 0.5
    readonly property bool hot: card.pointerOver(closeBadge)

    enabled: shown
    opacity: shown ? 1 : 0
    scale: shown ? (closeMouse.pressed ? 0.88 : (hot ? 1.06 : 1.0)) : 0.76

    Behavior on opacity { NumberAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic } }

    // Outer shadow contour + Liquid Glass disc
    Rectangle {
      anchors.fill: parent
      radius: width / 2
      color: {
        if (card.isDark)
          return closeBadge.hot ? Qt.rgba(0.28, 0.30, 0.37, 0.95) : Qt.rgba(0.18, 0.20, 0.26, 0.90)
        return closeBadge.hot ? Qt.rgba(0.98, 0.99, 1.0, 0.98) : Qt.rgba(0.94, 0.95, 0.97, 0.94)
      }
      border.width: 1
      border.color: card.isDark ? Qt.rgba(0, 0, 0, 0.48) : Qt.rgba(0, 0, 0, 0.14)
      Behavior on color { ColorAnimation { duration: Style.duration(100) } }

      // Specular inner ring
      Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: card.isDark
          ? Qt.rgba(1, 1, 1, closeBadge.hot ? 0.42 : 0.26)
          : Qt.rgba(1, 1, 1, 0.90)
      }

      // Crisp SF xmark
      Image {
        id: closeGlyph
        anchors.centerIn: parent
        width: Style.space(9)
        height: Style.space(9)
        source: card.sfDir + "xmark.svg"
        sourceSize: Qt.size(24, 24)
        smooth: true
        mipmap: true
        opacity: closeBadge.hot ? 1.0 : 0.82
        layer.enabled: !card.isDark
        layer.effect: MultiEffect {
          colorization: 1.0
          colorizationColor: "#1C1E24"
        }
      }
    }

    MouseArea {
      id: closeMouse
      anchors.fill: parent
      anchors.margins: -Style.space(4)
      cursorShape: Qt.PointingHandCursor
      onClicked: card.dismissed()
    }
  }
}
