import assert from "node:assert/strict";
import { test } from "node:test";
import { DAY, counts, grade, nextCard } from "./srs.js";

const cards = [{ id: "a" }, { id: "b" }, { id: "c" }];

test("grading moves the due date", () => {
  assert.deepEqual(grade(undefined, "good", 0), { days: 1, due: DAY });
  assert.deepEqual(grade({ days: 2 }, "good", 0), { days: 4, due: 4 * DAY });
  assert.equal(grade(undefined, "easy", 0).days, 4);
  assert.equal(grade({ days: 8 }, "again", 5).days, 0);
});

test("due cards come first, then new, then missed", () => {
  const progress = { b: { days: 1, due: 10 } };
  assert.equal(nextCard(cards, progress, 20).id, "b");
  assert.equal(nextCard(cards, progress, 5).id, "a");
  const all = {
    a: { days: 0, due: 100 },
    b: { days: 1, due: 200 },
    c: { days: 1, due: 200 },
  };
  assert.equal(nextCard(cards, all, 0).id, "a");
  all.a = { days: 1, due: 200 };
  assert.equal(nextCard(cards, all, 0), null);
  assert.deepEqual(counts(cards, progress, 20), {
    due: 1,
    fresh: 2,
    learned: 0,
  });
});
