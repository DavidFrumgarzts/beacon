# Features/Family/
Family (Figma page "iPhone · Family & alerts"), opened from the "Family can ask how you are" row on Home's sheet.
- `FamilyScreen.swift`: send trusted people their family link (on the web family page they ask "How is she?" and turn on alerts), pause answers, and the answers and alerts that went out. The work is in `Services/FamilyAnswering.swift` and `Services/FamilyAlerts.swift`.
- Debug builds: `-demoFamily YES` shows made-up answers and alerts.
