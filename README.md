# Rumbo

Navegación giro a giro para iPhone y CarPlay, en español. Buscas un lugar, escoges entre las rutas que da Apple y te
guía con voz, con un mapa real dibujado con el aire de los mapas de los videojuegos.

*Turn-by-turn navigation for iPhone and CarPlay, in Spanish: search, up to three routes, spoken directions and
rerouting, on a real map with the look of a video game's.*

## Qué hace

- Busca lugares y direcciones, y lo que haya cerca: gasolina, comida, talleres, bancos, tiendas, salud, hoteles.
- Muestra hasta tres rutas con su tiempo, su distancia y si tienen peajes.
- Guía con flecha, distancia, nombre de la calle y voz. La música baja mientras habla y vuelve sola.
- Si te sales de la ruta, busca otra.
- Guarda Casa, Trabajo y marcas tuyas en el teléfono. No hay cuentas, anuncios ni servidor propio.
- En CarPlay, el mapa ocupa la pantalla y todo lo demás va en las tarjetas y los botones de Apple. Sirve con perilla.

## Cómo está hecho

| Carpeta | Qué hay |
|---|---|
| `Packages/RumboKit` | Las reglas del viaje, sin nada de Apple adentro: leer las indicaciones, saber por dónde va el carro, cuándo hablar, cuándo buscar otra ruta. Sus pruebas corren en Linux. |
| `App` | El mapa, las pantallas del iPhone y la del carro. |
| `App/Looks/Open` | La apariencia: los dos estilos del mapa, las letras y los sonidos. |
| `scripts/style`, `scripts/look` | Los programas que hacen los estilos, el ícono y los sonidos. |
| `scripts/simulator` | Fotos de la app en un iPhone y en un carro simulados, sin abrir ventanas. |

El proyecto se genera con [XcodeGen](https://github.com/yonaskolb/XcodeGen): `xcodegen generate`. En CarPlay, un iPhone de
verdad necesita que Apple apruebe el permiso de navegación para la cuenta que firma; el simulador no lo pide.

## Créditos

- Rumbo salió de leer [Horizon para iOS](https://github.com/peterdsp/horizon-ios), de Petros Dhespollari (licencia MIT), y
  varias reglas del viaje vienen de ahí. Esa app sigue las de
  [Horizon Maps para Android](https://github.com/benbishop028-arch/Horizon-Maps), de Ben Bishop (GPL-3.0).
- Mapa: [MapLibre Native](https://github.com/maplibre/maplibre-native), [OpenFreeMap](https://openfreemap.org),
  [OpenMapTiles](https://openmaptiles.org) y los datos de [OpenStreetMap](https://www.openstreetmap.org/copyright).
- Búsqueda y rutas: MapKit, de Apple.
- Letras: [Barlow](https://github.com/jpt/barlow), de Jeremy Tribby (licencia OFL).
- La forma de conectar y tocar el CarPlay simulado la encontró [baguette](https://github.com/tddworks/baguette) (Apache-2.0).

Licencia MIT, en [LICENSE](LICENSE).
