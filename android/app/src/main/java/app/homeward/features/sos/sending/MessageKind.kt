package app.homeward.features.sos.sending

// What a step of the SOS is for. All of them are saved for the family page; only Alert and Ended are also push alerts.
@kotlinx.serialization.Serializable
enum class MessageKind { Alert, Update, BatteryLow, Ended }
