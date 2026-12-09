#!/usr/bin/env bash
# Regenerates the checked-in Goose translations under PqGoose/Code and the
# struct instances proofgen writes for them under PqGoose/GeneratedProof, or
# checks that they are current. Usage, from anywhere:
#
#	docs/formal/goose/gen.sh           # fail if a snapshot is stale
#	docs/formal/goose/gen.sh -update   # rewrite the snapshots
#
# Goose and proofgen are built from the Perennial checkout that Lake fetched
# for this project, so the translator is the one at the pinned commit. The
# configuration next to each snapshot (for instance pq_sphinx.toml) says which
# declarations get bodies. The output is written to a temporary directory and
# compared with the tree; nothing else in the repository is written. The
# script also fails if a generated instance is a sorry.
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
(cd "$per" && go build -o "$bin/goose" ./goose/cmd/goose &&
	go build -o "$bin/proofgen" ./goose/cmd/proofgen)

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
# purego selects chacha20's portable Go code; the root package has no build
# tags. Both tools must load the packages the same way.
roots="-lean-root github.com/roasbeef/pq-sphinx=PqGoose -lean-root crypto/hmac=PqGoose
	-lean-root golang.org/x/crypto/chacha20=PqGoose"
(cd "$repo" && "$bin/goose" -out "$tmp/PqGoose/Code" -configdir "$tmp/PqGoose/Code" \
	$roots -tags purego -dir . $pkgs)
(cd "$repo" && "$bin/proofgen" -out "$tmp/PqGoose/GeneratedProof" \
	-configdir "$tmp/PqGoose/Code" $roots -tags purego -dir . $pkgs)

if grep -rn "sorry" "$tmp/PqGoose/GeneratedProof" >&2; then
	echo "proofgen left an instance as sorry: translate the type it names" >&2
	exit 1
fi

stale=0
for d in Code GeneratedProof; do
	for f in $snaps; do
		if [ $update = 1 ]; then
			mkdir -p "$here/PqGoose/$d/$(dirname "$f")"
			cp "$tmp/PqGoose/$d/$f.lean" "$here/PqGoose/$d/$f.lean"
			echo "wrote PqGoose/$d/$f.lean"
		elif ! diff -q "$tmp/PqGoose/$d/$f.lean" "$here/PqGoose/$d/$f.lean" >/dev/null 2>&1; then
			echo "PqGoose/$d/$f.lean is stale against the Go source: run docs/formal/goose/gen.sh -update" >&2
			diff -u "$here/PqGoose/$d/$f.lean" "$tmp/PqGoose/$d/$f.lean" | head -40 >&2 || true
			stale=1
		fi
	done
done
exit $stale
