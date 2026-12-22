// Proves every drill is solvable in the page. Needs a build first:
//   bash scripts/build_site_app_sql_drills.sh && node --test python_pkg/sql_drills_site/
// The solutions below are test-only and are not part of the build.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { PGlite } from "@electric-sql/pglite";

import { runQuery } from "./engine.js";
import { canon, gradePrediction, gradeQuery } from "./grade.js";

const out = new URL("../../build/site/sql-drills/", import.meta.url);
const drills = JSON.parse(readFileSync(new URL("drills.json", out), "utf8"));

const SOLUTIONS = {
  "01_pivot_sum": `SELECT region,
    ${[1, 2, 3, 4].map((q) => `COALESCE(SUM(amount) FILTER (WHERE quarter='Q${q}'),0)`).join(", ")}
    FROM shop_sales GROUP BY region ORDER BY region`,
  "02_pivot_max": `SELECT person,
    ${["email", "phone", "city"].map((a) => `MAX(val) FILTER (WHERE attr='${a}')`).join(", ")}
    FROM person_attrs GROUP BY person ORDER BY person`,
  "03_month_bucket": `SELECT to_char(order_date,'YYYY-MM') m, COUNT(*),
    COUNT(*) FILTER (WHERE status='shipped'),
    COUNT(*) FILTER (WHERE status='cancelled'),
    COALESCE(SUM(total) FILTER (WHERE status='shipped'),0)
    FROM orders GROUP BY 1 ORDER BY 1`,
  "04_date_format": `SELECT id, to_char(starts_at,'FMDay, DD FMMonth YYYY HH24:MI'),
    to_char(starts_at,'HH12:MI AM') FROM events ORDER BY id`,
  "05_str_to_date": `SELECT id, to_char(t,'YYYY-MM-DD') FROM (
    SELECT id, to_timestamp(signup_text,'MM/DD/YYYY HH24:MI')::timestamp t
    FROM signups) s WHERE t >= '2022-03-01' ORDER BY t`,
  "06_number_traps": `SELECT team, ROUND(AVG(wins),2), ROUND(AVG(games),4),
    CAST(100.0*SUM(wins)/SUM(games) AS DECIMAL(5,1))
    FROM team_results GROUP BY team ORDER BY team`,
  "07_number_format": `SELECT customer, to_char(SUM(amount),'FM999,999,990.00'),
    to_char(AVG(amount),'FM999,999,990') FROM invoices
    GROUP BY customer ORDER BY SUM(amount) DESC`,
  "08_anti_join": `SELECT c.name, COALESCE(c.phone,'n/a') FROM customers c
    LEFT JOIN orders o ON o.customer_id=c.id AND o.status<>'cancelled'
    WHERE o.id IS NULL ORDER BY c.name`,
  "09_group_having": `SELECT team, COUNT(*), SUM(hours) FROM tickets
    WHERE priority<>'low' GROUP BY team HAVING COUNT(*)>=3 AND SUM(hours)>=10
    ORDER BY SUM(hours) DESC, team`,
  "10_window_topn": `SELECT dept, name, salary, r FROM (SELECT *, DENSE_RANK()
    OVER (PARTITION BY dept ORDER BY salary DESC) r FROM employees) s
    WHERE r<=2 ORDER BY dept, r, name`,
  "11_lag_gap": `SELECT user_name, p, login_on, login_on-p FROM (SELECT *,
    LAG(login_on) OVER (PARTITION BY user_name ORDER BY login_on) p FROM logins) s
    WHERE login_on-p>=7 ORDER BY user_name, login_on`,
  "12_concat_percent": `SELECT poll_id, option_name || ': ' ||
    ROUND(COALESCE(100.0*votes/NULLIF(SUM(votes) OVER (PARTITION BY poll_id),0),0),1) || '%'
    FROM poll_votes ORDER BY poll_id, votes DESC, option_name`,
};

test("numbers, booleans and NULL compare by value", () => {
  assert.equal(canon("0.50"), "0.5");
  assert.equal(canon("-0.0"), "0");
  assert.equal(canon("1.2e3"), "1200");
  assert.equal(canon("007"), "7");
  assert.equal(canon("12345678901234567890.10"), "12345678901234567890.1");
  assert.equal(canon("null"), "NULL");
  assert.equal(canon("t"), "1");
  assert.equal(canon("t", false), "t");
});

test("every write drill has a passing PostgreSQL answer", async () => {
  const db = await PGlite.create();
  for (const drill of drills.filter((d) => d.kind === "write")) {
    const { rows } = await runQuery(db, drill.schema, SOLUTIONS[drill.id]);
    assert.ok(gradeQuery(drill, rows).match, `${drill.id}: ${rows.join(" | ")}`);
  }
  await db.close();
});

test("every prediction drill accepts its own answer", () => {
  for (const drill of drills.filter((d) => d.kind === "predict")) {
    const answer = drill.errorCode === null ? drill.expected : [["error"]];
    assert.ok(gradePrediction(drill, answer).match, drill.id);
    assert.ok(!gradePrediction(drill, [["nope"]]).match, drill.id);
  }
});
