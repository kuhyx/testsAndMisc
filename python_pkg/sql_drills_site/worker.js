// The database lives in this worker so a runaway query can be terminated.
import { PGlite } from "./pglite/index.js";
import { runQuery } from "./engine.js";

const ready = PGlite.create();
ready.then(
  () => postMessage({ type: "ready" }),
  (error) => postMessage({ type: "broken", error: String(error) }),
);

onmessage = async ({ data }) => {
  try {
    const out = await runQuery(await ready, data.schema, data.sql);
    postMessage({ type: "result", ...out });
  } catch (error) {
    postMessage({ type: "result", error: error.message });
  }
};
