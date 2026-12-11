// Map view for the status page: trail routes and places from the served KML,
// with names, beacon details and tour stops from the live master Sheet.

const mapView = { map: null, layer: null, kml: null, ready: null, trail: "" };
const TRAIL_COLORS = ["#1b7a52", "#c0571b", "#2a62b8", "#9b3fa8", "#b8901b", "#1b8c96", "#b83a5a", "#5c6b1b"];

const canonicalTrailId = value =>
  String(value ?? "").trim().toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/-+/g, "-").replace(/^-|-$/g, "");

function parseKml(text) {
  const doc = new DOMParser().parseFromString(text, "application/xml");
  if (doc.querySelector("parsererror")) throw Error("The KML file could not be read.");
  const points = new Map(), routes = [];
  const coords = node => (node?.textContent ?? "").trim().split(/\s+/).filter(Boolean)
    .map(tuple => tuple.split(",").map(Number)).filter(([lng, lat]) => Number.isFinite(lat) && Number.isFinite(lng))
    .map(([lng, lat]) => [lat, lng]);
  for (const placemark of doc.getElementsByTagNameNS("*", "Placemark")) {
    const data = {};
    for (const d of placemark.getElementsByTagNameNS("*", "Data")) {
      data[d.getAttribute("name")] = d.getElementsByTagNameNS("*", "value")[0]?.textContent?.trim() ?? "";
    }
    const name = placemark.getElementsByTagNameNS("*", "name")[0]?.textContent?.trim() ?? "";
    const point = placemark.getElementsByTagNameNS("*", "Point")[0];
    if (point && data.recordKey) {
      const [position] = coords(point.getElementsByTagNameNS("*", "coordinates")[0]);
      if (position) points.set(data.recordKey, { name, position });
    }
    for (const kind of ["LineString", "Polygon"]) {
      for (const shape of placemark.getElementsByTagNameNS("*", kind)) {
        const line = coords(shape.getElementsByTagNameNS("*", "coordinates")[0]);
        if (line.length > 1) routes.push({ name, kind, line, trailId: canonicalTrailId(data.trailId), location: data.location ?? "" });
      }
    }
  }
  return { points, routes };
}

function ensureMapLoaded() {
  mapView.ready ??= (async () => {
    const status = document.querySelector("#map-status");
    status.textContent = "Loading the map…";
    const [kml] = await Promise.all([
      fetch("/talking-trails.kml", { cache: "no-store", signal: AbortSignal.timeout(15000) })
        .then(response => { if (!response.ok) throw Error(`KML HTTP ${response.status}`); return response.text(); }),
      ensureSheetLoaded(),
    ]);
    mapView.kml = parseKml(kml);
    if (!window.L) throw Error("The map library did not load.");
    mapView.map = L.map("trail-map", { scrollWheelZoom: false });
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      maxZoom: 19, attribution: "© OpenStreetMap contributors",
    }).addTo(mapView.map);
    mapView.layer = L.layerGroup().addTo(mapView.map);
    document.querySelector("#map-trail").addEventListener("change", event => {
      mapView.trail = event.target.value;
      drawMap(true);
    });
    drawMap(true);
  })().catch(error => {
    mapView.ready = null;
    document.querySelector("#map-status").textContent = "Map unavailable: " + error.message;
  });
  return mapView.ready;
}

function trailColor(trailId, trails) {
  const index = trails.findIndex(trail => canonicalTrailId(trail.id) === trailId);
  return TRAIL_COLORS[(index < 0 ? trails.length : index) % TRAIL_COLORS.length];
}

function placeStyle(row) {
  if (!row || row["App Inclusion"] !== "Active") return { color: "#7d8a84", label: "Not in the app (Draft, Retired or no Sheet row)" };
  return row.Minor ? { color: "#1b7a52", label: "In the app, with a beacon" } : { color: "#2a62b8", label: "In the app, no beacon" };
}

function placePopup(recordKey, point, row) {
  const box = document.createElement("div");
  box.className = "map-popup";
  const title = document.createElement("strong");
  title.textContent = row?.name || point.name || recordKey;
  box.append(title);
  const facts = [
    ["Record", recordKey],
    ["App", row?.["App Inclusion"]],
    ["Beacon", row?.Minor ? `Major ${row.Major || "—"} · Minor ${row.Minor}` : row ? "None" : ""],
    ["Status", row?.Status],
    ["Category", row?.category],
  ].filter(([, value]) => value);
  const list = document.createElement("dl");
  for (const [label, value] of facts) {
    const dt = document.createElement("dt"); dt.textContent = label;
    const dd = document.createElement("dd"); dd.textContent = value;
    list.append(dt, dd);
  }
  box.append(list);
  if (row?.description) {
    const text = document.createElement("p"); text.textContent = row.description; box.append(text);
  }
  const image = row?.imagePath && (row.imagePath.startsWith("https://") ? row.imagePath
    : "https://trails.warringtoneac.org/" + row.imagePath.replace(/^\/+/, ""));
  if (image && image.startsWith("https://trails.warringtoneac.org/")) {
    const img = document.createElement("img"); img.src = image; img.alt = row.imageAlt || ""; img.loading = "lazy";
    box.append(img);
  }
  const href = row && sheetRow(`Beacons row ${row.sheetRow}`);
  if (href) {
    const link = document.createElement("a");
    link.href = href; link.target = "_blank"; link.rel = "noopener"; link.textContent = "Open Sheet row ↗";
    box.append(link);
  } else if (!row) {
    const note = document.createElement("p"); note.textContent = "No Beacons row uses this recordKey."; box.append(note);
  }
  return box;
}

function numberedIcon(text, color) {
  const icon = document.createElement("span");
  icon.className = "stop-icon";
  icon.style.background = color;
  icon.textContent = text;
  return L.divIcon({ html: icon.outerHTML, className: "", iconSize: [26, 26], iconAnchor: [13, 13] });
}

function drawMap(fit) {
  if (!mapView.map || !mapView.kml) return;
  const { points, routes } = mapView.kml;
  const trails = sheetRecords("Trails");
  const places = new Map(sheetRecords("Beacons").map(row => [row.recordKey, row]));
  const select = document.querySelector("#map-trail");
  const options = [["", "All trails and places"], ...trails
    .filter(trail => trail.id)
    .map(trail => [canonicalTrailId(trail.id), `${trail.name || trail.id} · ${trail.location}`])];
  if (select.options.length !== options.length) {
    select.replaceChildren(...options.map(([value, label]) => new Option(label, value)));
  }
  select.value = mapView.trail;

  const layer = mapView.layer;
  layer.clearLayers();
  const focus = mapView.trail;
  const bounds = [];
  for (const route of routes) {
    const selected = !focus || route.trailId === focus;
    const color = trailColor(route.trailId, trails);
    const name = trails.find(trail => canonicalTrailId(trail.id) === route.trailId)?.name || route.name;
    const options = { color, weight: selected ? 5 : 3, opacity: selected ? 0.9 : 0.25, fill: false,
      dashArray: route.kind === "Polygon" ? "6 6" : null };
    const shape = (route.kind === "Polygon" ? L.polygon : L.polyline)(route.line, options).bindTooltip(name || "Unnamed route");
    layer.addLayer(shape);
    if (selected && focus) bounds.push(...route.line);
  }

  const stopsList = document.querySelector("#map-stops");
  stopsList.replaceChildren();
  const stopKeys = new Set();
  if (focus) {
    const trail = trails.find(t => canonicalTrailId(t.id) === focus);
    const color = trailColor(focus, trails);
    const stops = sheetRecords("Stop Content")
      .filter(row => canonicalTrailId(row["Trail ID"]) === focus && /^\d+$/.test(row["Stop Order"] ?? ""))
      .sort((a, b) => Number(a["Stop Order"]) - Number(b["Stop Order"]));
    const ends = [["Start", trail?.["Start recordKey"]], ["End", trail?.["End recordKey"]]].filter(([, key]) => key);
    const entries = [
      ...ends.filter(([label]) => label === "Start").map(([label, key]) => ({ label: "S", title: "Trail start", key })),
      ...stops.map(row => ({ label: row["Stop Order"], title: places.get(row["KML recordKey"])?.name, key: row["KML recordKey"], row })),
      ...ends.filter(([label]) => label === "End").map(([label, key]) => ({ label: "E", title: "Trail end", key })),
    ];
    for (const entry of entries) {
      stopKeys.add(entry.key);
      const point = points.get(entry.key);
      const item = document.createElement("li");
      const badge = document.createElement("span"); badge.className = "stop-icon"; badge.style.background = color; badge.textContent = entry.label;
      const text = document.createElement("span");
      text.textContent = (entry.title || point?.name || entry.key) + (point ? "" : " (no map point)");
      item.append(badge, text);
      if (entry.row?.["Forward Instructions"]) {
        const next = document.createElement("small"); next.textContent = entry.row["Forward Instructions"]; item.append(next);
      }
      stopsList.append(item);
      if (!point) continue;
      bounds.push(point.position);
      const marker = L.marker(point.position, { icon: numberedIcon(entry.label, color), zIndexOffset: 1000 })
        .bindPopup(() => placePopup(entry.key, point, places.get(entry.key)));
      layer.addLayer(marker);
      item.addEventListener("click", () => { mapView.map.setView(point.position, Math.max(mapView.map.getZoom(), 17)); marker.openPopup(); });
    }
    document.querySelector("#map-trail-note").textContent = trail?.trailDistanceDescription || "";
  } else {
    document.querySelector("#map-trail-note").textContent = "";
  }
  document.querySelector("#map-stops-panel").hidden = !focus;

  for (const [recordKey, point] of points) {
    if (stopKeys.has(recordKey)) continue;
    const row = places.get(recordKey);
    const style = placeStyle(row);
    const marker = L.circleMarker(point.position, {
      radius: 6, color: "white", weight: 1.5, fillColor: style.color, fillOpacity: focus ? 0.35 : 0.95,
    }).bindPopup(() => placePopup(recordKey, point, row));
    layer.addLayer(marker);
    if (!focus) bounds.push(point.position);
  }
  if (!focus) for (const route of routes) bounds.push(...route.line);

  const counts = trails.length ? `${trails.length} trails · ` : "";
  document.querySelector("#map-status").textContent =
    `${counts}${points.size} map points · Sheet loaded at ${sheetView.loadedAt?.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" }) ?? "—"}`;
  if (fit && bounds.length) mapView.map.fitBounds(bounds, { padding: [24, 24], maxZoom: 18 });
}
