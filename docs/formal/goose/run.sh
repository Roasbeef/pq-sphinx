#!/usr/bin/env bash
# Replays the Goose and Perennial spike. Usage:
#
#	docs/formal/goose/run.sh <perennial-dir>
#
# <perennial-dir> is a checkout of github.com/mit-pdos/perennial at PIN, or a
# path where one should be cloned. The script builds Goose there, translates
# this repository's package under pq_sphinx.toml into <perennial-dir>/PqGoose,
# copies in the Lean model and the proofs, registers them as two libraries in
# that checkout's lakefile.toml, builds them, and prints the axioms. It writes
# nothing in this repository. The first build compiles about 2,200 Perennial
# and Iris modules from source.
set -euo pipefail

PIN=61b3c582c99d3912f7c03587e813dab141ee12b7

if [ $# -ne 1 ]; then
	echo "usage: $0 <perennial-dir>" >&2
	exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
per=$1

if [ ! -d "$per/.git" ]; then
	git clone https://github.com/mit-pdos/perennial.git "$per"
fi
git -C "$per" fetch --quiet origin "$PIN" 2>/dev/null || true
git -C "$per" checkout --quiet --detach "$PIN"
per=$(cd "$per" && pwd)

# Goose, built from the pinned checkout.
(cd "$per" && go build -o "$per/.goose-bin/goose" ./goose/cmd/goose)

# The translation. Only the declarations pq_sphinx.toml lists get bodies.
code="$per/PqGoose/Code"
mkdir -p "$code/github_com/roasbeef"
cp "$here/pq_sphinx.toml" "$code/github_com/roasbeef/pq_sphinx.toml"
(cd "$repo" && "$per/.goose-bin/goose" -out "$code" -configdir "$code" \
	-lean-root github.com/roasbeef/pq-sphinx=PqGoose -dir . .)

# The model and the proofs.
rm -rf "$per/PqSphinx"
cp -R "$repo/docs/formal/lean/PqSphinx" "$repo/docs/formal/lean/PqSphinx.lean" "$per/"
cp "$here"/PqGoose/*.lean "$per/PqGoose/"
cp "$here/Axioms.lean" "$per/PqGooseAxioms.lean"
if ! grep -q 'name = "PqGoose"' "$per/lakefile.toml"; then
	cat >>"$per/lakefile.toml" <<'TOML'

[[lean_lib]]
name = "PqSphinx"

[[lean_lib]]
name = "PqGoose"
TOML
fi

cd "$per"
lake build PqGoose.ReadBigSize
lake env lean PqGooseAxioms.lean
