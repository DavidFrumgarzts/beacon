// The one piece that shows a description when she taps for it.
import { expect, it } from "vitest";
import { isOpen, toggleDetails, withDetails } from "../js/details.js";

it("starts closed, and says what it is about", () => {
  const html = withDetails({ id: "d-scan", about: "Scan", row: "<button>Scan</button>", details: "<p>Check a photo</p>" });
  expect(html).toContain('type="button" aria-expanded="false" aria-controls="d-scan" aria-label="About Scan"');
  expect(html).toContain('id="d-scan" hidden><p>Check a photo</p>');
});
it("never puts the row's own button inside the info button", () => {
  const html = withDetails({ id: "d", about: "Scan", row: "<button>Scan</button>", details: "x" });
  expect(html.match(/<button.*?<\/button>/g).every((b) => b.match(/<button/g).length === 1)).toBe(true);
});
it("makes the whole row one button when tapping it does nothing else, with the description outside it", () => {
  const html = withDetails({ id: "d", about: "hospitals", row: "<span>3 hospitals</span>", details: '<a href="#">Source</a>', tapRow: true, open: true });
  expect(html.match(/<button/g)).toHaveLength(1);
  expect(html).toContain('aria-expanded="true"');
  expect(html.indexOf("3 hospitals")).toBeLessThan(html.indexOf("</button>"));
  expect(html.indexOf("<a ")).toBeGreaterThan(html.indexOf("</button>"));
  expect(html).not.toContain(" hidden");
});
it("has no info button when there is no description", () => {
  expect(withDetails({ id: "d", about: "Scan", row: "<p>Scan</p>", details: "" })).toBe("<p>Scan</p>");
});
it("escapes the name", () => {
  expect(withDetails({ id: "d", about: '"><img>', row: "", details: "x" })).toContain('aria-label="About &quot;&gt;&lt;img&gt;"');
});
it("opens and closes, and a screen drawn again keeps what is open", () => {
  const text = { hidden: true }, attrs = { "aria-controls": "d" };
  const page = { getElementById: (id) => (id === "d" ? text : null) };
  const button = { getAttribute: (k) => attrs[k], setAttribute: (k, v) => { attrs[k] = v; } };
  toggleDetails(button, page);
  expect([text.hidden, attrs["aria-expanded"], isOpen("d", page)]).toEqual([false, "true", true]);
  toggleDetails(button, page);
  expect([text.hidden, attrs["aria-expanded"], isOpen("d", page)]).toEqual([true, "false", false]);
  expect(isOpen("missing", page)).toBe(false);
});
