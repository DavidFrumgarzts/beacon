// Hands a text (the family link) to this device's share sheet, so she picks the app it goes with. Beacon sends
// no text messages. With no share sheet (most computers) the text is copied instead.
// Returns "shared", "copied", "closed" (she closed the sheet) or "failed" (show her the text to copy by hand).
export async function shareText(text) {
  if (navigator.share) {
    try { await navigator.share({ text }); return "shared"; } catch (e) { if (e?.name === "AbortError") return "closed"; }
  }
  try { await navigator.clipboard.writeText(text); return "copied"; } catch { return "failed"; }
}
