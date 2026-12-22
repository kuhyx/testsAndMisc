// Runs one card example the way runner.js does, away from the page.
self.onmessage = ({ data }) => {
  try {
    const result = new Function(data)();
    const value = result === undefined ? "undefined" : JSON.stringify(result);
    self.postMessage({ ok: true, value });
  } catch (error) {
    self.postMessage({ ok: false, value: String(error) });
  }
};
