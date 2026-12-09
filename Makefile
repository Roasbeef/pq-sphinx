# Gates for this repository. docs/execution.md says when to run which.

.PHONY: check fmt-check vet test race fuzz bench sizes vectors doc-check lean lean-vectors goose proverif proverif-step3 tamarin

# The full gate. Run before calling any change done.
check: fmt-check vet race doc-check

# Lake's dependency checkouts under .lake (Perennial, for make goose) hold Go
# and Markdown files that are not this repository's, so the gates skip them.
GOFILES = find . -name '*.go' -not -path '*/.lake/*'

fmt-check:
	@test -z "$$($(GOFILES) | xargs gofmt -l)" || \
		($(GOFILES) | xargs gofmt -l && echo "gofmt needed" && exit 1)

vet:
	go vet ./...

test:
	go test ./...

# The race run and the coverage run are separate commands. Together, every
# coverage counter becomes an atomic that the race detector instruments, and
# the lattice arithmetic in kem then runs past the test timeout.
race:
	go test -race -count=1 ./...
	go test -count=1 -cover ./...

# A short fuzz run of the packet processor and of the frame parser.
fuzz:
	go test -run xxx -fuzz FuzzProcess -fuzztime 30s .
	go test -run xxx -fuzz FuzzFrame -fuzztime 30s .

# Time the KEM operations and the packet build and peel for every scheme.
# docs/wiki/implementation/benchmarks.md says how the recorded run was made.
bench:
	go test -run xxx -bench . -count 5 ./...

# Print the packet size tables quoted in the spec and the wiki.
sizes:
	@go run ./cmd/onionsize

# Rewrite testdata/vectors.json. Only after an intended wire format change.
vectors:
	go test -run TestVectors -update .

# Check that relative links in the docs resolve.
doc-check:
	@bash scripts/doc_check.sh

# Build the Lean model, check its proofs, and run it against the test vectors.
# Fails if the extracted vector data is stale. Needs elan; not part of check.
lean:
	@go run ./docs/formal/lean/gen | diff -q - docs/formal/lean/PqSphinxVectors/Data.lean >/dev/null \
		|| (echo "docs/formal/lean/PqSphinxVectors/Data.lean is stale: run make lean-vectors" && exit 1)
	cd docs/formal/lean && lake build

# Rewrite the Lean model's vector data from testdata/vectors.json.
lean-vectors:
	go run ./docs/formal/lean/gen > docs/formal/lean/PqSphinxVectors/Data.lean

# Check that the Goose translation of the root package is current, then build
# the Go-level proofs against Perennial and the Lean model, including their
# axiom audit. Needs Go and elan; not part of check or lean. The first build
# compiles Perennial from source (docs/formal/goose/README.md).
goose:
	@bash docs/formal/goose/gen.sh
	cd docs/formal/goose && lake build

# Run every variant of the ProVerif model and compare the results with the
# expected files. Needs ProVerif; not part of check. Takes about two minutes.
proverif:
	@bash docs/formal/proverif/run.sh

# Runs the step 3 unlinkability games, 77 ProVerif jobs. Takes about nine
# minutes, so it is not part of check or of proverif.
proverif-step3:
	@bash docs/formal/proverif/run-step3.sh

# Proves the lemmas of the Tamarin tagging model, as specified and broken.
tamarin:
	@bash docs/formal/tamarin/run.sh
