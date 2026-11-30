# docs/demo

**On iPhone, use `lapa-walk-iphone.gpx`** (attach it to an Xcode scheme). It follows real streets: Av. Gomes Freire, then Av. Mem de Sá, for about 526 m. It stays at least 90 m from the red zone on Rua dos Inválidos. `lapa-walk-iphone.csv` has the same points, and an iPhone test checks them. **Don't use the older walk on iPhone.** On the real map, it goes through the red zone.

For Android's drawn map, use this older walk in Lapa: from the bar, around the red zone on Rua dos Inválidos, along Av. Mem de Sá to the police station. About 860 m, 73 points.

- `lapa-walk.gpx`: load it in the Android emulator (Extended controls > Location > Routes > Import GPX).
- `lapa-walk.csv`: the same points as `lat,lng`.
- `play-route.sh`: plays the walk into a running Android emulator from the terminal (`./docs/demo/play-route.sh`, or `./docs/demo/play-route.sh 0.5` for a point every half second).

The points are the drawn Lapa map's grid turned into coordinates, so the green dot follows the streets on the illustrated map. `shared/fixtures/demo-incident.json` is an incident on this same walk.
