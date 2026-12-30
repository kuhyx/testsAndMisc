// The rules and the pixel fill of random_jpg/generate_jpeg.py.
export const MAX_IMAGE_SIZE = 1000;
export const MAX_IMAGES = 20;
export const COLORS = {
  Red: "#ff3333",
  Orange: "#ff5733",
  Yellow: "#f3ff33",
  Green: "#33ff57",
  Cyan: "#33fff6",
  Blue: "#3357ff",
  Purple: "#8a33ff",
  Pink: "#ff33f6",
  Brown: "#8b5a2b",
  White: "#ffffff",
  Grey: "#808080",
  Black: "#000000",
};
export const DEFAULTS = {
  count: 1,
  size: 1000,
  block: 4,
  quality: 100,
  colors: ["#ff5733", "#33ff57", "#3357ff", "#f3ff33", "#ff33f6", "#33fff6"],
};

// The menu for one colour. One saved before the menu keeps its own code.
export const choices = (color) =>
  Object.values(COLORS).includes(color)
    ? Object.entries(COLORS)
    : [[color, color], ...Object.entries(COLORS)];

export function problem({ count, size, block, quality, colors }) {
  const whole = (value, low, high) =>
    Number.isInteger(value) && value >= low && value <= high;
  if (!whole(count, 1, MAX_IMAGES))
    return `Number of images must be 1 to ${MAX_IMAGES}.`;
  if (!whole(size, 1, MAX_IMAGE_SIZE) || !whole(block, 1, size) || size % block)
    return `Size must be ${MAX_IMAGE_SIZE} pixels or less and divisible by the block size.`;
  if (!whole(quality, 0, 100)) return "Quality must be 0 to 100.";
  if (!colors.length) return "Pick at least one colour.";
  return "";
}

// Fill RGBA pixel data with block x block squares of random colours.
export function fill(data, { size, block, colors }, random) {
  const rgb = colors.map((color) =>
    [1, 3, 5].map((at) => parseInt(color.slice(at, at + 2), 16)),
  );
  for (let y = 0; y < size; y += block) {
    for (let x = 0; x < size; x += block) {
      const color = rgb[random(rgb.length)];
      for (let dy = 0; dy < block; dy += 1) {
        for (let dx = 0; dx < block; dx += 1) {
          data.set([...color, 255], ((y + dy) * size + x + dx) * 4);
        }
      }
    }
  }
}
