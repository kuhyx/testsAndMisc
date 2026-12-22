// Port of sql_drills' _normalize.py and _lcnorm.py (value-wise judging).

const NUMBER = /^([+-]?)(\d+)(?:\.(\d+))?(?:[eE]([+-]?\d+))?$/;
const BOOLS = { true: "1", false: "0", t: "1", f: "0" };

/** Plain, trailing-zero-free decimal notation, exact for any length. */
function decimal([, sign, int, frac = "", exp = "0"]) {
  let digits = int + frac;
  let point = int.length + Number(exp);
  if (point < 0) {
    digits = "0".repeat(-point) + digits;
    point = 0;
  }
  digits = digits.padEnd(point, "0");
  const whole = digits.slice(0, point).replace(/^0+/, "") || "0";
  const rest = digits.slice(point).replace(/0+$/, "");
  const text = rest ? `${whole}.${rest}` : whole;
  return text !== "0" && sign === "-" ? `-${text}` : text;
}

export function canon(cell, postgres = true) {
  const text = cell.trimEnd();
  const low = text.toLowerCase();
  if (low === "null") return "NULL";
  if (Object.hasOwn(BOOLS, low) && (postgres || low.length > 1)) {
    return BOOLS[low];
  }
  const number = NUMBER.exec(text);
  return number ? decimal(number) : text;
}

export const line = (cells) => cells.join("\t").replaceAll("\t", " ").trimEnd();

function trim(cells = []) {
  const out = cells.map((c) => c.trimEnd());
  while (out.length && !out[out.length - 1]) out.pop();
  return out;
}

function surplus(left, right) {
  const spare = new Map();
  for (const row of right) {
    spare.set(line(row), (spare.get(line(row)) ?? 0) + 1);
  }
  return left.filter((row) => {
    const left_ = spare.get(line(row)) ?? 0;
    spare.set(line(row), left_ - 1);
    return left_ <= 0;
  });
}

export function compare(expected, actual) {
  const match =
    expected.length === actual.length &&
    expected.every((row, i) => line(row) === line(actual[i]));
  const cellDiff = [];
  if (!match) {
    for (let r = 0; r < Math.max(expected.length, actual.length); r++) {
      const want = trim(expected[r]);
      const got = trim(actual[r]);
      for (let c = 0; c < Math.max(want.length, got.length); c++) {
        if (want[c] !== got[c]) cellDiff.push([r, c, want[c], got[c]]);
      }
    }
  }
  return {
    match,
    cellDiff,
    extra: match ? [] : surplus(actual, expected),
    missing: match ? [] : surplus(expected, actual),
  };
}

/** A query run on PostgreSQL, judged value-wise in row order. */
export function gradeQuery(drill, rows) {
  const canonRows = (grid) => grid.map((row) => row.map((c) => canon(c)));
  return compare(canonRows(drill.expected), canonRows(rows));
}

/** A typed prediction, judged exactly (what MySQL prints). */
export function gradePrediction(drill, grid) {
  const rows = grid.map((row) => row.map((c) => c.trim()));
  while (rows.length && !rows[rows.length - 1].some(Boolean)) rows.pop();
  const typed = rows.flat().filter(Boolean);
  if (
    drill.errorCode !== null &&
    typed.length === 1 &&
    typed[0].toLowerCase() === "error"
  ) {
    return compare(drill.expected, [[`ERROR ${drill.errorCode}`]]);
  }
  return compare(drill.expected, rows);
}
