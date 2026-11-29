# Features/Booking

"Check your hotel" (Figma page "iPhone · Booking & trip"). Port of web/live/js/bookingscreen.js and bookingflow.js.

- `BookingScreen.swift`: paste a booking confirmation or try the sample, the "Checking your booking" list, then the result. Opened from Home, and as the trip step in setup ("Traveling somewhere new?", with Skip).
- `BookingResultView.swift`: the hotel and dates (with where the AI ran), the nearest hospital and the drive, the area check, the police and ambulance numbers for where she is.
- `HotelCard.swift`: the one card on Home's sheet that opens it.

A real booking is read only by Apple's on-device model (never the cloud); without it, a plain reading (`Logic/Booking.swift`). The sample may use the cloud. Map search and drive times: Apple MapKit (`Services/BookingCheck.swift`). The checked booking is saved on the phone only (UserDefaults `beacon.booking`); the sample is never saved.
