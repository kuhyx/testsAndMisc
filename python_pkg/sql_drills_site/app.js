import { gradePrediction, gradeQuery } from "./grade.js";

const TIMEOUT_MS = 10000;
const $ = (id) => document.getElementById(id);
const store = {
  get: (key) => localStorage.getItem(key) ?? "",
  set: (key, value) => localStorage.setItem(key, value),
};

let drills = [];
let current = 0;
let worker = null;
let ready = false;
let timer = 0;
let running = null;

const solved = () => new Set(JSON.parse(store.get("solved") || "[]"));

function el(tag, text, className) {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  if (className) node.className = className;
  return node;
}

function table(rows, columns = [], wrong = new Set()) {
  const node = el("table", undefined, "mono");
  if (columns.length) {
    const head = node.insertRow();
    for (const name of columns) head.append(el("th", name));
  }
  rows.forEach((row, r) => {
    const tr = node.insertRow();
    row.forEach((cell, c) => {
      tr.append(el("td", cell, wrong.has(`${r},${c}`) ? "wrong" : ""));
    });
  });
  return node;
}

function scrollable(node) {
  const box = el("div", undefined, "scroll");
  box.append(node);
  return box;
}

/** The task text: paragraphs, "- " lists and `code` spans, nothing else. */
function renderTask(text) {
  const spans = (node, line) =>
    line.split("`").forEach((part, i) => {
      node.append(i % 2 ? el("code", part) : part.replaceAll("**", ""));
    });
  const blocks = text.split(/\n\s*\n/).map((block) => {
    const isList = /^(-|\d+\.) /.test(block);
    const node = el(isList ? (block[0] === "-" ? "ul" : "ol") : "p");
    if (!isList) {
      spans(node, block.replaceAll("\n", " "));
      return node;
    }
    for (const item of block.split(/\n(?=(?:-|\d+\.) )/)) {
      const li = el("li");
      spans(li, item.replace(/^(-|\d+\.) /, "").replaceAll(/\n\s*/g, " "));
      node.append(li);
    }
    return node;
  });
  $("task").replaceChildren(...blocks);
}

/** Show a drill the visitor picked, and remember it. */
function choose(index) {
  store.set("current", drills[index].id);
  show(index);
}

function refreshList() {
  const done = solved();
  const label = (d) => `${done.has(d.id) ? "✓ " : ""}${d.title}`;
  $("progress").textContent = `${done.size} / ${drills.length} solved`;
  [...$("pick").options].forEach((option, i) => {
    option.textContent = `${i + 1}. ${label(drills[i])}`;
  });
  [...$("list").querySelectorAll("button")].forEach((button, i) => {
    button.textContent = label(drills[i]);
    button.setAttribute("aria-current", String(i === current));
  });
}

function show(index) {
  current = index;
  const drill = drills[index];
  $("pick").value = String(index);
  $("title").textContent = drill.title;
  renderTask(drill.task);
  $("schema").textContent = drill.schema.trim();
  const isWrite = drill.kind === "write";
  $("write").hidden = !isWrite;
  $("predict").hidden = isWrite;
  if (isWrite) {
    $("sample").replaceChildren(table(drill.expected.slice(0, 5)));
    $("sql").value = store.get(`draft:${drill.id}`);
  } else {
    $("query").textContent = drill.query.trim();
    $("guess").value = store.get(`draft:${drill.id}`);
  }
  $("result").replaceChildren();
  $("prev").disabled = index === 0;
  $("next").disabled = index === drills.length - 1;
  refreshList();
}

function verdict(drill, graded, columns, rows) {
  const out = $("result");
  if (graded.match) {
    const done = solved().add(drill.id);
    store.set("solved", JSON.stringify([...done]));
    refreshList();
  }
  const count = `expected ${drill.expected.length} rows, got ${rows.length}`;
  out.replaceChildren(
    el(
      "h3",
      graded.match ? `PASS (${rows.length} rows)` : `FAIL: ${count}`,
      graded.match ? "pass" : "fail",
    ),
  );
  const wrong = new Set(graded.cellDiff.map(([r, c]) => `${r},${c}`));
  if (rows.length) out.append(scrollable(table(rows, columns, wrong)));
  const lines = graded.cellDiff
    .slice(0, 8)
    .map(
      ([r, c, want, got]) =>
        `row ${r + 1}, cell ${c + 1}: expected ${want ?? "nothing"}, ` +
        `got ${got ?? "nothing"}`,
    );
  if (lines.length) out.append(el("pre", lines.join("\n")));
}

function failure(message) {
  $("result").replaceChildren(
    el("h3", "SQL error", "fail"),
    el("pre", message),
  );
}

function engineState(text) {
  $("engine").textContent = text;
  $("run").disabled = !ready || running !== null;
}

function startWorker() {
  ready = false;
  worker = new Worker("worker.js", { type: "module" });
  worker.onmessage = ({ data }) => {
    if (data.type === "ready") {
      ready = true;
      engineState("PostgreSQL ready. Ctrl+Enter runs.");
      return;
    }
    if (data.type === "broken") {
      engineState(`PostgreSQL did not start: ${data.error}`);
      return;
    }
    clearTimeout(timer);
    const drill = running;
    running = null;
    engineState("PostgreSQL ready. Ctrl+Enter runs.");
    // The visitor moved on while the query ran.
    if (drill !== drills[current]) return;
    if (data.error) failure(data.error);
    else {
      const graded = gradeQuery(drill, data.rows);
      verdict(drill, graded, data.columns, data.rows);
    }
  };
  engineState("Loading PostgreSQL…");
}

function run() {
  if (!ready || running !== null || !$("sql").value.trim()) return;
  running = drills[current];
  engineState("Running…");
  $("result").replaceChildren();
  worker.postMessage({ schema: running.schema, sql: $("sql").value });
  timer = setTimeout(() => {
    worker.terminate();
    running = null;
    failure(`Stopped after ${TIMEOUT_MS / 1000} seconds.`);
    startWorker();
  }, TIMEOUT_MS);
}

function check() {
  const drill = drills[current];
  const grid = $("guess")
    .value.split("\n")
    .map((row) => row.split(row.includes("\t") ? "\t" : ","));
  const graded = gradePrediction(drill, grid);
  const rows = grid.filter((row) => row.join("").trim());
  verdict(
    drill,
    graded,
    [],
    rows.map((row) => row.map((c) => c.trim())),
  );
  if (graded.match && drill.errorMessage) {
    $("result").append(el("pre", drill.errorMessage));
  }
}

for (const [id, act] of [
  ["sql", run],
  ["guess", check],
]) {
  $(id).addEventListener("input", () => {
    store.set(`draft:${drills[current].id}`, $(id).value);
  });
  $(id).addEventListener("keydown", (event) => {
    if (event.key === "Enter" && (event.ctrlKey || event.metaKey)) act();
  });
}
$("run").addEventListener("click", run);
$("check").addEventListener("click", check);
$("prev").addEventListener("click", () => choose(current - 1));
$("next").addEventListener("click", () => choose(current + 1));
$("pick").addEventListener("change", () => choose(Number($("pick").value)));

drills = await (await fetch("drills.json")).json();
drills.forEach((drill, i) => {
  $("pick").add(new Option(drill.title, String(i)));
  const button = el("button");
  button.type = "button";
  button.addEventListener("click", () => choose(i));
  const li = el("li");
  li.append(button);
  $("list").append(li);
});
const last = drills.findIndex((d) => d.id === store.get("current"));
show(Math.max(last, 0));
startWorker();
