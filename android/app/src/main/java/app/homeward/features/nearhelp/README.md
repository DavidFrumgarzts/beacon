# features/nearhelp/
Keeps "Help near you" honest when she is far (over 100 km) from the city of the saved pack. No AI.
- `NearHelp.kt`: pure logic. Is she far from the pack, the box searched around her, the words on the police and ambulance buttons, and the pack as it holds where she is. `packForSos` is the stricter version for an SOS: the right country's numbers (112 if unknown), and English phrases outside the pack's country. Tested in `NearHelpTest`.
- `EmergencyNumbers.kt`: pure logic. Police and ambulance numbers by country code (the website's table, `web/js/emergency.js`).
- `NearbyPlacesStore.kt`: real places around her from OpenStreetMap (`osmplaces/`), searched once online and kept on the phone; and the country of the phone's mobile network.
