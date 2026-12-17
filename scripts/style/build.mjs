// Writes the two map styles of the app: node scripts/style/build.mjs
// The map is OpenStreetMap through OpenFreeMap (OpenMapTiles schema). The app fills in the empty sources (routes, marks)
// and registers the pictures that the symbol layers name.
import { writeFileSync } from 'node:fs';

const PALETTE = {
  night: {
    ground: '#121833', area: '#161d3b', green: '#0a5358', wood: '#0d474f', sand: '#504c46', water: '#2a2c69', shore: '#363986',
    motorway: '#828296', main: '#777a8d', street: '#6c6e82', minor: '#626478', service: '#545a60', path: '#4a4d5c', rail: '#46557f',
    buildings: ['#304069', '#3b4d78', '#485a86'], text: '#e4e6f2', halo: '#0c1230', place: '#ffffff', light: 0.32,
    route: '#22e8cd', routeEdge: '#8bfff3', other: '#8f7bd0', otherEdge: '#3a2f6b',
  },
  day: {
    ground: '#b7bcc1', area: '#afb5bb', green: '#71a48f', wood: '#81a88f', sand: '#d3cbaf', water: '#4193ad', shore: '#549eb6',
    motorway: '#eceeee', main: '#e2e4e8', street: '#dadbe2', minor: '#d0d0da', service: '#c4c6ce', path: '#bebec8', rail: '#8d99ad',
    buildings: ['#96a6bd', '#a3b1c5', '#adbacc'], text: '#262c40', halo: '#eef0f2', place: '#131830', light: 0.3,
    route: '#12cdb3', routeEdge: '#0b5d55', other: '#8a76c9', otherEdge: '#efeafc',
  },
};

// Which picture each kind of place gets. Anything else is a small square.
const PLACES = [
  ['fuel', ['fuel']], ['food', ['restaurant', 'fast_food', 'cafe']], ['workshop', ['car', 'motorcycle']], ['bank', ['bank']],
  ['shop', ['grocery', 'shop']], ['health', ['hospital']], ['gym', ['sports_centre', 'gym', 'stadium']], ['hotel', ['lodging']],
  ['clothes', ['clothing_store']], ['photo', ['attraction', 'museum', 'monument', 'castle']], ['bus', ['bus']],
];
const KNOWN = PLACES.flatMap(([, classes]) => classes);

// Real metres, with a minimum that can be seen from far away.
const width = (metres, min) => ['interpolate', ['exponential', 2], ['zoom'], 11, min * 0.55, 14, Math.max(min, metres * 0.27), 20, metres * 17.3];
const isLine = ['==', ['geometry-type'], 'LineString'], isArea = ['==', ['geometry-type'], 'Polygon'];
const oneOf = (key, values) => ['in', ['get', key], ['literal', values]];
const name = ['coalesce', ['get', 'name:es'], ['get', 'name']];
const empty = { type: 'FeatureCollection', features: [] };

function style(mode) {
  const p = PALETTE[mode], font = ['RumboCondensada'];
  const tile = (id, layer, rest) => ({ id, source: 'map', 'source-layer': layer, ...rest });
  const area = (id, layer, filter, color, opacity = 1) =>
    tile(id, layer, { type: 'fill', filter, paint: { 'fill-color': color, ...(opacity < 1 && { 'fill-opacity': opacity }) } });
  const road = (id, classes, color, metres, min, minzoom, { cap = 'round', tunnel = false, paint = {} } = {}) =>
    tile(id, 'transportation', {
      type: 'line', minzoom, filter: ['all', isLine, oneOf('class', classes), [tunnel ? '==' : '!=', ['get', 'brunnel'], 'tunnel']],
      layout: { 'line-cap': cap, 'line-join': 'round' }, paint: { 'line-color': color, 'line-width': width(metres, min), ...paint },
    });
  const routeWidth = (a, b, c) => ['interpolate', ['exponential', 2], ['zoom'], 12, a, 15, b, 18, c];
  const route = (id, source, color, size, filter) =>
    ({ id, type: 'line', source, ...(filter && { filter }), layout: { 'line-cap': 'round', 'line-join': 'round' }, paint: { 'line-color': color, 'line-width': size } });
  const label = (id, classes, zooms, size, spacing) =>
    tile(id, 'place', {
      type: 'symbol', ...zooms, filter: oneOf('class', classes),
      layout: { 'text-field': name, 'text-transform': 'uppercase', 'text-font': font, 'text-size': size, 'text-letter-spacing': spacing },
      paint: { 'text-color': p.place, 'text-halo-color': p.halo, 'text-halo-width': 1.6 },
    });
  const height = (key, none) => ['interpolate', ['linear'], ['zoom'], 13.5, 0, 14.5, ['*', 0.8, ['coalesce', ['get', key], none]]];

  return {
    version: 8,
    name: `Rumbo ${mode}`,
    glyphs: '{glyphs}/{fontstack}/{range}.pbf', // the app puts the folder in place of {glyphs}
    sources: {
      map: { type: 'vector', url: 'https://tiles.openfreemap.org/planet' },
      others: { type: 'geojson', data: empty },
      route: { type: 'geojson', data: empty },
      marks: { type: 'geojson', data: empty },
    },
    light: { anchor: 'map', color: '#ffffff', intensity: p.light, position: [1.2, 215, 38] },
    layers: [
      { id: 'ground', type: 'background', paint: { 'background-color': p.ground } },
      area('area', 'landuse', oneOf('class', ['residential', 'suburb', 'neighbourhood']), p.area),
      area('green', 'landcover', oneOf('class', ['grass', 'farmland']), p.green),
      area('wood', 'landcover', oneOf('class', ['wood', 'wetland']), p.wood),
      area('park', 'park', isArea, p.green, 0.55),
      area('pitch', 'landuse', oneOf('class', ['pitch', 'stadium', 'cemetery', 'playground', 'track', 'theme_park', 'zoo']), p.green),
      area('sand', 'landcover', oneOf('class', ['sand', 'rock']), p.sand),
      area('water', 'water', ['!=', ['get', 'brunnel'], 'tunnel'], p.water),
      tile('shore', 'water', {
        type: 'line', filter: ['!=', ['get', 'brunnel'], 'tunnel'], layout: { 'line-join': 'round' },
        paint: { 'line-color': p.shore, 'line-width': ['interpolate', ['exponential', 2], ['zoom'], 13, 1, 18, 7], 'line-opacity': 0.8 },
      }),
      area('runway', 'aeroway', isArea, p.minor),
      area('plaza', 'transportation', isArea, p.service),
      road('tunnel', ['motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'minor'], p.service, 9, 1, 12, { tunnel: true, paint: { 'line-opacity': 0.5 } }),
      road('path', ['path'], p.path, 2.4, 0.6, 15),
      road('service', ['service', 'track', 'raceway'], p.service, 5, 0.8, 14),
      road('minor', ['minor', 'busway', 'bus_guideway'], p.minor, 8.5, 1.2, 12),
      road('tertiary', ['tertiary'], p.street, 11, 1.6, 11),
      road('secondary', ['secondary'], p.street, 13, 2, 10),
      road('primary', ['primary'], p.main, 15, 2.6, 8),
      road('trunk', ['trunk'], p.main, 17, 3, 6),
      road('motorway', ['motorway'], p.motorway, 19, 3.2, 5),
      road('rail', ['rail', 'transit'], p.rail, 3, 0.8, 12, { cap: 'butt' }),
      tile('buildings', 'building', {
        type: 'fill-extrusion', minzoom: 13.5, filter: ['!=', ['get', 'hide_3d'], true],
        paint: {
          'fill-extrusion-color': ['match', ['%', ['round', ['*', ['coalesce', ['get', 'render_height'], 5], 1.7]], 3], 0, p.buildings[0], 1, p.buildings[1], p.buildings[2]],
          'fill-extrusion-height': height('render_height', 5), 'fill-extrusion-base': height('render_min_height', 0),
          'fill-extrusion-opacity': 0.96, 'fill-extrusion-vertical-gradient': false,
        },
      }),
      route('others-edge', 'others', p.otherEdge, routeWidth(6, 9, 30)),
      route('others', 'others', p.other, routeWidth(4, 6.4, 24)),
      route('route-edge', 'route', p.routeEdge, routeWidth(6, 10, 42)),
      route('route', 'route', p.route, routeWidth(4.4, 7.6, 35)),
      tile('road-name', 'transportation_name', {
        type: 'symbol', minzoom: 13,
        layout: {
          'symbol-placement': 'line', 'text-field': ['coalesce', ['get', 'name:es'], ['get', 'name'], ['get', 'ref']], 'text-font': font,
          'text-size': ['interpolate', ['linear'], ['zoom'], 13, 11, 18, 17], 'text-letter-spacing': 0.03, 'symbol-spacing': 320,
          'text-rotation-alignment': 'map', 'text-pitch-alignment': 'viewport',
        },
        paint: { 'text-color': p.text, 'text-halo-color': p.halo, 'text-halo-width': 1.4 },
      }),
      label('area-name', ['suburb', 'neighbourhood', 'quarter', 'village', 'island'], { minzoom: 11, maxzoom: 16.4 }, ['interpolate', ['linear'], ['zoom'], 11, 12, 15, 20], 0.06),
      label('city-name', ['city', 'town', 'state', 'country'], { maxzoom: 12 }, 22, 0.08),
      tile('dots', 'poi', {
        type: 'symbol', minzoom: 14, filter: ['all', ['!', oneOf('class', KNOWN)], ['<', ['coalesce', ['get', 'rank'], 99], 40]],
        layout: { 'icon-image': 'dot', 'icon-size': 0.8, 'icon-padding': 26, 'symbol-sort-key': ['get', 'rank'] },
      }),
      tile('places', 'poi', {
        type: 'symbol', minzoom: 13.2, filter: ['all', oneOf('class', KNOWN), ['<=', ['coalesce', ['get', 'rank'], 99], 14]],
        layout: {
          'icon-image': ['match', ['get', 'class'], ...PLACES.flatMap(([picture, classes]) => [classes, picture]), 'dot'],
          'icon-size': 0.86, 'icon-anchor': 'bottom', 'icon-padding': 14, 'symbol-sort-key': ['get', 'rank'],
        },
      }),
      // What the app puts on the map: results, own marks, home, work and the destination.
      {
        id: 'marks', type: 'symbol', source: 'marks',
        layout: {
          'icon-image': ['get', 'picture'], 'icon-anchor': ['match', ['get', 'picture'], 'destination', 'center', 'bottom'],
          'icon-allow-overlap': true, 'icon-ignore-placement': true, 'symbol-sort-key': ['get', 'order'],
        },
      },
    ],
  };
}

for (const mode of ['night', 'day']) {
  const file = new URL(`../../App/Looks/Open/${mode}.json`, import.meta.url);
  writeFileSync(file, JSON.stringify(style(mode), null, 1) + '\n');
  console.log(file.pathname);
}
