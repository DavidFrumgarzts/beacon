// The street map under Beacon's own drawings, in David's map colors (light grey ground, white streets,
// green parks, blue water, grey building blocks, small capital street names): our own style (../map-style.json)
// drawn by MapLibre GL from OpenFreeMap's vector tiles (free, no key, no sign-up; credit always showing).
// Leaflet still draws everything on top (places, routes, areas, your dot); the open-source
// maplibre-gl-leaflet bridge puts the MapLibre map in Leaflet's tile layer.
// If WebGL, the libraries or OpenFreeMap don't work, the same map falls back to OpenStreetMap's standard pictures.
// Tiles are viewed normally, never saved here or in sw.js.
const GL = "https://unpkg.com/maplibre-gl@5.24.1/dist"; // same version as the family view (js/familymap.js)
const BRIDGE = "https://unpkg.com/@maplibre/maplibre-gl-leaflet@0.1.4/leaflet-maplibre-gl.js";
export const STYLE = new URL("../map-style.json", import.meta.url).href;
export const OFM_CREDIT = '<a href="https://openfreemap.org" target="_blank" rel="noopener">OpenFreeMap</a> <a href="https://www.openmaptiles.org/" target="_blank" rel="noopener">© OpenMapTiles</a> Data from <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">OpenStreetMap</a>';
// CARTO now needs an API key, so the fallback is OpenStreetMap's own tiles (light use, credit shown).
const CARTO = "https://tile.openstreetmap.org/{z}/{x}/{y}.png";
const CARTO_CREDIT = '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors';

export const GLOBE_BELOW = 6; // Leaflet zoom under which the globe shows
const GLOBE = { type: ["interpolate", ["linear"], ["zoom"], GLOBE_BELOW - 3, "vertical-perspective", GLOBE_BELOW - 1, "mercator"] }; // MapLibre zoom = Leaflet zoom - 1
let library = null, broken = false; // broken: the vector map failed once; use the pictures from then on
function webgl() {
  try { const c = document.createElement("canvas"); return !!(window.WebGLRenderingContext && (c.getContext("webgl2") || c.getContext("webgl"))); } catch { return false; }
}
const script = (src) => new Promise((resolve, reject) => document.head.append(Object.assign(document.createElement("script"), { src, onload: resolve, onerror: reject })));
// Resolves true once MapLibre GL and the bridge are loaded, false if they can't be (no WebGL, no connection).
export function loadVectorMap() {
  library ??= (async () => {
    if (!webgl() || !window.L) return false;
    document.head.append(Object.assign(document.createElement("link"), { rel: "stylesheet", href: `${GL}/maplibre-gl.css` }));
    if (!window.maplibregl) await script(`${GL}/maplibre-gl.js`);
    if (!L.maplibreGL) await script(BRIDGE); // needs window.L and window.maplibregl
    return !!L.maplibreGL;
  })().catch(() => false);
  return library;
}

// Adds the base map to a Leaflet map. The vector map if it can, else (or if it fails while starting) CARTO's tiles.
export function addBaseMap(map) {
  let gone = false, ready = false, layer = null, timer = 0;
  map.once("unload", () => { gone = true; clearTimeout(timer); });
  const pictures = () => {
    clearTimeout(timer);
    if (gone || layer?.options.carto) return;
    if (layer) { try { map.removeLayer(layer); } catch { /* already gone */ } }
    layer = L.tileLayer(CARTO, { maxZoom: 19, attribution: CARTO_CREDIT, className: "carto", carto: true }).addTo(map);
  };
  // A map that was already taken down (every screen change makes a new one) must not count as a failure:
  // closing it loses its WebGL context on purpose, and that used to switch every later map to the pictures.
  const fail = () => { if (!gone && !ready) { broken = true; pictures(); } };
  loadVectorMap().then((ok) => {
    if (gone) return;
    if (!ok || broken) return pictures();
    try {
      layer = L.maplibreGL({ style: STYLE, attributionControl: { customAttribution: OFM_CREDIT } }).addTo(map);
      const gl = layer.getMaplibreMap();
      map._beaconGl = gl; // placeAt() asks it which named place is under a tap
      // Zoomed far out, the map turns into a globe (like Apple Maps); from zoom 6 in it is the flat map that
      // Leaflet's drawings line up with. Beacon's own drawings are hidden on the globe (app.js, "globe-view").
      // The globe is drawn in the same map colors as the city map (map-style.json), with a soft blue edge
      // (MapLibre's atmosphere), on the dark starry sky from live.css.
      gl.on("style.load", () => {
        try {
          gl.setProjection(GLOBE);
          gl.setSky({ "atmosphere-blend": ["interpolate", ["linear"], ["zoom"], 0, 1, 2.5, 1, 4, 0] });
        } catch { /* an old MapLibre: stays flat */ }
      });
      // MapLibre draws the globe bigger the nearer its center is to a pole (it keeps the flat map's scale there),
      // and the bridge lets the center run past the poles. Every move comes from the bridge through jumpTo, so
      // correct it there: on the globe the center stays within 75 degrees and the globe keeps one size as it turns.
      const jump = gl.jumpTo.bind(gl);
      gl.jumpTo = (to, data) => {
        const c = to?.center && maplibregl.LngLat.convert(to.center);
        const k = c && to.zoom != null ? Math.max(0, Math.min(1, (GLOBE_BELOW - 1 - to.zoom) / 2)) : 0; // 1 = full globe, 0 = flat
        // Names of countries just past the globe's edge are drawn hanging in the sky: cut the picture to a circle a
        // little wider than the globe (165 px across half of it at MapLibre zoom 1, doubling per zoom level).
        // Fully zoomed out, the globe is 165 px from center to edge; on a small map (a phone) that reached under
        // the sheet below the map, so there it is shrunk to fit with room to spare.
        const size = map.getSize(), fit = Math.min(1, (0.46 * Math.min(size.x, size.y)) / 330); // at the farthest zoom (Leaflet 3) the whole globe fits, with a little sky around it
        const r = k === 1 && to.zoom <= 2 ? 165 * fit * 2 ** (to.zoom - 1) * 1.04 : 0, canvas = gl.getCanvas();
        canvas.style.maskImage = canvas.style.webkitMaskImage = r ? `radial-gradient(circle at 50% 50%, #000 ${r}px, transparent ${r + 1}px)` : "";
        if (!k) return jump(to, data);
        map.getContainer().style.backgroundPosition = `${Math.round(-c.lng * 4)}px ${Math.round(c.lat * 4)}px`; // the stars turn with the globe
        const lat = Math.max(-75, Math.min(75, c.lat));
        return jump({ ...to, center: [c.lng, lat], zoom: to.zoom + k * (Math.log2(Math.cos((lat * Math.PI) / 180)) + 0.4 + Math.log2(fit)) }, data);
      };
      // Moving the globe: between its redraws the bridge only slides the old picture sideways (right for a flat
      // map, wrong for a globe: it slid, then jumped back turned). On the globe, redraw on every move, at once.
      map.on("move", () => { if (!gone && map.getZoom() < GLOBE_BELOW) { layer._update(); gl.redraw?.(); } });
      // Leaflet's zoom animation stretches the old picture toward the new place, which a globe can't follow:
      // in the globe's zoom range the map steps to the new zoom instead.
      const animated = map._zoomAnimated;
      map.on("zoomend", () => { map._zoomAnimated = animated && map.getZoom() > GLOBE_BELOW; });
      gl.once("load", () => { ready = true; clearTimeout(timer); map.getContainer().classList.add("vector-map"); });
      // Only the style itself failing is fatal; one slow or missing tile or font is not (it used to drop the whole map).
      gl.on("error", (e) => { if (!e?.sourceId && !e?.tile) fail(); });
      gl.getCanvas().addEventListener("webglcontextlost", () => { if (gone) return; ready = false; fail(); });
      timer = setTimeout(fail, 20000); // nothing after 20 s: the pictures instead
    } catch { fail(); }
  });
}

// The named place (shop, restaurant, station...) drawn at a tapped point of the map, or null.
// point: Leaflet container point. Returns { name, at: [lat, lng] }.
export function placeAt(map, point) {
  const gl = map._beaconGl;
  try {
    if (!gl?.isStyleLoaded()) return null;
    const ll = map.containerPointToLatLng(point), p = gl.project([ll.lng, ll.lat]); // the GL canvas is bigger than the Leaflet box
    const layers = gl.getStyle().layers.filter((l) => l.id.startsWith("poi-")).map((l) => l.id);
    const hit = gl.queryRenderedFeatures([[p.x - 14, p.y - 14], [p.x + 14, p.y + 14]], { layers }).find((f) => f.properties?.name && f.geometry?.type === "Point");
    if (!hit) return null;
    const [lng, lat] = hit.geometry.coordinates;
    return { name: hit.properties["name:en"] || hit.properties.name, at: [lat, lng] };
  } catch { return null; }
}
