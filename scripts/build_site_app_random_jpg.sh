#!/bin/bash
# Build the browser version for https://kuhy.duckdns.org/apps/random-jpg/.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
src=python_pkg/random_jpg_site
out=build/site/random-jpg
rm -rf "$out"
mkdir -p "$out"
cp python_pkg/site_base/*.{css,js} "$src"/{index.html,style.css,app.js,image.js} "$out/"
