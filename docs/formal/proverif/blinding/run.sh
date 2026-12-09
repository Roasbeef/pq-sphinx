#!/usr/bin/env bash
#
# Runs the route blinding models, as specified and broken, and compares each
# run's results with the file of the same name in expected/. With --update
# it rewrites those files instead; read the diff before committing it, since
# the expected files are the claims.
#
# For a trace model the result kept is each RESULT line. For an
# equivalence the result kept is ProVerif's RESULT line and, when
# ProVerif found one, the line saying a trace was found. "cannot be proved"
# with a trace is an attack; without one it says nothing either way.
#
# ProVerif is taken from $PROVERIF, then from the opam switch pq-formal, then
# from the path.

set -u

update=0
if [ "${1:-}" = "--update" ]; then
	update=1
fi

cd "$(dirname "$0")"

# Each run is a name, a model, a KEM library from the directory above and
# a protocol library from this one.
runs=(
	"blind-spec-implicit blind kem-implicit spec"
	"blind-spec-explicit blind kem-explicit spec"
	"blind-broken-deleg-pub blind kem-implicit broken-deleg-pub"
	"blind-broken-deleg-ct blind kem-implicit broken-deleg-ct"
	"blind-broken-erd-ct blind kem-implicit broken-erd-ct"
	"recipient-spec-implicit recipient kem-implicit spec"
	"recipient-spec-explicit recipient kem-explicit spec"
	"recipient-leaky recipient kem-leaky spec"
	"equiv-spec-implicit equiv kem-implicit spec"
	"equiv-spec-explicit equiv kem-explicit spec"
	"equiv-broken-deleg-pub equiv kem-implicit broken-deleg-pub"
	"equiv-broken-deleg-ct equiv kem-implicit broken-deleg-ct"
	"equiv-broken-erd-ct equiv kem-implicit broken-erd-ct"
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

# A run that has not finished in this many seconds is reported as a
# failure.
limit=1200

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

# At most this many runs go at once.
jobs_max=4

for r in "${runs[@]}"; do
	set -- $r
	while [ "$(jobs -rp | wc -l)" -ge "$jobs_max" ]; do
		sleep 1
	done
	(
		perl -e 'alarm shift; exec @ARGV' "$limit" \
			"${pv[@]}" -lib prims.pvl -lib "../$3.pvl" -lib "$4.pvl" \
			-lib hop.pvl "$2.pv" >"$out/$1.log" 2>&1
		echo $? >"$out/$1.status"
		if [ "$2" = equiv ]; then
			grep -E '^RESULT|^A trace has been found' "$out/$1.log"
		else
			grep '^RESULT' "$out/$1.log"
		fi >"$out/$1.txt"
	) &
done
wait

status=0
for r in "${runs[@]}"; do
	set -- $r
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
		echo "ok   $1 ($(grep -c '^RESULT' "$out/$1.txt") results)"
	else
		echo "FAIL $1: results differ from expected/$1.txt"
		status=1
	fi
done

exit $status
