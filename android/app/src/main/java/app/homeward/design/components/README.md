# design/components/
One UI piece per file.
- `PictureLook.kt`: the website's look for every box and button. `Modifier.pictureBox`: the 2 dp dark outline (with `step`, the solid 3 dp step underneath). `Modifier.picturePress`: the same for things she can press; it sinks 2 dp while pressed.
- `PrimaryButton.kt`: `PrimaryButton` (the one main action on a screen; blue, red only for SOS and the police call), `QuietButton` (the second choice, white), `LinkButton` (plain text) and `Chip` (a pill).
- `PictureField.kt`: the outlined white text field.
- `WhiteCard.kt`: the outlined white rounded card. `IconCircle.kt`: an icon on a soft colored tile.
- `WithDetails.kt`: the app's one way to show a description: it opens in place when she taps the row, or the info button beside a row that already does something. Never for warnings, errors, alert status, numbers or what is shared.
- `BlinkingRing.kt`: the yellow "go here" ring for a recommended place; its timing `Blink` is tested in `BlinkTest`.
