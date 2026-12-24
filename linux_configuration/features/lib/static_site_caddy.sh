#!/bin/bash
# Shared site-block body for the loopback static-site Caddies.
#
# Sourced by website_build.sh and kcd2_serve.sh, which each wrap this in their
# own global options and site address. One copy, because both serve a
# prerendered dist/ that must pass AgentReady (~/src/utils/agent_ready) and the
# two blocks drifting apart is how one of them grew an SPA catch-all.
#
# Check end to end with tests/e2e_agent_ready_caddy.sh website|dice.

# `serve` guard: refuse before docker sees the bind-mount source. A missing
# dist/ is not an error to compose -- docker creates it as an empty root-owned
# directory inside the repo and the site 404s while "running".
static_site_require_dist() {
	[[ -f "$1/index.html" ]] || die "No build at $1 — run setup first."
}

# Prints the directives that go inside the ":<port> { ... }" block.
static_site_caddy_body() {
	cat <<'EOF'
	root * /srv
	# Only for a file the build left unpacked: see "precompressed" below.
	encode gzip
	# AgentReady FIND-04: advertise the AI catalog in an HTTP header as well
	# as in the page head.
	header Link "</.well-known/ai-catalog.json>; rel=\"ai-catalog\"; type=\"application/ai-catalog+json\""
	# Exact types the agent spec asks for. Go's defaults are text/xml and
	# application/json, and a .md would otherwise be guessed per platform.
	# The "file" matcher limits each to files that exist, so a missing
	# /x.md 404s as the HTML 404 page rather than as markdown.
	@md {
		path *.md
		file
	}
	header @md Content-Type "text/markdown; charset=utf-8"
	@txt {
		path /robots.txt /llms.txt
		file
	}
	header @txt Content-Type "text/plain; charset=utf-8"
	@sitemap {
		path /sitemap.xml
		file
	}
	header @sitemap Content-Type "application/xml"
	@catalog {
		path /.well-known/ai-catalog.json
		file
	}
	header @catalog Content-Type "application/ai-catalog+json"
	# Caching. With no Cache-Control a browser guesses a lifetime from
	# Last-Modified and can show the old page for hours after a deploy.
	# Astro puts every bundled file in /_astro/ with a content hash in its
	# name, so those never change and can be kept for a year. Everything
	# else (HTML, robots.txt, the PDF, ...) is "no-cache": the browser keeps
	# it but asks again each time, and file_server answers 304 off the ETag.
	@hashed {
		path /_astro/*
		file
	}
	header @hashed Cache-Control "public, max-age=31536000, immutable"
	@unhashed not path /_astro/*
	header @unhashed Cache-Control "no-cache"
	# {path}/index.html is the load-bearing middle term: every route is
	# prerendered to dist/<route>/index.html (blog posts, /how-it-works/),
	# and try_files does NOT resolve a directory to its index on its own.
	# Without it those pages 404 instead of serving their own HTML.
	#
	# There is deliberately no /index.html catch-all after it: that SPA
	# fallback answered every unknown path, robots.txt typo or probe with
	# "200 text/html", which agents read as a soft 404.
	try_files {path} {path}/index.html
	# The build writes a Brotli copy next to each text file: a page then fits
	# in the 14 KB a server may send before it must wait for the browser.
	file_server {
		precompressed br gzip
	}
	# The prerendered 404 page, keeping the 404 status.
	# Its own root: an error below /apps/ arrives with that handler's root set.
	# "encode" does not reach in here, so without the packed copy it goes out raw.
	handle_errors 404 {
		root * /srv
		rewrite * /404.html
		file_server {
			precompressed br gzip
		}
	}
EOF
}

# The policy header of the browser apps, from the one place that defines it.
site_apps_policy() {
	local utils="${HOME}/src/utils"
	[[ -f "$utils/site_app/headers.py" ]] || die "No $utils/site_app/headers.py: the apps policy lives there."
	PYTHONPATH="$utils" python3 -c 'from site_app.headers import CSP; print(CSP)'
}

# Prints the directives for the repos' browser versions, /apps/<name>/, put
# there by ~/src/utils/site_app/publish.py. /apps/ itself is a page of the
# website. Dot names (.lock, .new-*, .old-*) are publish.py's own: not served.
site_apps_caddy() {
	local policy
	# errexit does not reach into $(...): without this a missing policy ships as "".
	policy="$(site_apps_policy)" || return 1
	cat <<EOF
	@app_noslash path_regexp slug ^/apps/([a-z0-9-]+)\$
	redir @app_noslash /apps/{re.slug.1}/ 308
	@apps path_regexp ^/apps/(catalog\.json\$|[a-z0-9-]+/)
	handle @apps {
		root * /srv-apps
		header Content-Security-Policy "${policy}"
		header X-Content-Type-Options nosniff
		header Referrer-Policy no-referrer
		file_server {
			precompressed br gzip
			hide .*
		}
	}
EOF
}
