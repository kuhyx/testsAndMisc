#!/bin/bash
# Build the browser version for https://kuhy.duckdns.org/apps/sql-drills/:
# static files, the drills of the pinned sql_drills package and PGlite.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
src=python_pkg/sql_drills_site
out=build/site/sql-drills
rm -rf "$out"
mkdir -p "$out/pglite"
[[ -d $src/node_modules ]] || (cd "$src" && npm ci)
cp python_pkg/site_base/*.{css,js} "$src"/{index.html,style.css,app.js,grade.js,engine.js,worker.js} "$out/"
pglite=$src/node_modules/@electric-sql/pglite
cp "$pglite"/dist/*.js "$pglite"/dist/{pglite.wasm,pglite.data,initdb.wasm} "$out/pglite/"
cp "$pglite"/LICENSE "$out/pglite/"
spec=$(grep '^sql_drills @' meta/requirements.txt)
uv run --no-project --python 3.14 --with "$spec" \
	python "$src/build_data.py" "$out/drills.json"
