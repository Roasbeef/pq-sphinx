# Gates for this repository. docs/execution.md says when to run which.

.PHONY: check fmt-check vet test race fuzz sizes vectors doc-check

# The full gate. Run before calling any change done.
check: fmt-check vet race doc-check

fmt-check:
	@test -z "$$(gofmt -l .)" || (gofmt -l . && echo "gofmt needed" && exit 1)

vet:
	go vet ./...

test:
	go test ./...

race:
	go test -race -count=1 -cover ./...

# A short fuzz run of the packet processor and of the frame parser.
fuzz:
	go test -run xxx -fuzz FuzzProcess -fuzztime 30s .
	go test -run xxx -fuzz FuzzFrame -fuzztime 30s .

# Print the packet size tables quoted in the spec and the wiki.
sizes:
	@go run ./cmd/onionsize

# Rewrite testdata/vectors.json. Only after an intended wire format change.
vectors:
	go test -run TestVectors -update .

# Check that relative links in the docs resolve.
doc-check:
	@bash scripts/doc_check.sh
