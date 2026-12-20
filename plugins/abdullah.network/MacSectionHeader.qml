import QtQuick
import qs.Commons
import qs.Ui

// macOS-style section heading: SF Pro, semibold, secondary colour, sentence
// case (Omarchy's strings arrive in ALL CAPS). The same file is copied into
// each abdullah.* plugin that uses it.
PanelSectionHeader {
  fontFamily: "SF Pro Text"
  font.bold: false
  font.weight: Font.DemiBold
  function sentenceCase() {
    var t = text
    if (!t || t !== t.toUpperCase() || !/[A-Z]{2}/.test(t)) return
    // Sentence case, keeping acronyms ("DNS provider", "CPU usage").
    var keep = ["DNS", "IP", "IPV4", "IPV6", "CPU", "GPU", "RAM", "SSD", "VPN", "USB", "AI", "API", "URL", "QR", "MAC", "SSID", "LAN", "WAN", "OS"]
    var words = t.toLowerCase().split(" ")
    for (var i = 0; i < words.length; i++) {
      var up = words[i].toUpperCase()
      if (keep.indexOf(up.replace(/[^A-Z0-9]/g, "")) !== -1) words[i] = up
    }
    var out = words.join(" ")
    text = out.charAt(0).toUpperCase() + out.slice(1)
  }
  onTextChanged: sentenceCase()
  Component.onCompleted: sentenceCase()
}
