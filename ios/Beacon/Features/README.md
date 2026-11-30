# Features/
One folder per feature.
| Folder | Feature | Runs |
|---|---|---|
| `Onboarding/` | First launch: the story, welcome, contacts, permissions, get ready | UI |
| `LapaMap/` | The drawn map of Lapa used in the story | drawing |
| `Home/` | Map-first home: Apple Maps with zones and places, red-zone alert, the bottom sheet | UI + offline logic |
| `Ask/` | Ask Beacon chat, answered from the saved pack | hybrid AI, rules as fallback |
| `Sos/` | Write the SOS, open Messages, the active screen | hybrid AI + Messages + Firestore |
| `CheckIn/` | "I'm OK" text to family, location optional | Messages |
| `Booking/` | Check your hotel: paste a booking or try the sample; the nearest hospital and the drive, the area check, the numbers. Also the trip step in setup | on-device AI (cloud only for the sample), rules as fallback, MapKit |
| `City/` | Any city: areas to avoid and police-data red zones on Home's map, the area sheet, the safe walk around them | offline logic + on-device AI note |
| `AiInBeacon/` | "AI in Beacon": whether Apple's model runs here, the last 20 answers and where each ran, each feature's mode and why | no AI (reads the log) |
| `CityScams/` | Scams reported in the city you're in, and one scam's detail | cloud-only AI once a day, saved for offline |
| `Scan/` | "Is this legit?": a photo checked against the scams saved for the city (camera or photo library, shrunk to 1024 px) | hybrid AI with the image, rules as fallback |
