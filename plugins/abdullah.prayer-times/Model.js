function dateParts(date, offset) {
  if (typeof offset === "number") {
    var local = new Date(date.getTime() + offset * 1000)
    return {year: local.getUTCFullYear(), month: local.getUTCMonth() + 1,
      day: local.getUTCDate(), hour: local.getUTCHours(), minute: local.getUTCMinutes()}
  }
  return {year: date.getFullYear(), month: date.getMonth() + 1,
    day: date.getDate(), hour: date.getHours(), minute: date.getMinutes()}
}

function dayKey(date, offset) {
  var parts = dateParts(date, offset)
  return parts.year + "-" + parts.month + "-" + parts.day
}

function timeLabel(value) {
  var parts = String(value).split(" ")[0].split(":")
  var hour = Number(parts[0])
  return (hour % 12 || 12) + ":" + parts[1] + (hour < 12 ? " AM" : " PM")
}

function display(days, now, city, error, offset) {
  var clock = dateParts(now, offset)
  var today = days.find(function(day) {
    return Number(day.date.gregorian.day) === clock.day
      && Number(day.date.gregorian.month.number) === clock.month
      && Number(day.date.gregorian.year) === clock.year
  })
  if (!today) return {text: "Prayer times", rows: [], next: "", date: "", tooltip: (city ? "Prayer times for " + city : "Detecting city by IP") + "\n" + (error || "Loading...")}
  var prayers = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]
  var rows = [city + " | Hanafi", today.date.readable, ""]
  ;["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"].forEach(function(name) {
    rows.push(name + "   " + timeLabel(today.timings[name]))
  })
  var minutes = clock.hour * 60 + clock.minute
  var next = prayers.find(function(name) {
    var parts = today.timings[name].split(" ")[0].split(":")
    return Number(parts[0]) * 60 + Number(parts[1]) > minutes
  })
  var label = next ? next + " " + timeLabel(today.timings[next]) : "Fajr tomorrow"
  rows.push("", "Saved location", "Karachi calculation method | AlAdhan", "Calculated start times; mosque jamaat times may differ.")
  if (error) rows.push(error)
  return {text: label, tooltip: rows.join("\n"), next: next || "", date: today.date.readable,
    rows: ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"].map(function(name) {
      return {name: name, time: timeLabel(today.timings[name])}
    })}
}

function parseGeocodingResults(raw) {
  try {
    var data = JSON.parse(String(raw || "{}"))
    var results = data.results
    if (!Array.isArray(results) || !results.length) return []

    var out = []
    for (var i = 0; i < results.length && out.length < 5; i++) {
      var r = results[i]
      if (!r || typeof r.name !== "string") continue
      var name = r.name.replace(/^\s+|\s+$/g, "").slice(0, 120)
      var lat = Number(r.latitude)
      var lon = Number(r.longitude)
      if (!name || !isFinite(lat) || !isFinite(lon) || Math.abs(lat) > 90 || Math.abs(lon) > 180) continue
      var country = typeof r.country === "string" ? r.country.replace(/^\s+|\s+$/g, "").slice(0, 120) : ""
      var admin1 = typeof r.admin1 === "string" ? r.admin1.replace(/^\s+|\s+$/g, "").slice(0, 120) : ""
      var zone = typeof r.timezone === "string" ? r.timezone.replace(/^\s+|\s+$/g, "").slice(0, 80) : ""
      var region = [admin1, country].filter(function(part) { return !!part }).join(", ")
      out.push({
        name: name,
        country: country,
        description: region,
        latitude: lat,
        longitude: lon,
        timezone: zone
      })
    }
    return out
  } catch (e) {
    return []
  }
}

function locationCommit(text, suggestions, selectedIndex) {
  var choices = Array.isArray(suggestions) ? suggestions : []
  if (choices.length > 0) {
    var idx = Math.max(0, Math.min(parseInt(selectedIndex, 10) || 0, choices.length - 1))
    var pick = choices[idx]
    if (pick) return pick
  }
  var trimmed = String(text || "").replace(/^\s+|\s+$/g, "")
  if (!trimmed) return null
  var comma = trimmed.lastIndexOf(",")
  if (comma > 0) {
    var city = trimmed.slice(0, comma).replace(/^\s+|\s+$/g, "").slice(0, 120)
    var country = trimmed.slice(comma + 1).replace(/^\s+|\s+$/g, "").slice(0, 120)
    if (city && country) return { name: city, country: country, latitude: null, longitude: null, timezone: "" }
  }
  return { name: trimmed.slice(0, 120), country: "", latitude: null, longitude: null, timezone: "" }
}
