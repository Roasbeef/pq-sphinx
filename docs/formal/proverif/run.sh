#!/usr/bin/env bash
#
# Runs every variant of the ProVerif model and compares the results with the
# files in expected/. With --update it rewrites those files instead; read the
# diff before committing it, since the expected files are the claims.
#
# ProVerif is taken from $PROVERIF, then from the opam switch pq-formal, then
# from the path.

set -u

update=0
if [ "${1:-}" = "--update" ]; then
	update=1
fi

cd "$(dirname "$0")"

# Each variant is a name, a KEM library and a protocol library.
variants=(
	"spec-implicit kem-implicit spec"
	"spec-explicit kem-explicit spec"
	"broken-mac-no-ad kem-implicit broken-mac-no-ad"
	"broken-mac-no-ri kem-implicit broken-mac-no-ri"
	"broken-no-replay kem-implicit broken-no-replay"
	"broken-failure-key kem-implicit broken-failure-key"
)

if [ -n "${PROVERIF:-}" ]; then
	pv=($PROVERIF)
elif opam switch list --short 2>/dev/null | grep -qx pq-formal; then
	pv=(opam exec --switch pq-formal -- proverif)
elif command -v proverif >/dev/null; then
	pv=(proverif)
else
	echo "proverif not found; see docs/execution.md section 7" >&2
	exit 2
fi

# A variant takes about thirty seconds. One that has not finished in ten
# minutes has diverged, and is reported as a failure.
limit=600

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

# The variants are independent, so they run side by side.
for v in "${variants[@]}"; do
	set -- $v
	(
		perl -e 'alarm shift; exec @ARGV' "$limit" \
			"${pv[@]}" -lib prims.pvl -lib "$2.pvl" -lib "$3.pvl" sphinx.pv \
			>"$out/$1.log" 2>&1
		echo $? >"$out/$1.status"
		grep '^RESULT' "$out/$1.log" >"$out/$1.txt"
	) &
done
wait

status=0
for v in "${variants[@]}"; do
	set -- $v
	if [ "$(cat "$out/$1.status")" != 0 ] || [ ! -s "$out/$1.txt" ]; then
		echo "FAIL $1: proverif did not finish"
		grep -i -m 3 error "$out/$1.log"
		status=1
		continue
	fi
	if [ "$update" = 1 ]; then
		cp "$out/$1.txt" "expected/$1.txt"
		echo "wrote expected/$1.txt"
		continue
	fi
	if diff -u "expected/$1.txt" "$out/$1.txt"; then
		echo "ok   $1 ($(grep -c . "$out/$1.txt") results)"
	else
		echo "FAIL $1: results differ from expected/$1.txt"
		status=1
	fi
done

exit $status
