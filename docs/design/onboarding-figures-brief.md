# Beacon onboarding figures: brief

What this is: a brief for drawing the four pictures on Beacon's new onboarding screens.
Who it is for: whoever makes the pictures (a person, or an image tool such as ChatGPT).
Layout they go into: Figma file "Beacon onboarding (new look)",
https://www.figma.com/design/LFD8uamroP6u8YUpLIkyQS (the pictures there now are placeholders drawn in code).

## 1. Goal

Four pictures that tell a first-time user, without reading, what Beacon does:
it gets a traveler home safely at night, works with no signal, lets family check on her, and sends an SOS with one hold.

Look and feel to match: the reference onboarding David picked (white screens, a centered headline,
one flat line-drawn picture of people in the middle, three dots, two pill buttons).
https://www.pinterest.com/pin/141300507050901920/
Use it for the STYLE only. Do not copy its characters, poses or scenes.

## 2. The four pictures

Every picture shows the same traveler, so the four read as one story.

The traveler: a young woman in her twenties, small amber backpack, blue top, dark trousers, sneakers.
Friendly and calm, never frightened. Same face, hair, clothes and proportions in all four.

| # | Screen headline | What the picture shows | Must be readable at a glance |
|---|---|---|---|
| 1 | Walk back the safe way | She walks along a lit street at night-time (a street lamp). A dotted blue route bends around a soft red block. | The route goes AROUND the red block, not through it. |
| 2 | Help that works with no signal | She stands looking at her phone. Beside her, a large phone shows a small map with a route to a red-cross hospital pin. A "no signal" mark above her. | No signal, but the help is already on the phone. |
| 3 | Your people can check on you | Her mother and father, at home, looking at a phone together. A speech bubble from the phone. | Family asking, from far away. The traveler is not in this picture. |
| 4 | One hold sends your SOS | She holds her phone up. A big round red SOS button with two soft rings around it. | One press, help is called. |

No text inside the pictures, except "SOS" on the button in picture 4. All other words are added in the app,
so they can be translated.

## 3. Style rules

- Flat color with a thin dark outline (#101A33, about 2 px at 320 px wide). No shading, no gradients, no glow, no 3D.
- Simple rounded shapes. Faces: a dot eye and a small smile. No detailed fingers.
- A single thin ground line under the feet (#E3DED4), at the same height in every picture.
- White or transparent background. No sky, no scenery behind, no frame around the picture.
- Lots of empty space; the picture should feel light, like the reference.
- People of different skin tones across the cast (the parents and the traveler need not match the placeholder).

Colors: use only these.

| Use | Color |
|---|---|
| Outline, trousers, shoes | #101A33 |
| Beacon blue (her top, the route, the phone accent) | #2F6BFF |
| Red (ONLY the area to avoid, the hospital cross, the SOS button) | #E5484D, soft red #F4C3BC, pale red #FDE4E4 |
| Amber (backpack, one parent's top) | #E0A10F |
| Green (the "you are here" dot, "saved" mark) | #22A06B |
| Skin tones | free, natural |
| Ground line | #E3DED4 |
| Light grey (the map on the phone) | #E9EBEE |

Red means danger or SOS in Beacon. Do not use red for clothes, decoration or anything else.

## 4. Size and files

- Each picture: 320 x 220 units (ratio 16:11), figures about 150 units tall, feet on a line 16 units above the bottom.
- Keep 8 units of empty margin on every side.
- Deliver each picture as SVG (preferred: the apps animate the parts) and as PNG at 960 x 660 with a transparent background.
- In the SVG, keep these as separate named groups so they can move on their own:
  `traveler`, `route`, `red-area`, `lamp`, `big-phone`, `no-signal`, `parents`, `bubble`, `sos-button`, `rings`, `ground`.
- File names: `onb-1-walk`, `onb-2-nosignal`, `onb-3-people`, `onb-4-sos`.

## 5. Movement (how the pictures are used)

Like the reference: when the user moves to the next screen, the words fade and the picture slides.
- The traveler walks in from the left on screen 1 and stays at the same place on screens 1, 2 and 4, so she seems to carry through.
- The route in picture 1 draws itself from her feet onward.
- The rings in picture 4 pulse slowly.
This is why the traveler must be the same size and stand at the same spot (centered about 90 units from the left) in pictures 1, 2 and 4.

## 6. What to avoid

- Scary scenes: no attackers, weapons, dark alleys, crying or injuries.
- Real brands, real maps, real phone models, police uniforms of a real country.
- Any text other than "SOS".
- Copying the reference's characters (the cyclists, the walkers, the person on the bench).
- Stock-looking 3D or "AI art" gloss: it must look hand-drawn and flat.

## 7. Ready-to-paste prompt (for an image tool)

Use this once per picture, replacing the SCENE line with one row from the table in section 2.

```
Draw one flat vector illustration for a mobile app onboarding screen.
Style: simple flat characters with a thin dark navy outline (#101A33), solid flat colors, no shading,
no gradients, no glow, no 3D, no texture. Rounded simple shapes, dot eyes and a small smile.
Transparent background, nothing behind the figures except one thin light ground line (#E3DED4).
Lots of empty space. Landscape format 16:11.
Palette only: navy #101A33, blue #2F6BFF, red #E5484D with soft red #F4C3BC, amber #E0A10F,
green #22A06B, light grey #E9EBEE, natural skin tones. Red is used ONLY for danger or the SOS button.
Main character (the same in every picture): a young woman traveler, blue top, dark trousers, sneakers,
small amber backpack, calm and friendly.
SCENE: <paste the "What the picture shows" text for this picture>
No words or letters in the image <for picture 4 add: except "SOS" in white on the red button>.
No logos, no real brands, nothing frightening.
```

After the first picture is right, attach it and add: "Same character, same style, same line weight and
same ground line height as the attached picture."

## 8. Done when

- The four pictures look like one set, and like the reference's style.
- Each can be understood in two seconds without its headline.
- Dropped into the Figma screens, nothing touches the headline above or the dots below.
- David has approved them in the Figma file.
