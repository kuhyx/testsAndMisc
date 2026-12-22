// Run one query on a fresh schema of an embedded PostgreSQL (PGlite).

const raw = new Proxy({}, { get: () => (value) => value, has: () => true });

/** MySQL-flavoured drill schema to PostgreSQL, as sql_drills does it. */
export const toPostgres = (schema) =>
  schema.replaceAll("`", '"').replace(/\bDATETIME\b/gi, "TIMESTAMP");

export async function runQuery(db, schema, sql) {
  await db.exec("ROLLBACK; DROP SCHEMA public CASCADE; CREATE SCHEMA public;");
  await db.exec("RESET ALL; SET search_path TO public;");
  await db.exec(toPostgres(schema));
  const results = await db.exec(sql, { rowMode: "array", parsers: raw });
  const last = results.filter((r) => r.fields.length).pop();
  if (!last) return { columns: [], rows: [] };
  return {
    columns: last.fields.map((f) => f.name),
    rows: last.rows.map((row) =>
      row.map((cell) => {
        if (cell === null) return "NULL";
        if (typeof cell === "boolean") return cell ? "t" : "f";
        return String(cell);
      }),
    ),
  };
}
