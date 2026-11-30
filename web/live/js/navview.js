// The walking view's tilted map: close in, following her and turning the way she faces, with the route and the red
// areas drawn in it. It lies over Home's own map, because Leaflet can't turn: turning only the streets under it would
// slide the red areas off them. Where this map can't load or fails, it takes itself away and Home's map is underneath.
import { loadVectorMap, STYLE, OFM_CREDIT } from "./basemap.js";
import { ringsOf } from "../../js/unsafe.js";

const READY_MS = 12000; // Home's own map already follows her meanwhile, so a slow phone loses nothing by waiting
const TURN_MS = 250, ZOOM = 17;
const lngLat = ([lat, lng]) => [lng, lat];
const feature = (type, coordinates) => ({ type: "Feature", properties: {}, geometry: { type, coordinates } });
const areasJson = (areas) => ({ type: "FeatureCollection", features: areas.flatMap((a) => ringsOf(a)).map((ring) => feature("Polygon", [[...ring, ring[0]].map(lngLat)])) });
const ARROW = '<svg viewBox="0 0 34 34"><path d="M17 8.5 L24 25 L17 21 L10 25 Z"/></svg>';

// Resolves to { follow(at, shot, facing, on, close), setAreas(areas), remove() } once everything is drawn, or null.
// at and to are [lat, lng]; facing is degrees or null; shot is navShot() from js/navigate.js; northUp: never turned or tilted. onFree(): she moved the map herself. onGone(): it failed later.
export async function openNavView(el, { at, facing, line, to, areas, northUp, onFree, onGone }) {
  if (!at || !(await loadVectorMap()) || !el?.isConnected) return null;
  const pitch = northUp ? 0 : 50;
  let gl = null, gone = false, live = false;
  const remove = () => {
    if (gone) return;
    gone = true;
    el.classList.remove("on");
    try { gl?.remove(); } catch { /* already gone */ }
    el.replaceChildren();
    if (live) onGone();
  };
  try {
    gl = new maplibregl.Map({ container: el, style: STYLE, center: lngLat(at), zoom: ZOOM, pitch, bearing: northUp ? 0 : facing ?? 0, attributionControl: false });
    gl.addControl(new maplibregl.AttributionControl({ compact: true, customAttribution: OFM_CREDIT }), "top-left");
    await new Promise((ok, no) => {
      setTimeout(() => no(new Error("slow")), READY_MS);
      gl.on("load", ok);
      gl.on("error", (e) => { if (!e?.sourceId && !e?.tile) no(new Error("style")); }); // one missing tile is fine
      gl.getCanvas().addEventListener("webglcontextlost", () => { no(new Error("lost")); if (live) remove(); });
    });
    if (!el.isConnected) { remove(); return null; }
    const names = gl.getStyle().layers.find((l) => l.type === "symbol")?.id; // street names stay on top
    gl.addSource("b-areas", { type: "geojson", data: areasJson(areas) });
    gl.addLayer({ id: "b-areas", type: "fill", source: "b-areas", paint: { "fill-color": "#F4C3BC", "fill-opacity": 0.75 } }, names);
    gl.addSource("b-route", { type: "geojson", data: feature("LineString", line.map(lngLat)) });
    gl.addLayer({ id: "b-route", type: "line", source: "b-route", layout: { "line-cap": "round", "line-join": "round" }, paint: { "line-color": "#2F6BFF", "line-width": 9 } }, names);
    const mark = (className, html) => Object.assign(document.createElement("div"), { className, innerHTML: html });
    new maplibregl.Marker({ element: mark("dest-pin", "<i></i>") }).setLngLat(lngLat(to)).addTo(gl);
    const me = new maplibregl.Marker({ element: mark("me-dot navme", ARROW), rotationAlignment: "map", pitchAlignment: "viewport", rotation: facing ?? gl.getBearing() }).setLngLat(lngLat(at)).addTo(gl);
    for (const name of ["dragstart", "zoomstart", "rotatestart", "pitchstart"]) gl.on(name, (e) => { if (e.originalEvent) onFree(); });

    let last = { at, facing, shot: { bearing: facing, out: 0 } }, on = true, timer = 0, close = true, out = 0;
    // She is a little under the middle, so more of the way ahead shows. MapLibre turns the short way round.
    const look = () => {
      timer = 0;
      if (gone) return;
      const h = el.clientHeight;
      me.setLngLat(lngLat(last.at));
      me.setRotation(last.facing ?? last.shot.bearing ?? gl.getBearing()); // no compass: the way the map faces, as on iPhone, not north
      if (!on) return;
      gl.easeTo({ center: lngLat(last.at), bearing: last.shot.bearing ?? gl.getBearing(), pitch, ...(close || out !== last.shot.out ? { zoom: ZOOM - last.shot.out } : {}), padding: { top: Math.round(h * 0.4), bottom: Math.round(Math.min(220, h * 0.3)), left: 0, right: 0 }, duration: TURN_MS * 2, easing: (t) => t });
      close = false; out = last.shot.out;
    };
    live = true;
    el.classList.add("on");
    return {
      follow(nextAt, shot, nextFacing, follow, again = false) {
        last = { at: nextAt, facing: nextFacing ?? last.facing, shot };
        on = follow; close = close || again;
        timer ||= setTimeout(look, again ? 0 : TURN_MS); // the compass reports many times a second
      },
      setAreas(next) { gl.getSource("b-areas")?.setData(areasJson(next)); },
      remove() { live = false; clearTimeout(timer); remove(); },
    };
  } catch { remove(); return null; }
}
