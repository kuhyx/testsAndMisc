import assert from "node:assert/strict";
import { test } from "node:test";
import { DEFAULTS, fill, problem } from "./image.js";

test("the command-line rules apply", () => {
  assert.equal(problem(DEFAULTS), "");
  assert.match(problem({ ...DEFAULTS, size: 1001 }), /divisible/);
  assert.match(problem({ ...DEFAULTS, block: 3 }), /divisible/);
  assert.match(problem({ ...DEFAULTS, block: 0 }), /divisible/);
  assert.match(problem({ ...DEFAULTS, count: 0 }), /Number/);
  assert.match(problem({ ...DEFAULTS, quality: 101 }), /Quality/);
  assert.match(problem({ ...DEFAULTS, colors: [] }), /colour/);
});

test("pixels are filled in whole blocks", () => {
  const data = new Uint8ClampedArray(4 * 4 * 4);
  let next = 0;
  const options = { size: 4, block: 2, colors: ["#ff0000", "#0000ff"] };
  fill(data, options, (n) => next++ % n);
  const at = (x, y) => [...data.slice((y * 4 + x) * 4, (y * 4 + x) * 4 + 4)];
  assert.deepEqual(at(1, 1), [255, 0, 0, 255]);
  assert.deepEqual(at(2, 0), [0, 0, 255, 255]);
});
