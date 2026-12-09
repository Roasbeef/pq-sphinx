#!/usr/bin/env bash
# Regenerates the checked-in Goose translation of the root package, or checks
# that it is current. Usage, from anywhere:
#
#	docs/formal/goose/gen.sh           # fail if the snapshot is stale
#	docs/formal/goose/gen.sh -update   # rewrite the snapshot
#
# Goose is built from the Perennial checkout that Lake fetched for this
# project, so the translator is the one at the pinned commit. The
# configuration next to the snapshot (pq_sphinx.toml) says which declarations
# get bodies. The translation is written to a temporary directory and compared
# with PqGoose/Code; nothing else in the repository is written.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
rel=PqGoose/Code/github_com/roasbeef
update=0
[ "${1:-}" = "-update" ] && update=1

cd "$here"
# Fetch the dependencies named in lake-manifest.json, if not done yet.
lake env true >/dev/null 2>&1
per="$here/.lake/packages/perennial"
bin="$here/.lake/goose-bin"
(cd "$per" && go build -o "$bin/goose" ./goose/cmd/goose)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/$rel"
cp "$here/$rel/pq_sphinx.toml" "$tmp/$rel/"
(cd "$repo" && "$bin/goose" -out "$tmp/PqGoose/Code" -configdir "$tmp/PqGoose/Code" \
	-lean-root github.com/roasbeef/pq-sphinx=PqGoose -dir . .)

if [ $update = 1 ]; then
	cp "$tmp/$rel/pq_sphinx.lean" "$here/$rel/pq_sphinx.lean"
	echo "wrote $rel/pq_sphinx.lean"
elif ! diff -q "$tmp/$rel/pq_sphinx.lean" "$here/$rel/pq_sphinx.lean" >/dev/null 2>&1; then
	echo "$rel/pq_sphinx.lean is stale against the Go source: run docs/formal/goose/gen.sh -update" >&2
	diff -u "$here/$rel/pq_sphinx.lean" "$tmp/$rel/pq_sphinx.lean" | head -40 >&2 || true
	exit 1
fi
