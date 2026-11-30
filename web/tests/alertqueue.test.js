import { expect, it } from "vitest";
import { countFor, drain, nextAlert } from "../js/alertqueue.js";

const q = (id, kind) => ({ id, kind });

it("an automatic alert never goes before an SOS", () => {
  const queue = [q(1, "danger"), q(2, "late"), q(3, "sos")];
  expect(nextAlert(queue, new Set()).id).toBe(3);
  expect(nextAlert(queue, new Set([3])).id).toBe(1);
  expect(nextAlert(queue, new Set([1, 2, 3]))).toBeNull();
});
it("what she sent herself keeps its order: an older \"I'm OK\" never lands after a newer SOS", () => {
  expect(nextAlert([q(1, "still"), q(2, "ok"), q(3, "sos")], new Set()).id).toBe(2);
});
it("an SOS added while another alert is being sent goes next, and each is tried once", async () => {
  const queue = [q(1, "danger"), q(2, "still")], order = [];
  await drain(() => queue, async (item) => { order.push(item.id); if (item.id === 1) queue.push(q(3, "sos")); });
  expect(order).toEqual([1, 3, 2]); // none was taken off the queue (all failed), and it still ends
});
it("reads this alert's own result, not the newest one", () => {
  const log = [{ id: "b", count: 2 }, { id: "a", count: 0 }];
  expect(countFor(log, "a")).toBe(0);
  expect(countFor(log, "b")).toBe(2);
  expect(countFor([{ count: 3 }], "a")).toBe(0);
});
