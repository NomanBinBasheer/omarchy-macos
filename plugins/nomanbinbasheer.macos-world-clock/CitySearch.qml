import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// A button that opens into a city search: a field, then the matching cities
// with their zone and offset - the zone catalogue first, then the places the
// geocoder knows. Arrows move the selection, Return picks it, Escape backs
// out. Inline rather than a dropdown so the results grow the panel instead of
// running off the bottom of the screen.
Column {
  id: search

  // [{ label, value }] from Model.zoneOptions.
  property var options: []
  property int limit: 6
  // Room under the offline matches for the geocoder's places.
  property int placeLimit: 4
  // Query -> the geocoder's places for it, [] until they land; read inside a
  // binding, so its dependencies track.
  property var placesFor: function(text) { return [] }
  property var placesPending: function(text) { return false }
  // Rows already on the list, which the places leave out.
  property var existing: []
  // False when the search is opened by something other than its own button.
  property bool showButton: true
  // Zone id -> offset text; read inside a binding, so its dependencies track.
  property var offsetLabel: function(zoneId) { return "" }
  property bool loading: false
  property string buttonText: Commons.I18n.t("elsewhen.addCity")
  property string placeholderText: Commons.I18n.t("elsewhen.searchCities")
  property string loadingText: Commons.I18n.t("elsewhen.loadingZones")
  property real fontSize: Style.font.bodySmall
  property color foreground: Commons.Color.foreground
  property color dim: Qt.darker(foreground, 1.55)
  property color fainter: Qt.darker(foreground, 2.1)
  property string fontFamily: Style.font.family

  // False when the host shows CityMatches elsewhere.
  property bool inlineResults: true
  // The host's keyboard cursor is on the button.
  property bool hasCursor: false

  property bool active: false
  readonly property string query: field.text
  readonly property var matches: {
    if (!active) return []
    var offline = Model.searchZones(options, query, limit)
    return Model.mergePlaces(offline, placesFor(query), existing, limit + placeLimit)
  }
  readonly property bool searching: active && placesPending(query)
  // An index, not the match itself: the list is rebuilt on every keystroke.
  property int selectedIndex: 0

  // `place` carries the coordinates and region of a geocoded city, when there are any.
  signal picked(string label, string id, var place)
  signal dismissed()

  onQueryChanged: selectedIndex = 0
  onMatchesChanged: if (selectedIndex >= matches.length) selectedIndex = 0

  function start() {
    selectedIndex = 0
    active = true
    Qt.callLater(function() { field.text = ""; field.forceActiveFocus() })
  }

  // The hidden field would keep the keyboard, so the host takes it back on dismissed.
  function stop() {
    active = false
    field.text = ""
    dismissed()
  }

  function pick(match) {
    picked(match.label, match.value, match.lat === undefined ? null
      : { lat: match.lat, lon: match.lon, region: match.region || "" })
    stop()
  }

  function pickSelected() {
    if (matches.length > 0) pick(matches[Util.clamp(selectedIndex, 0, matches.length - 1)])
  }

  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"

  spacing: Style.space(8)

  // Floating Liquid Glass "+ Add a City" Capsule Pill
  LiquidGlassTile {
    visible: !search.active && search.showButton
    width: parent.width
    height: Style.space(44)
    radius: Style.space(22)
    focused: search.hasCursor
    fillTint: addBtnMa.containsMouse || search.hasCursor ? Qt.rgba(0.17, 0.24, 0.35, 0.72) : Qt.rgba(0.11, 0.16, 0.24, 0.62)

    Row {
      anchors.centerIn: parent
      readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"

  spacing: Style.space(8)

      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(22); height: width; radius: width / 2
        color: "#0A84FF"
        Image {
          anchors.centerIn: parent
          width: Style.space(11); height: Style.space(11)
          source: search.sfDir + "plus.svg"
          sourceSize: Qt.size(48, 48); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
        }
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: search.buttonText.replace(/^\+\s*/, "")
        color: "#FFFFFF"
        font.family: search.fontFamily
        font.pixelSize: Style.space(13.5)
        font.weight: Font.DemiBold
      }
    }

    MouseArea {
      id: addBtnMa
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: search.start()
    }
  }

  LiquidGlassTile {
    visible: search.active
    width: parent.width
    implicitHeight: fieldWrapCol.implicitHeight + Style.space(16)
    radius: Style.space(20)

    Column {
      id: fieldWrapCol
      anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
      anchors.margins: Style.space(8)
      readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"

  spacing: Style.space(8)

      Rectangle {
        width: parent.width
        height: Style.space(36)
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.30)
        border.width: 1.5
        border.color: field.activeFocus ? "#0A84FF" : Qt.rgba(1, 1, 1, 0.22)

        TextInput {
          id: field
          anchors.fill: parent
          anchors.leftMargin: Style.space(14)
          anchors.rightMargin: Style.space(34)
          verticalAlignment: TextInput.AlignVCenter
          color: "#FFFFFF"
          selectionColor: "#0A84FF"
          font.family: search.fontFamily
          font.pixelSize: Style.space(13)
          font.weight: Font.Medium
          clip: true
          Keys.onEscapePressed: search.stop()
          Keys.onReturnPressed: search.pickSelected()
          Keys.onEnterPressed: search.pickSelected()
          Keys.onUpPressed: search.selectedIndex = Model.moveSelection(search.selectedIndex, -1, search.matches.length)
          Keys.onDownPressed: search.selectedIndex = Model.moveSelection(search.selectedIndex, 1, search.matches.length)

          Text {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: field.text.length === 0
            textFormat: Text.PlainText
            text: search.placeholderText
            color: Qt.rgba(1, 1, 1, 0.45)
            font.family: search.fontFamily
            font.pixelSize: Style.space(12.5)
          }
        }

        Rectangle {
          anchors.right: parent.right; anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(22); height: width; radius: width / 2
          color: clsMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.12)
          Image {
            anchors.centerIn: parent
            width: Style.space(10); height: Style.space(10)
            source: search.sfDir + "xmark.svg"
            sourceSize: Qt.size(48, 48); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
          }
          MouseArea { id: clsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: search.stop() }
        }
      }

      CityMatches {
        width: parent.width
        visible: search.active && search.inlineResults
        citySearch: search
      }
    }
  }
}
