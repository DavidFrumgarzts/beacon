# features/contacts/
- `ContactsScreen.kt`: "People", opened from Home's bar: her name, the link, the people, the last alert, and a menu that pauses the automatic alerts. There is no way to turn the link off in this app. Also `BackTitle`, the back arrow beside a screen's title.
- `ContactsEditor.kt`: the people (a tap shows the number and Remove), "Choose from contacts", and the form that opens with "Add person". `PersonCard` is the card setup shows.
- `FamilyLink.kt`: "Share your link" (People) and "Copy the link" (setup). `FamilyLinkText.kt`: pure logic, the message and the one true line about what the link shows. Tested in `FamilyLinkTextTest`.
