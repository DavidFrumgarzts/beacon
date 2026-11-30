# Features/Booking

"Check your hotel" (Figma page "iPhone · Booking & trip"). Port of web/live/js/bookingscreen.js and bookingflow.js.

- `BookingScreen.swift`: paste a booking confirmation or try the sample, the "Checking your booking" list, then the result. Opened from Home, and in setup's trip step ("Traveling somewhere new?", with Skip) from "Where are you staying?" (`Features/Onboarding/StayStep.swift`): for a pasted booking, or straight on the result of an address she typed there.
- `BookingResultView.swift`: the hotel and dates (with where the AI ran), the nearest hospital and the drive, the area check, the police and ambulance numbers for where she is.
  For a typed address (`typed`) the first card says "The address you typed", with no dates and no AI badge.
- `HotelCard.swift`: the one card on Home's sheet that opens it.

A real booking is read only by Apple's on-device model (never the cloud); without it, a plain reading (`Logic/Booking.swift`). The sample may use the cloud. Map search and drive times: Apple MapKit (`Services/BookingCheck.swift`); `BookingFlow.checkAddress` runs the same check on an address she types (no AI reads it). The checked booking is saved on the phone only (UserDefaults `beacon.booking`); the sample is never saved.
