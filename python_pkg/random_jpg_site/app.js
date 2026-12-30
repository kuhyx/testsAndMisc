import { COLORS, DEFAULTS, choices, fill, problem } from "./image.js";

const KEY = "settings";
const NUMBERS = ["count", "size", "block", "quality"];
const byId = (id) => document.getElementById(id);

let colors = [];

const random = (n) => crypto.getRandomValues(new Uint32Array(1))[0] % n;

const settings = () => ({
  ...Object.fromEntries(NUMBERS.map((id) => [id, byId(id).valueAsNumber])),
  colors: [...colors],
});

const save = () => localStorage.setItem(KEY, JSON.stringify(settings()));

function drawColors() {
  byId("colors").replaceChildren(
    ...colors.map((color, index) => {
      const item = document.createElement("span");
      const dot = document.createElement("i");
      dot.className = "dot";
      dot.style.setProperty("--tone", color);
      const menu = document.createElement("select");
      menu.append(
        ...choices(color).map(([name, code]) => new Option(name, code)),
      );
      menu.value = color;
      menu.ariaLabel = `Colour ${index + 1}`;
      menu.addEventListener("change", () => {
        colors[index] = menu.value;
        dot.style.setProperty("--tone", menu.value);
        save();
      });
      const remove = document.createElement("button");
      remove.type = "button";
      remove.className = "icon-btn";
      remove.textContent = "×";
      remove.ariaLabel = `Remove colour ${index + 1}`;
      remove.addEventListener("click", () => {
        colors.splice(index, 1);
        drawColors();
        save();
      });
      item.append(dot, menu, remove);
      return item;
    }),
  );
}

function apply(values) {
  for (const id of NUMBERS) byId(id).value = values[id];
  colors = [...values.colors];
  drawColors();
}

async function makeJpeg(options) {
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = options.size;
  const context = canvas.getContext("2d");
  const image = context.createImageData(options.size, options.size);
  fill(image.data, options, random);
  context.putImageData(image, 0, 0);
  return new Promise((resolve) =>
    canvas.toBlob(resolve, "image/jpeg", options.quality / 100),
  );
}

function figure(blob, name) {
  const url = URL.createObjectURL(blob);
  const image = document.createElement("img");
  image.src = url;
  image.alt = name;
  const link = document.createElement("a");
  link.className = "btn";
  link.href = url;
  link.download = name;
  link.textContent = `Download ${name} (${(blob.size / 1024).toFixed(0)} KB)`;
  const box = document.createElement("figure");
  box.append(image, link);
  return box;
}

async function generate() {
  const options = settings();
  const message = problem(options);
  byId("message").textContent = message;
  if (message) return;
  byId("generate").disabled = true;
  const results = byId("results");
  for (const link of results.querySelectorAll("a"))
    URL.revokeObjectURL(link.href);
  results.replaceChildren();
  for (let i = 1; i <= options.count; i += 1) {
    byId("message").textContent = `Making image ${i} of ${options.count}…`;
    await new Promise((resolve) => setTimeout(resolve));
    const blob = await makeJpeg(options);
    results.append(figure(blob, `bloated_image_${i}.jpeg`));
  }
  byId("message").textContent = "";
  byId("generate").disabled = false;
}

apply(JSON.parse(localStorage.getItem(KEY) ?? "null") ?? DEFAULTS);
for (const id of NUMBERS) byId(id).addEventListener("change", save);
byId("add").addEventListener("click", () => {
  const codes = Object.values(COLORS);
  colors.push(codes[random(codes.length)]);
  drawColors();
  save();
});
byId("defaults").addEventListener("click", () => {
  apply(DEFAULTS);
  localStorage.removeItem(KEY);
});
byId("form").addEventListener("submit", (event) => {
  event.preventDefault();
  generate();
});
generate();
