#!/usr/bin/env bash
#
# Proves every lemma of the Tamarin models, as specified and with each
# broken variant, and compares the outcome of each lemma with the file of
# the same name in expected/. With --update it rewrites those files
# instead; read the diff before committing it, since the expected files are
# the claims. Step counts are dropped from the comparison.
#
# Needs tamarin-prover 1.12.0 and maude on the path; see docs/execution.md,
# section 7.

set -u

update=0
if [ "${1:-}" = "--update" ]; then
	update=1
fi

cd "$(dirname "$0")"

# Each run is a name, a theory and the preprocessor flags it is run with.
runs=(
	"tagging-spec tagging.spthy"
	"tagging-mac-no-ri tagging.spthy -D=NORI"
)

if ! command -v tamarin-prover >/dev/null; then
	echo "tamarin-prover not found; see docs/execution.md section 7" >&2
	exit 2
fi

# A run that has not finished in ten minutes has diverged, and is reported
# as a failure.
limit=600

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

# The runs are independent, so they go side by side.
for r in "${runs[@]}"; do
	set -- $r
	name=$1
	shift
	(
		perl -e 'alarm shift; exec @ARGV' "$limit" \
			tamarin-prover --prove "$@" >"$out/$name.log" 2>&1
		echo $? >"$out/$name.status"
		sed -n '/summary of summaries/,$p' "$out/$name.log" |
			grep -E '\((all-traces|exists-trace)\):' |
			sed -E 's/^ +//; s/ \([0-9]+ steps\)$//' >"$out/$name.txt"
	) &
done
wait

status=0
for r in "${runs[@]}"; do
	set -- $r
	name=$1
	if [ "$(cat "$out/$name.status")" != 0 ] || [ ! -s "$out/$name.txt" ]; then
		echo "FAIL $name: tamarin-prover did not finish"
		grep -i -m 3 -e error -e warning "$out/$name.log"
		status=1
		continue
	fi
	if grep -q 'analysis incomplete' "$out/$name.txt"; then
		echo "FAIL $name: a lemma was left unproven"
		status=1
	fi
	if [ "$update" = 1 ]; then
		cp "$out/$name.txt" "expected/$name.txt"
		echo "wrote expected/$name.txt"
		continue
	fi
	if diff -u "expected/$name.txt" "$out/$name.txt"; then
		echo "ok   $name ($(grep -c . "$out/$name.txt") lemmas)"
	else
		echo "FAIL $name: results differ from expected/$name.txt"
		status=1
	fi
done

exit $status
