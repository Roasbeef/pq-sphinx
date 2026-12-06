#!/usr/bin/env bash
#
# Runs the step 3 models: the eight unlinkability games against every
# protocol and KEM variant, the model with two honest hops, and sphinx.pv
# with a KEM that does not bind its ciphertext. Compares each run's results
# with the file of the same name in expected/step3/. With --update it
# rewrites those files instead; read the diff before committing it, since
# the expected files are the claims.
#
# For an equivalence the result kept is ProVerif's RESULT line and, when
# ProVerif found one, the line saying a trace was found. "cannot be proved"
# with a trace is an attack; without one it says nothing either way.
#
# ProVerif is taken from $PROVERIF, then from the opam switch pq-formal, then
# from the path. At most three runs go at once.

set -u

update=0
if [ "${1:-}" = "--update" ]; then
	update=1
fi

cd "$(dirname "$0")"

games="lu21 lu22 lu31 lu32 lu33 ti21 ti31 ti32"

# An equivalence run is a game, a KEM library and a protocol library. A
# trace run is a model, the primitives, a KEM library and a protocol
# library.
runs=()
for g in $games; do
	runs+=(
		"eq $g implicit equiv-spec"
		"eq $g explicit equiv-spec"
		"eq $g malleable equiv-spec"
		"eq $g leaky equiv-spec"
		"eq $g implicit equiv-broken-zero-pad"
		"eq $g implicit equiv-broken-mac-no-ri"
		"eq $g implicit equiv-broken-mac-no-ad"
		"eq $g malleable equiv-broken-mac-no-ct"
		"eq $g implicit equiv-broken-no-replay"
	)
done
runs+=(
	"tr two-honest implicit spec"
	"tr two-honest explicit spec"
	"tr two-honest implicit broken-mac-no-ri"
	"tr sphinx malleable spec"
	"tr sphinx malleable broken-mac-no-ct"
)

if [ -n "${PROVERIF:-}" ]; then
	pv="$PROVERIF"
elif opam switch list --short 2>/dev/null | grep -qx pq-formal; then
	pv="opam exec --switch pq-formal -- proverif"
elif command -v proverif >/dev/null; then
	pv="proverif"
else
	echo "proverif not found; see docs/execution.md section 7" >&2
	exit 2
fi

# The slowest run took under four minutes. One that has not finished in
# ten has diverged, and is reported as a failure.
limit=600

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

one() {
	kind=$1 model=$2 kem=$3 proto=$4
	name="$model-$proto-$kem"
	if [ "$kind" = eq ]; then
		libs="-lib equiv-prims.pvl -lib kem-$kem.pvl -lib $proto.pvl"
		libs="$libs -lib equiv-hop.pvl"
	else
		libs="-lib prims.pvl -lib kem-$kem.pvl -lib $proto.pvl"
	fi
	# shellcheck disable=SC2086
	perl -e 'alarm shift; exec @ARGV' "$limit" $pv $libs "$model.pv" \
		>"$out/$name.log" 2>&1
	echo $? >"$out/$name.status"
	grep -e '^RESULT' -e '^A trace has been found' "$out/$name.log" \
		>"$out/$name.txt"
}
export -f one
export out limit pv

printf '%s\n' "${runs[@]}" | xargs -P 3 -L 1 bash -c 'one "$@"' _

status=0
for r in "${runs[@]}"; do
	set -- $r
	name="$2-$4-$3"
	if [ "$(cat "$out/$name.status")" != 0 ] ||
		! grep -q '^RESULT' "$out/$name.txt"; then
		echo "FAIL $name: proverif did not finish"
		grep -i -m 3 error "$out/$name.log"
		status=1
		continue
	fi
	if [ "$update" = 1 ]; then
		cp "$out/$name.txt" "expected/step3/$name.txt"
		continue
	fi
	if diff -u "expected/step3/$name.txt" "$out/$name.txt"; then
		echo "ok   $name"
	else
		echo "FAIL $name: results differ from expected/step3/$name.txt"
		status=1
	fi
done
if [ "$update" = 1 ]; then
	echo "wrote ${#runs[@]} files in expected/step3/"
fi

exit $status
