import { counts, grade, nextCard } from "./srs.js";

const PROGRESS = "progress";
const FILTER = "filter";
const byId = (id) => document.getElementById(id);
const load = (key, fallback) =>
  JSON.parse(localStorage.getItem(key) ?? "null") ?? fallback;

let cards = [];
let progress = load(PROGRESS, {});
let card = null;
let worker = null;

const selected = () =>
  cards.filter(
    (entry) =>
      (byId("family").value === "all" ||
        entry.family === byId("family").value) &&
      (byId("rare").checked || entry.tier !== "rare"),
  );

/** One icon-and-number count; its word is in the tip. */
function count(icon, word, number) {
  const node = document.createElement("span");
  node.textContent = `${icon} ${number}`;
  node.ariaLabel = `${number} ${word.toLowerCase()}`;
  node.dataset.tip = word;
  node.tabIndex = 0;
  return node;
}

function show() {
  const now = Date.now();
  const deck = selected();
  card = nextCard(deck, progress, now);
  const total = counts(deck, progress, now);
  byId("counts").replaceChildren(
    count("⏰", "Due", total.due),
    " · ",
    count("✨", "New", total.fresh),
    " · ",
    count("✅", "Learned", total.learned),
  );
  stopWorker();
  byId("card").hidden = !card;
  byId("done").hidden = Boolean(card);
  if (!card) return;
  byId("front").innerHTML = card.front;
  byId("back").innerHTML = card.back;
  byId("code").value = card.example;
  byId("output").textContent = "";
  for (const id of ["back", "grades", "try"]) byId(id).hidden = true;
  byId("reveal").hidden = false;
}

function reveal() {
  byId("reveal").hidden = true;
  byId("back").hidden = false;
  byId("grades").hidden = false;
  byId("try").hidden = !card.example;
}

function stopWorker() {
  worker?.terminate();
  worker = null;
}

function run() {
  stopWorker();
  const output = byId("output");
  output.textContent = "⏳ Running";
  worker = new Worker("worker.js");
  const timer = setTimeout(() => {
    stopWorker();
    output.textContent = "⏱ Timeout: 2 s";
  }, 2000);
  worker.onmessage = ({ data }) => {
    clearTimeout(timer);
    stopWorker();
    const same = data.ok && data.value === card.expected;
    output.textContent = `→ ${data.value}${same ? "  ✓ Match" : ""}`;
  };
  worker.postMessage(byId("code").value);
}

function answer(name) {
  progress[card.id] = grade(progress[card.id], name, Date.now());
  localStorage.setItem(PROGRESS, JSON.stringify(progress));
  show();
  window.scrollTo(0, 0);
}

function changeFilter() {
  const filter = { family: byId("family").value, rare: byId("rare").checked };
  localStorage.setItem(FILTER, JSON.stringify(filter));
  show();
}

const filter = load(FILTER, { family: "all", rare: true });
byId("family").value = filter.family;
byId("rare").checked = filter.rare;
byId("family").addEventListener("change", changeFilter);
byId("rare").addEventListener("change", changeFilter);
byId("reveal").addEventListener("click", reveal);
byId("run").addEventListener("click", run);
for (const button of byId("grades").querySelectorAll("button"))
  button.addEventListener("click", () => answer(button.dataset.grade));
byId("reset").addEventListener("click", () => {
  const known = Object.keys(progress).length;
  if (!confirm(`🗑 Forget: ${known} 🃏?`)) return;
  progress = {};
  localStorage.removeItem(PROGRESS);
  show();
});

cards = await (await fetch("cards.json")).json();
show();
