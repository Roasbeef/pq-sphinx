#!/usr/bin/env bash
# Regenerates the checked-in Goose translations under PqGoose/Code, or checks
# that they are current. Usage, from anywhere:
#
#	docs/formal/goose/gen.sh           # fail if the snapshot is stale
#	docs/formal/goose/gen.sh -update   # rewrite the snapshots
#
# Goose is built from the Perennial checkout that Lake fetched for this
# project, so the translator is the one at the pinned commit. The
# configuration next to each snapshot (for instance pq_sphinx.toml) says which
# declarations get bodies. The translations are written to a temporary
# directory and compared with PqGoose/Code; nothing else in the repository is
# written.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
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
# The root package, and the three packages Process calls into that Perennial
# does not translate. Each has its configuration next to its snapshot.
pkgs=". ./kem crypto/hmac golang.org/x/crypto/chacha20"
snaps="github_com/roasbeef/pq_sphinx github_com/roasbeef/pq_sphinx/kem crypto/hmac
	golang_org/x/crypto/chacha20"
for f in $snaps; do
	mkdir -p "$tmp/PqGoose/Code/$(dirname "$f")"
	cp "$here/PqGoose/Code/$f.toml" "$tmp/PqGoose/Code/$f.toml"
done
# purego selects chacha20's portable Go code, which is what the snapshot
# names; the root package has no build tags.
(cd "$repo" && "$bin/goose" -out "$tmp/PqGoose/Code" -configdir "$tmp/PqGoose/Code" \
	-lean-root github.com/roasbeef/pq-sphinx=PqGoose -lean-root crypto/hmac=PqGoose \
	-lean-root golang.org/x/crypto/chacha20=PqGoose -tags purego -dir . $pkgs)

stale=0
for f in $snaps; do
	if [ $update = 1 ]; then
		cp "$tmp/PqGoose/Code/$f.lean" "$here/PqGoose/Code/$f.lean"
		echo "wrote PqGoose/Code/$f.lean"
	elif ! diff -q "$tmp/PqGoose/Code/$f.lean" "$here/PqGoose/Code/$f.lean" >/dev/null 2>&1; then
		echo "PqGoose/Code/$f.lean is stale against the Go source: run docs/formal/goose/gen.sh -update" >&2
		diff -u "$here/PqGoose/Code/$f.lean" "$tmp/PqGoose/Code/$f.lean" | head -40 >&2 || true
		stale=1
	fi
done
exit $stale
