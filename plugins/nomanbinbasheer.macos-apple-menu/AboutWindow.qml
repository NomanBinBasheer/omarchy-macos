import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

PanelWindow {
  id: aboutWin

  property var bar: null
  property var anchorWindow: null
  property var strings: null
  property bool open: false
  property string sfDir: ""

  signal closeRequested()

  // Live system info model
  property bool loaded: false
  property string hostName: "Omarchy PC"
  property string hostVersion: ""
  property string cpuName: ""
  property string cpuDetails: ""
  property string gpu: ""
  property string display: ""
  property string diskUsed: ""
  property string diskTotal: ""
  property int diskPct: 0
  property string diskFs: ""
  property string memUsed: ""
  property string memTotal: ""
  property int memPct: 0
  property string omarchyVersion: ""
  property string channel: ""
  property string hostname: ""
  property string kernel: ""
  property string wm: ""
  property string packages: ""
  property string themeName: ""
  property var themePalette: ["#F7768E", "#9ECE6A", "#E0AF68", "#7AA2F7", "#BB9AF7", "#7DCFFF"]
  property string osAge: ""
  property string uptime: ""
  property string updatedShort: ""
  property string updatedFull: ""
  property bool copiedFlash: false

  readonly property string uiFont: Qt.fontFamilies().indexOf("SF Pro Text") >= 0 ? "SF Pro Text" : "Adwaita Sans"
  readonly property color primaryText: "#FFFFFF"
  readonly property color secondaryText: Qt.rgba(1, 1, 1, 0.72)
  readonly property color tertiaryText: Qt.rgba(1, 1, 1, 0.48)
  readonly property color appleBlue: "#0A84FF"
  readonly property color appleGreen: "#30D158"
  readonly property color appleOrange: "#FF9F0A"
  readonly property color appleRed: "#FF453A"
  readonly property color applePurple: "#BF5AF2"
  readonly property color appleIndigo: "#5E5CE6"
  readonly property color appleCyan: "#32ADE6"
  readonly property color applePink: "#FF375F"

  function t(key, fallback) {
    if (strings && typeof strings.t === "function") {
      var v = strings.t(key)
      if (v && v !== key) return v
    }
    return fallback
  }

  function cleanCpuName(raw) {
    if (!raw) return "—"
    return raw.replace(/\(R\)/g, "").replace(/\(TM\)/g, "").replace(/\s+/g, " ").trim()
  }

  function formatNumberCommas(str) {
    var m = /^(\d+)(.*)$/.exec(String(str || "").trim())
    if (!m) return str || "—"
    var n = m[1].replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    return n + m[2]
  }

  function refresh() {
    if (infoProc.running) return
    infoOutBuf = ""
    var themePath = (Commons.Color && Commons.Color.currentThemePath) ? String(Commons.Color.currentThemePath) : ""
    infoProc.command = ["python3", "-c", collectorScript, themePath]
    infoProc.running = true
  }

  function copySpecsToClipboard() {
    var lines = [
      "Omarchy " + omarchyVersion + (channel ? " (" + channel + ")" : ""),
      "Host: " + hostName + (hostname ? " (" + hostname + ")" : ""),
      "Chip: " + cleanCpuName(cpuName) + (cpuDetails ? " " + cpuDetails : ""),
      "Graphics: " + gpu,
      "Display: " + display,
      "Memory: " + memUsed + " / " + memTotal + " (" + memPct + "%)",
      "Storage: " + diskUsed + " / " + diskTotal + " (" + diskPct + "%) · " + diskFs,
      "Kernel: " + kernel,
      "Window Manager: " + wm,
      "Packages: " + packages,
      "Theme: " + themeName,
      "OS Age: " + osAge + " · Uptime: " + uptime
    ]
    copyProc.command = ["wl-copy", lines.join("\n")]
    copyProc.running = true
    copiedFlash = true
    copiedTimer.restart()
  }

  property string infoOutBuf: ""

  readonly property string collectorScript: `
import json, platform, re, shutil, subprocess, sys, time
from pathlib import Path

def cmd(args, default=""):
    try:
        return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL, timeout=2).strip()
    except Exception:
        return default

def read_first(p, default=""):
    try:
        return Path(p).read_text().strip()
    except Exception:
        return default

host_name = read_first("/sys/devices/virtual/dmi/id/product_name") or platform.node()
host_ver = read_first("/sys/devices/virtual/dmi/id/product_version")
cpu_name = cmd(["omarchy-branding-about-cpu", "name"])
cpu_details = cmd(["omarchy-branding-about-cpu", "details"])

gpu = ""
for line in cmd(["lspci"]).splitlines():
    if "VGA compatible controller" in line or "3D controller" in line:
        part = line.split(":", 2)[-1].strip()
        m = re.findall(r"\\[([^\\]]+)\\]", part)
        gpu = m[-1] if m else part
        break

disp = ""
try:
    mons = json.loads(cmd(["hyprctl", "monitors", "-j"], "[]"))
    if mons:
        m = mons[0]
        w, h = m.get("width", 0), m.get("height", 0)
        rr = round(m.get("refreshRate", 60))
        scale = m.get("scale", 1.0)
        scale_str = f" @ {scale:g}\\u00d7" if scale and abs(scale - 1.0) > 0.01 else ""
        suffix = " \\u00b7 Built-in" if str(m.get("name", "")).startswith("eDP") else ""
        disp = f"{w}\\u00d7{h}{scale_str}, {rr} Hz{suffix}"
except Exception:
    pass

st = shutil.disk_usage("/")
disk_total_gib = st.total / (1024**3)
disk_used_gib = (st.total - st.free) / (1024**3)
disk_pct = round(100 * (st.total - st.free) / st.total) if st.total else 0
disk_fs = cmd(["findmnt", "-no", "FSTYPE", "/"], "btrfs")

mem = {}
for line in read_first("/proc/meminfo").splitlines():
    parts = line.split()
    if len(parts) >= 2:
        mem[parts[0].rstrip(":")] = int(parts[1]) * 1024
mem_total = mem.get("MemTotal", 0)
mem_avail = mem.get("MemAvailable", 0)
mem_used = max(0, mem_total - mem_avail)
mem_total_gib = mem_total / (1024**3)
mem_used_gib = mem_used / (1024**3)
mem_pct = round(100 * mem_used / mem_total) if mem_total else 0

omarchy_ver = cmd(["omarchy-version"])
channel = cmd(["omarchy-version-channel"])
hostname = platform.node()
kernel = f"{platform.system()} {platform.release()}"
hypr_ver = ""
try:
    hv = json.loads(cmd(["hyprctl", "version", "-j"], "{}"))
    tag = hv.get("tag", "").lstrip("v") or hv.get("version", "")
    if tag:
        hypr_ver = f"Hyprland {tag} (Wayland)"
except Exception:
    pass
pkgs = cmd(["bash", "-c", "pacman -Qq 2>/dev/null | wc -l"])
theme = cmd(["omarchy-theme-current"])

palette = []
theme_dir = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else ""
candidates = []
if theme_dir:
    candidates.append(Path(theme_dir) / "colors.toml")
candidates.extend([
    Path.home() / ".config/omarchy/current/theme/colors.toml",
    Path.home() / ".local/state/omarchy/current/theme/colors.toml",
    Path.home() / ".config/omarchy/theme/colors.toml",
])
for cp in candidates:
    if cp.exists():
        txt = cp.read_text(errors="ignore")
        for key in ["color1", "color2", "color3", "color4", "color5", "color6"]:
            m = re.search(rf"^{key}\\s*=\\s*\\\"(#[0-9a-fA-F]{{6}})\\\"", txt, re.M)
            if m:
                palette.append(m.group(1))
        if palette:
            break

birth = int(cmd(["stat", "-c", "%W", "/var/log"], "0") or 0)
age_days = max(0, int((time.time() - birth) // 86400)) if birth > 0 else 0
up_sec = int(float(read_first("/proc/uptime", "0").split()[0]))
d, h, m = up_sec // 86400, (up_sec % 86400) // 3600, (up_sec % 3600) // 60
uptime_str = f"{d}d {h}h" if d > 0 else (f"{h}h {m}m" if h > 0 else f"{m}m")
updated_full = cmd(["omarchy-version-pkgs"])
updated_short = updated_full
m_up = re.search(r"(\\d{1,2})\\s+([A-Za-z]+)\\s+\\d{4}\\s+at\\s+(\\d{2}:\\d{2})", updated_full)
if m_up:
    day_num = int(m_up.group(1))
    mon = m_up.group(2)[:3]
    tm = m_up.group(3)
    updated_short = f"{mon} {day_num}, {tm}"

print(json.dumps({
    "hostName": host_name,
    "hostVersion": host_ver,
    "cpuName": cpu_name,
    "cpuDetails": cpu_details,
    "gpu": gpu,
    "display": disp,
    "diskUsed": f"{disk_used_gib:.1f}",
    "diskTotal": f"{disk_total_gib:.1f} GiB",
    "diskPct": disk_pct,
    "diskFs": disk_fs,
    "memUsed": f"{mem_used_gib:.1f}",
    "memTotal": f"{mem_total_gib:.1f} GiB",
    "memPct": mem_pct,
    "omarchyVersion": omarchy_ver,
    "channel": channel,
    "hostname": hostname,
    "kernel": kernel,
    "wm": hypr_ver,
    "packages": f"{pkgs} (pacman)" if pkgs else "",
    "theme": theme,
    "palette": palette,
    "osAge": f"{age_days} days" if age_days else "—",
    "uptime": uptime_str,
    "updatedShort": updated_short or "—",
    "updatedFull": updated_full or "—",
}))
`

  Process {
    id: infoProc
    running: false
    stdout: SplitParser {
      onRead: data => { aboutWin.infoOutBuf += data }
    }
    onExited: function(code) {
      if (code !== 0 || !aboutWin.infoOutBuf) return
      try {
        var obj = JSON.parse(aboutWin.infoOutBuf)
        aboutWin.hostName = String(obj.hostName || "Omarchy PC")
        aboutWin.hostVersion = String(obj.hostVersion || "")
        aboutWin.cpuName = String(obj.cpuName || "")
        aboutWin.cpuDetails = String(obj.cpuDetails || "")
        aboutWin.gpu = String(obj.gpu || "")
        aboutWin.display = String(obj.display || "")
        aboutWin.diskUsed = String(obj.diskUsed || "")
        aboutWin.diskTotal = String(obj.diskTotal || "")
        aboutWin.diskPct = Number(obj.diskPct || 0)
        aboutWin.diskFs = String(obj.diskFs || "")
        aboutWin.memUsed = String(obj.memUsed || "")
        aboutWin.memTotal = String(obj.memTotal || "")
        aboutWin.memPct = Number(obj.memPct || 0)
        aboutWin.omarchyVersion = String(obj.omarchyVersion || "")
        aboutWin.channel = String(obj.channel || "")
        aboutWin.hostname = String(obj.hostname || "")
        aboutWin.kernel = String(obj.kernel || "")
        aboutWin.wm = String(obj.wm || "")
        aboutWin.packages = String(obj.packages || "")
        aboutWin.themeName = String(obj.theme || "")
        if (obj.palette && obj.palette.length > 0) aboutWin.themePalette = obj.palette
        aboutWin.osAge = String(obj.osAge || "—")
        aboutWin.uptime = String(obj.uptime || "—")
        aboutWin.updatedShort = String(obj.updatedShort || "—")
        aboutWin.updatedFull = String(obj.updatedFull || "—")
        aboutWin.loaded = true
      } catch (e) {}
    }
  }

  Process { id: copyProc; running: false }

  Timer {
    id: copiedTimer
    interval: 1800
    onTriggered: aboutWin.copiedFlash = false
  }

  onOpenChanged: {
    if (open) {
      refresh()
      sheenAnim.restart()
      Qt.callLater(function() { aboutKeyTrap.forceActiveFocus() })
    }
  }

  screen: anchorWindow ? anchorWindow.screen : null
  visible: open || dialogCard.opacity > 0.005
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "omarchy-macos-popup"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

  anchors { top: true; bottom: true; left: true; right: true }

  mask: Region {
    item: aboutWin.open ? aboutBackdrop : null
    Region {
      x: 0; y: 0
      width: aboutWin.width
      height: aboutWin.bar ? aboutWin.bar.barSize : 28
      intersection: Intersection.Subtract
    }
  }

  MouseArea {
    id: aboutBackdrop
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: aboutWin.closeRequested()
  }

  Item {
    id: aboutKeyTrap
    anchors.fill: parent
    focus: true
    Keys.onEscapePressed: aboutWin.closeRequested()
  }

  // Inline reusable spec row component (Apple System Settings / About This Mac style)
  component SpecRow: Item {
    id: rowItem
    property string iconName: ""
    property color badgeColor: aboutWin.appleBlue
    property string label: ""
    property string value: ""
    property string subvalue: ""
    property bool stackSubvalue: false
    property bool showDivider: true
    property int meterPct: -1
    property color meterColor: aboutWin.appleBlue
    property var colorDots: []

    width: parent ? parent.width : Style.space(420)
    height: (stackSubvalue && subvalue !== "") ? Style.space(45) : Style.space(35)

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(12)
      anchors.rightMargin: Style.space(12)
      spacing: Style.space(10)

      // Apple HIG semantic rounded-square icon badge (21x21, radius 6)
      Rectangle {
        Layout.preferredWidth: Style.space(21)
        Layout.preferredHeight: Style.space(21)
        radius: Style.space(6)
        color: rowItem.badgeColor
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.22)

        // Subtle Apple top gloss inside the badge
        Rectangle {
          anchors.fill: parent
          radius: parent.radius
          gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.24) }
            GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.14) }
          }
        }

        Image {
          anchors.centerIn: parent
          width: Style.space(12.5)
          height: Style.space(12.5)
          source: rowItem.iconName ? (aboutWin.sfDir + rowItem.iconName + ".svg") : ""
          sourceSize: Qt.size(32, 32)
          smooth: true
          mipmap: true
        }
      }

      Text {
        textFormat: Text.PlainText
        text: rowItem.label
        color: aboutWin.secondaryText
        font.family: aboutWin.uiFont
        font.pixelSize: Style.space(12.5)
        font.weight: Font.Medium
        Layout.preferredWidth: Style.space(118)
        elide: Text.ElideRight
      }

      Item { Layout.fillWidth: true }

      // Optional live theme color dots tucked beside theme name
      Row {
        visible: rowItem.colorDots && rowItem.colorDots.length > 0
        spacing: Style.space(4)
        Layout.alignment: Qt.AlignVCenter
        Repeater {
          model: rowItem.colorDots || []
          Rectangle {
            required property var modelData
            width: Style.space(7.5)
            height: Style.space(7.5)
            radius: width / 2
            color: modelData
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.32)
          }
        }
      }

      // Optional compact Tahoe gauge pill tucked beside Memory / Storage readout
      Rectangle {
        visible: rowItem.meterPct >= 0
        Layout.preferredWidth: Style.space(44)
        Layout.preferredHeight: Style.space(5)
        Layout.alignment: Qt.AlignVCenter
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.14)

        Rectangle {
          width: Math.max(height, parent.width * Math.max(0, Math.min(100, rowItem.meterPct)) / 100)
          height: parent.height
          radius: height / 2
          color: rowItem.meterPct >= 85 ? aboutWin.appleRed : (rowItem.meterPct >= 70 ? aboutWin.appleOrange : rowItem.meterColor)
          Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
        }
      }

      // Right-aligned value container with safe eliding
      Column {
        Layout.alignment: Qt.AlignVCenter
        Layout.maximumWidth: Style.space(266)
        spacing: Style.space(1)

        Row {
          anchors.right: parent.right
          spacing: Style.space(5)

          Text {
            textFormat: Text.PlainText
            text: rowItem.value || "—"
            color: aboutWin.primaryText
            font.family: aboutWin.uiFont
            font.pixelSize: Style.space(12.5)
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            width: Math.min(implicitWidth, Style.space(258))
          }

          Text {
            visible: !rowItem.stackSubvalue && rowItem.subvalue !== ""
            textFormat: Text.PlainText
            text: rowItem.subvalue
            color: aboutWin.tertiaryText
            font.family: aboutWin.uiFont
            font.pixelSize: Style.space(11.5)
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Text {
          visible: rowItem.stackSubvalue && rowItem.subvalue !== ""
          anchors.right: parent.right
          textFormat: Text.PlainText
          text: rowItem.subvalue
          color: aboutWin.tertiaryText
          font.family: aboutWin.uiFont
          font.pixelSize: Style.space(11)
          font.weight: Font.Medium
          elide: Text.ElideRight
          width: Math.min(implicitWidth, Style.space(258))
        }
      }
    }

    // macOS HIG inset divider line starting cleanly past the icon badge
    Rectangle {
      visible: rowItem.showDivider
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: Style.space(43)
      anchors.rightMargin: Style.space(12)
      height: 1
      color: Qt.rgba(1, 1, 1, 0.08)
    }
  }

  // Centered macOS 26 Tahoe Liquid Glass About Window
  LiquidGlassTile {
    id: dialogCard
    width: Style.space(472)
    height: Math.ceil(mainCol.implicitHeight) + Style.space(32)
    anchors.centerIn: parent
    anchors.verticalCenterOffset: Style.space(10)
    radius: Style.space(26)
    fillTint: Qt.rgba(0.085, 0.125, 0.185, 0.74)

    property real shown: aboutWin.open ? 1 : 0
    Behavior on shown {
      id: aboutShowAnim
      NumberAnimation {
        duration: Style.duration(aboutShowAnim.targetValue > 0 ? 190 : 120)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }
    opacity: shown
    scale: 0.955 + 0.045 * shown
    transformOrigin: Item.Center

    // Prevent clicks inside card from dismissing
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
    }

    // Authentic macOS Traffic Light Window Controls (Top-Left)
    Row {
      id: trafficLights
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.topMargin: Style.space(16)
      anchors.leftMargin: Style.space(16)
      spacing: Style.space(8)
      z: 5

      // Red Close Traffic Light
      Rectangle {
        width: Style.space(12.5)
        height: Style.space(12.5)
        radius: width / 2
        color: closeBtnMa.pressed ? "#E0443E" : "#FF5F57"
        border.width: 0.75
        border.color: Qt.rgba(0, 0, 0, 0.25)

        Image {
          visible: closeBtnMa.containsMouse
          anchors.centerIn: parent
          width: Style.space(7)
          height: Style.space(7)
          source: aboutWin.sfDir + "xmark.svg"
          sourceSize: Qt.size(18, 18)
          opacity: 0.72
        }

        MouseArea {
          id: closeBtnMa
          anchors.fill: parent
          anchors.margins: -Style.space(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: aboutWin.closeRequested()
        }
      }

      // Disabled Yellow & Green glass dots (exact macOS About This Mac non-resizable sheet behavior)
      Rectangle {
        width: Style.space(12.5)
        height: Style.space(12.5)
        radius: width / 2
        color: Qt.rgba(1, 1, 1, 0.14)
        border.width: 0.75
        border.color: Qt.rgba(1, 1, 1, 0.12)
      }
      Rectangle {
        width: Style.space(12.5)
        height: Style.space(12.5)
        radius: width / 2
        color: Qt.rgba(1, 1, 1, 0.14)
        border.width: 0.75
        border.color: Qt.rgba(1, 1, 1, 0.12)
      }
    }

    Column {
      id: mainCol
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.topMargin: Style.space(18)
      anchors.leftMargin: Style.space(20)
      anchors.rightMargin: Style.space(20)
      spacing: Style.space(12)

      // ── Hero Emblem & OS Title Block ─────────────────────────────────
      Column {
        width: parent.width
        spacing: Style.space(8)

        // Sculpted Apple Liquid Glass Omarchy Hero Emblem with subtle living sheen
        Item {
          width: Style.space(90)
          height: Style.space(90)
          anchors.horizontalCenter: parent.horizontalCenter

          Image {
            id: heroEmblem
            anchors.fill: parent
            source: aboutWin.sfDir + "omarchy-apple-hero.svg"
            sourceSize: Qt.size(256, 256)
            smooth: true
            mipmap: true
            scale: heroMa.pressed ? 0.96 : (heroMa.containsMouse ? 1.03 : 1.0)
            Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
          }

          // Subtle diagonal glass glint sweeping across the squircle on open/click
          Item {
            anchors.fill: parent
            anchors.margins: Style.space(5)
            clip: true

            Rectangle {
              id: sheenBar
              width: Style.space(28)
              height: parent.height * 1.8
              y: -parent.height * 0.4
              x: -Style.space(46)
              rotation: 26
              opacity: 0
              gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.0) }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.26) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
              }

              SequentialAnimation {
                id: sheenAnim
                PauseAnimation { duration: Style.duration(220) }
                ParallelAnimation {
                  NumberAnimation { target: sheenBar; property: "x"; from: -Style.space(46); to: Style.space(110); duration: Style.duration(650); easing.type: Easing.OutCubic }
                  SequentialAnimation {
                    NumberAnimation { target: sheenBar; property: "opacity"; from: 0; to: 1; duration: Style.duration(180) }
                    NumberAnimation { target: sheenBar; property: "opacity"; from: 1; to: 0; duration: Style.duration(470) }
                  }
                }
              }
            }
          }

          MouseArea {
            id: heroMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sheenAnim.restart()
          }
        }

        // Title + Version + Channel Pill
        Column {
          width: parent.width
          spacing: Style.space(4)

          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Style.space(8)

            Text {
              textFormat: Text.PlainText
              text: "Omarchy"
              color: aboutWin.primaryText
              font.family: aboutWin.uiFont
              font.pixelSize: Style.space(22)
              font.weight: Font.Bold
              font.letterSpacing: -0.4
              anchors.verticalCenter: parent.verticalCenter
            }

            // Frosted version pill
            Rectangle {
              visible: aboutWin.omarchyVersion !== ""
              height: Style.space(21)
              width: verRow.implicitWidth + Style.space(14)
              radius: height / 2
              anchors.verticalCenter: parent.verticalCenter
              color: Qt.rgba(1, 1, 1, 0.11)
              border.width: 1
              border.color: Qt.rgba(1, 1, 1, 0.18)

              Row {
                id: verRow
                anchors.centerIn: parent
                spacing: Style.space(5)

                Text {
                  textFormat: Text.PlainText
                  text: aboutWin.omarchyVersion
                  color: aboutWin.primaryText
                  font.family: aboutWin.uiFont
                  font.pixelSize: Style.space(11.5)
                  font.weight: Font.DemiBold
                  anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                  visible: aboutWin.channel !== ""
                  width: Style.space(5)
                  height: Style.space(5)
                  radius: width / 2
                  color: aboutWin.appleGreen
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  visible: aboutWin.channel !== ""
                  textFormat: Text.PlainText
                  text: aboutWin.channel
                  color: "#7AE582"
                  font.family: aboutWin.uiFont
                  font.pixelSize: Style.space(11)
                  font.weight: Font.Medium
                  anchors.verticalCenter: parent.verticalCenter
                }
              }
            }
          }

          // Model & Hostname Subtitle
          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: aboutWin.hostName + (aboutWin.hostname ? ("  ·  " + aboutWin.hostname) : "")
            color: aboutWin.secondaryText
            font.family: aboutWin.uiFont
            font.pixelSize: Style.space(12)
            font.weight: Font.Medium
            elide: Text.ElideRight
          }
        }
      }

      // ── Hardware Grouped Liquid Glass Card ───────────────────────────
      Column {
        width: parent.width
        spacing: Style.space(5)

        Text {
          textFormat: Text.PlainText
          text: aboutWin.t("hardware", "Hardware")
          color: aboutWin.tertiaryText
          font.family: aboutWin.uiFont
          font.pixelSize: Style.space(11)
          font.weight: Font.DemiBold
          leftPadding: Style.space(10)
        }

        Rectangle {
          width: parent.width
          height: hwCol.implicitHeight
          radius: Style.space(15)
          color: Qt.rgba(1, 1, 1, 0.065)
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.11)

          Column {
            id: hwCol
            width: parent.width
            spacing: 0

            SpecRow {
              iconName: "cpu"
              badgeColor: aboutWin.appleBlue
              label: aboutWin.t("chip", "Chip")
              value: aboutWin.cleanCpuName(aboutWin.cpuName)
              subvalue: aboutWin.cpuDetails
              stackSubvalue: true
            }
            SpecRow {
              iconName: "square-stack-3d-up-fill"
              badgeColor: aboutWin.appleIndigo
              label: aboutWin.t("graphics", "Graphics")
              value: aboutWin.gpu
            }
            SpecRow {
              iconName: "device-desktop"
              badgeColor: aboutWin.appleCyan
              label: aboutWin.t("display", "Display")
              value: aboutWin.display
            }
            SpecRow {
              iconName: "memorychip"
              badgeColor: aboutWin.applePurple
              label: aboutWin.t("memory", "Memory")
              value: aboutWin.memUsed + " / " + aboutWin.memTotal
              subvalue: aboutWin.memPct + "%"
              meterPct: aboutWin.memPct
              meterColor: aboutWin.applePurple
            }
            SpecRow {
              iconName: "archivebox-fill"
              badgeColor: aboutWin.appleOrange
              label: aboutWin.t("storage", "Storage")
              value: aboutWin.diskUsed + " / " + aboutWin.diskTotal
              subvalue: aboutWin.diskFs
              meterPct: aboutWin.diskPct
              meterColor: aboutWin.appleOrange
              showDivider: false
            }
          }
        }
      }

      // ── Software Grouped Liquid Glass Card ───────────────────────────
      Column {
        width: parent.width
        spacing: Style.space(5)

        Text {
          textFormat: Text.PlainText
          text: aboutWin.t("software", "Software")
          color: aboutWin.tertiaryText
          font.family: aboutWin.uiFont
          font.pixelSize: Style.space(11)
          font.weight: Font.DemiBold
          leftPadding: Style.space(10)
        }

        Rectangle {
          width: parent.width
          height: swCol.implicitHeight
          radius: Style.space(15)
          color: Qt.rgba(1, 1, 1, 0.065)
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.11)

          Column {
            id: swCol
            width: parent.width
            spacing: 0

            SpecRow {
              iconName: "gear"
              badgeColor: "#6366F1"
              label: aboutWin.t("kernel", "Kernel")
              value: aboutWin.kernel
            }
            SpecRow {
              iconName: "macwindow"
              badgeColor: aboutWin.appleBlue
              label: aboutWin.t("windowing", "Window Manager")
              value: aboutWin.wm
            }
            SpecRow {
              iconName: "cube-box-fill"
              badgeColor: aboutWin.appleOrange
              label: aboutWin.t("packages", "Packages")
              value: aboutWin.formatNumberCommas(aboutWin.packages)
            }
            SpecRow {
              iconName: "paintbrush"
              badgeColor: aboutWin.applePink
              label: aboutWin.t("theme", "Appearance")
              value: aboutWin.themeName
              colorDots: aboutWin.themePalette
              showDivider: false
            }
          }
        }
      }

      // ── Floating Tahoe Stat Trio (OS Age · Uptime · Updated) ─────────
      RowLayout {
        width: parent.width
        spacing: Style.space(8)

        // OS Age Pill
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: Style.space(52)
          radius: Style.space(14)
          color: Qt.rgba(1, 1, 1, 0.065)
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.11)

          Column {
            anchors.centerIn: parent
            spacing: Style.space(3)
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(4)
              Image {
                width: Style.space(11); height: Style.space(11)
                anchors.verticalCenter: parent.verticalCenter
                source: aboutWin.sfDir + "hourglass-purple.svg"
                sourceSize: Qt.size(24, 24); smooth: true; mipmap: true
              }
              Text {
                textFormat: Text.PlainText
                text: aboutWin.t("osAge", "OS Age")
                color: aboutWin.tertiaryText
                font.family: aboutWin.uiFont
                font.pixelSize: Style.space(10.5)
                font.weight: Font.Medium
              }
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: aboutWin.osAge || "—"
              color: aboutWin.primaryText
              font.family: aboutWin.uiFont
              font.pixelSize: Style.space(12.5)
              font.weight: Font.DemiBold
            }
          }
        }

        // Uptime Pill
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: Style.space(52)
          radius: Style.space(14)
          color: Qt.rgba(1, 1, 1, 0.065)
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.11)

          Column {
            anchors.centerIn: parent
            spacing: Style.space(3)
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(4)
              Image {
                width: Style.space(11); height: Style.space(11)
                anchors.verticalCenter: parent.verticalCenter
                source: aboutWin.sfDir + "clock-fill-cyan.svg"
                sourceSize: Qt.size(24, 24); smooth: true; mipmap: true
              }
              Text {
                textFormat: Text.PlainText
                text: aboutWin.t("uptime", "Uptime")
                color: aboutWin.tertiaryText
                font.family: aboutWin.uiFont
                font.pixelSize: Style.space(10.5)
                font.weight: Font.Medium
              }
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: aboutWin.uptime || "—"
              color: aboutWin.primaryText
              font.family: aboutWin.uiFont
              font.pixelSize: Style.space(12.5)
              font.weight: Font.DemiBold
            }
          }
        }

        // Last Updated Pill
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: Style.space(52)
          radius: Style.space(14)
          color: Qt.rgba(1, 1, 1, 0.065)
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.11)

          Column {
            anchors.centerIn: parent
            spacing: Style.space(3)
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(4)
              Image {
                width: Style.space(11); height: Style.space(11)
                anchors.verticalCenter: parent.verticalCenter
                source: aboutWin.sfDir + "arrow-down-circle-fill-green.svg"
                sourceSize: Qt.size(24, 24); smooth: true; mipmap: true
              }
              Text {
                textFormat: Text.PlainText
                text: aboutWin.t("updated", "Updated")
                color: aboutWin.tertiaryText
                font.family: aboutWin.uiFont
                font.pixelSize: Style.space(10.5)
                font.weight: Font.Medium
              }
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: aboutWin.updatedShort || "—"
              color: aboutWin.primaryText
              font.family: aboutWin.uiFont
              font.pixelSize: Style.space(12.5)
              font.weight: Font.DemiBold
            }
          }
        }
      }

      // ── Action Pills Row (More Info… · Copy Specs · Terminal) ────────
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(8)
        topPadding: Style.space(2)

        // More Info… (System Settings)
        Rectangle {
          height: Style.space(30)
          width: moreRow.implicitWidth + Style.space(24)
          radius: height / 2
          color: moreMa.pressed ? Qt.rgba(1, 1, 1, 0.24) : (moreMa.containsMouse ? Qt.rgba(1, 1, 1, 0.19) : Qt.rgba(1, 1, 1, 0.12))
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.20)
          Behavior on color { ColorAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

          Row {
            id: moreRow
            anchors.centerIn: parent
            spacing: Style.space(6)
            Text {
              textFormat: Text.PlainText
              text: aboutWin.t("moreInfo", "More Info…")
              color: aboutWin.primaryText
              font.family: aboutWin.uiFont
              font.pixelSize: Style.space(12.5)
              font.weight: Font.Medium
            }
          }

          MouseArea {
            id: moreMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              aboutWin.closeRequested()
              if (aboutWin.bar) aboutWin.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"setup\"}'")
            }
          }
        }

        // Copy Specs
        Rectangle {
          height: Style.space(30)
          width: copyRow.implicitWidth + Style.space(22)
          radius: height / 2
          color: aboutWin.copiedFlash
                 ? Qt.rgba(0.19, 0.82, 0.35, 0.28)
                 : (copyMa.pressed ? Qt.rgba(1, 1, 1, 0.24) : (copyMa.containsMouse ? Qt.rgba(1, 1, 1, 0.19) : Qt.rgba(1, 1, 1, 0.12)))
          border.width: 1
          border.color: aboutWin.copiedFlash ? Qt.rgba(0.19, 0.82, 0.35, 0.55) : Qt.rgba(1, 1, 1, 0.20)
          Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

          Row {
            id: copyRow
            anchors.centerIn: parent
            spacing: Style.space(5)
            Image {
              width: Style.space(12); height: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              source: aboutWin.sfDir + (aboutWin.copiedFlash ? "checkmark-green.svg" : "doc-on-doc.svg")
              sourceSize: Qt.size(28, 28); smooth: true; mipmap: true
            }
            Text {
              textFormat: Text.PlainText
              text: aboutWin.copiedFlash ? aboutWin.t("copied", "Copied") : aboutWin.t("copySpecs", "Copy Specs")
              color: aboutWin.copiedFlash ? "#7AE582" : aboutWin.primaryText
              font.family: aboutWin.uiFont
              font.pixelSize: Style.space(12.5)
              font.weight: Font.Medium
            }
          }

          MouseArea {
            id: copyMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: aboutWin.copySpecsToClipboard()
          }
        }

        // Classic Fastfetch Terminal View
        Rectangle {
          height: Style.space(30)
          width: termRow.implicitWidth + Style.space(20)
          radius: height / 2
          color: termMa.pressed ? Qt.rgba(1, 1, 1, 0.22) : (termMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
          border.width: 1
          border.color: Qt.rgba(1, 1, 1, 0.15)
          Behavior on color { ColorAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

          Row {
            id: termRow
            anchors.centerIn: parent
            spacing: Style.space(5)
            Image {
              width: Style.space(12); height: Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              source: aboutWin.sfDir + "chevron-left-slash-chevron-right.svg"
              sourceSize: Qt.size(28, 28); smooth: true; mipmap: true
              opacity: 0.84
            }
            Text {
              textFormat: Text.PlainText
              text: aboutWin.t("terminal", "Terminal")
              color: aboutWin.secondaryText
              font.family: aboutWin.uiFont
              font.pixelSize: Style.space(12)
              font.weight: Font.Medium
            }
          }

          MouseArea {
            id: termMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              aboutWin.closeRequested()
              if (aboutWin.bar) aboutWin.bar.run("omarchy-launch-about")
            }
          }
        }
      }

      // Quiet Apple-style legal/system footer
      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: "Omarchy Linux · Arch-based" + (aboutWin.hostVersion ? (" · " + aboutWin.hostVersion) : "")
        color: Qt.rgba(1, 1, 1, 0.34)
        font.family: aboutWin.uiFont
        font.pixelSize: Style.space(10.5)
        font.weight: Font.Normal
      }
    }
  }
}
