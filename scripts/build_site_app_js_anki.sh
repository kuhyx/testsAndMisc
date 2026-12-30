#!/bin/bash
# Build the browser version for https://kuhy.duckdns.org/apps/js-cards/:
# static files plus the cards and the Anki deck made from the js_anki data.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
src=python_pkg/js_anki_site
out=build/site/js-cards
rm -rf "$out"
mkdir -p "$out"
cp python_pkg/site_base/*.{css,js} "$src"/{index.html,style.css,app.js,srs.js,worker.js} "$out/"
spec=$(grep '^genanki==' meta/requirements.txt)
uv run --no-project --python 3.14 --with "$spec" \
	python -m python_pkg.js_anki_site.build_data "$out"
