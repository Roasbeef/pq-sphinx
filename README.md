# pq-sphinx

KEM Sphinx for Lightning: the BOLT 4 onion packet with the secp256k1 key
blinding swapped out for one KEM ciphertext per hop, so that onion routing
survives a quantum attacker.

This is a research implementation. The wire format is a draft, no suite has
been assigned, nothing about its security is proven, and the secp256k1, secp384k1 and
secp512k1 Diffie-Hellman code paths are not constant time. Don't route real payments
with it.

## Why

Sphinx as used in [BOLT 4](https://github.com/lightning/bolts/blob/master/04-onion-routing.md)
puts a single ephemeral public key in the packet, and each hop blinds that
key for the next. That trick is what keeps the packet at 1,366 bytes no
matter how long the route is, and it rests entirely on ECDH. An attacker
that records onions today and gets a quantum computer later recovers every
hop's shared secret, and with them the route and every payload.

ML-KEM has no blinding operation: there's no way to turn a ciphertext for
one key into a ciphertext for another. So following David Stainton's
[Post Quantum Sphinx](https://eprint.iacr.org/2023/1960), the sender
encapsulates to every hop instead. The first ciphertext sits in the packet
header, and each later one rides in the frame of the hop before it.

Everything else from BOLT 4 is kept on purpose: the layered ChaCha20
encryption of a fixed-size routing block, the HMAC chain, the filler, the
TLV payloads, the zero HMAC that marks the final hop, and the failure
message scheme. If you know BOLT 4, the only new thing to learn is where
the ciphertexts go. The background and the size analysis this builds on are
in [Post Quantum Lightning: Layer by Layer](https://delvingbitcoin.org/t/post-quantum-lightning-layer-by-layer/2479).

```text
onion_packet:  version (1) | kem_ciphertext (C) | routing_info (R) | hmac (32)
frame:         BigSize len | payload | next_hmac (32) | next_kem_ciphertext (C)
```

The final hop's frame has an all-zero `next_hmac` and no ciphertext.

## The KEM is a parameter

The packet code is written against a small interface, `kem.Scheme`, and
never names a scheme. The only scheme properties that reach the wire are
two sizes. Implemented today:

| Scheme | Public key | Ciphertext | Per hop |
|---|---:|---:|---:|
| ML-KEM-512 | 800 | 768 | 900 |
| ML-KEM-768 | 1,184 | 1,088 | 1,220 |
| ML-KEM-1024 | 1,568 | 1,568 | 1,700 |
| Kaiburr-1792 | 2,720 | 3,072 | 3,204 |
| Kaiburr-4608 | 6,944 | 7,296 | 7,428 |
| Kaiburr-6144 | 9,248 | 9,600 | 9,732 |
| DHKEM-secp256k1+ML-KEM-768 | 1,217 | 1,121 | 1,253 |
| DHKEM-secp384k1+ML-KEM-768 | 1,232 | 1,136 | 1,268 |
| DHKEM-secp384k1+ML-KEM-1024 | 1,616 | 1,616 | 1,748 |
| DHKEM-secp512k1+ML-KEM-768 | 1,248 | 1,152 | 1,284 |
| DHKEM-secp512k1+ML-KEM-1024 | 1,632 | 1,632 | 1,764 |
| DHKEM-P521+ML-KEM-768 | 1,251 | 1,155 | 1,287 |
| DHKEM-P521+ML-KEM-1024 | 1,635 | 1,635 | 1,767 |

The hybrids pair a classical Diffie-Hellman KEM with a lattice KEM through
a split-key PRF combiner, so the result holds as long as either half does.
The classical half is nearly free: adding
[secp384k1](https://github.com/Roasbeef/secp384k1) to ML-KEM-768 costs 48
bytes on a 1,220 byte hop, secp512k1 (the 512-bit curve of the
[finneycurves](https://github.com/roasbeef/finneycurves) family, also
experimental, [ADR-008](docs/adr/008-secp512k1-dhkem.md)) costs 64, and NIST
P-521 costs 67. P-521 is there because
a [proposal for a Bitcoin cryptography upgrade](https://delvingbitcoin.org/t/design-for-a-bitcoin-cryptography-upgrade/3338)
picks it as its curve ([ADR-007](docs/adr/007-p521-dhkem.md)).

## Trading hops for margin

The cost of all this is size: `max_hops * (C + 132) + 33` bytes for a
packet. With ML-KEM-768 a 20 hop packet is 24,433 bytes.

[Kaiburr](https://eprint.iacr.org/2026/2730) (ML-KEM at a much higher
security margin, same three algorithm API) is implemented behind the same
interface, as a rank-generic ML-KEM. For its first 100 iterations it matches
the authors' reference C program byte for byte. It has had no
constant-time audit and no benchmark, and the paper is a preprint. Its sizes
show something useful: the 65,535 byte Lightning message limit, not the KEM,
is what bounds how much margin can be bought.

| Scheme | 4 hops | 8 hops | 20 hops | Max hops in one message |
|---|---:|---:|---:|---:|
| Classical Sphinx (BOLT 4) | 1,366 | 1,366 | 1,366 | 20 |
| ML-KEM-768 | 4,913 | 9,793 | 24,433 | 53 |
| DHKEM-secp384k1+ML-KEM-768 | 5,105 | 10,177 | 25,393 | 51 |
| Kaiburr-1792 | 12,849 | 25,665 | 64,113 | 20 |
| DHKEM-secp384k1+Kaiburr-1792 | 13,041 | 26,049 | 65,073 | 20 |
| Kaiburr-4608 | 29,745 | 59,457 | - | 8 |

So Kaiburr-1792 still reaches 20 hops in a single message, even hybridized,
and Kaiburr-4608 fits 8. The hybrid rows with Kaiburr are computed from their
two halves and are not built or tested. Run `make sizes` for the full tables.

## Use

```go
params, _ := pqsphinx.NewParams(1, kem.MLKEM768, 20)

// Origin node. The secrets decrypt a failure message later.
pkt, secrets, _ := pqsphinx.NewPacket(params, rand.Reader, hops, paymentHash)

// Each hop.
router := pqsphinx.NewRouter(params, privateKey, pqsphinx.NewMemoryReplayLog())
result, err := router.Process(pkt, paymentHash)
// result.Payload is this hop's data; result.Next is nil at the final hop.

// A hop that fails, and the origin node reading the failure.
failure, _ := pqsphinx.EncryptError(&result.SharedSecret, msg)
hop, msg, err := pqsphinx.DecryptError(secrets, failure)
```

Swapping the scheme is one argument: `kem.Secp384k1MLKEM768` in place of
`kem.MLKEM768`.

## Formal Verification & Testing

Tests cover construction and processing for every scheme, tampering at
every field, malformed frames, replays, and the hybrid combiner. Two fuzz
targets exercise the packet parser. The failure message path reproduces
BOLT 4's own "Returning Errors" test vector byte for byte. The three ML-KEM
sets run on this repository's own lattice code, which the tests check against
[circl](https://github.com/cloudflare/circl) and the standard library's
`crypto/mlkem`. That code has had no constant-time audit.

What that doesn't give you:

- No security proof. Stainton's paper leaves its security section as a
  placeholder, and this format departs from it further (no wide-block
  payload, variable frames). The [formal plan](docs/formal/plan.md) lays
  out what to prove and with which tool, against the onion routing security
  model from the Sphinx paper and its later corrections. Three steps of it
  are done: the byte-level packet algebra is proven correct in Lean,
  integrity, payload secrecy, replay safety and failure attribution check
  out in a symbolic ProVerif model, and layer unlinkability and tail
  indistinguishability hold as equivalences in that kind of model on routes
  of two and three hops. Since then the hybrid combiner is proven IND-CCA
  if either half is, in EasyCrypt and in Lean over VCV-io, for classical
  adversaries and a single challenge, and parts of the Go code are proven
  against the Lean model with Goose. A second round added, all as checked
  models with stated limits: `Process` proven against the Lean model under
  named contracts, the failure path modelled in Lean with attribution
  proven, the combiner result carried to many challenges under one key and
  a bound on integrity and payload secrecy for one honest hop in EasyCrypt,
  and route blinding modelled in ProVerif. None of this says the scheme is
  secure.
- No independent implementation has consumed `testdata/vectors.json`.
- The secp256k1, secp384k1 and secp512k1 Diffie-Hellman paths are not constant time;
  the P-521 one uses the standard library's `crypto/ecdh`, whose backend
  states that it is, which is not measured here. Secrets aren't zeroized.
- No route blinding, onion messages, trampoline, or attributable failures.
  Route blinding is chosen (ADR-005) and modelled symbolically, but not
  specified or implemented.
- secp384k1 and secp512k1 are experimental and have had no outside review.

## Documents

- [Specification](docs/spec/pq-onion-routing.md): the draft replacement for
  BOLT 4's packet sections.
- [Architecture](docs/architecture.md): the code as it is, with diagrams.
- [Formal verification across the stack](docs/wiki/formal-verification.md):
  one page on what has been proven, model checked and tested here and in
  the sibling repositories.
- [Formal verification plan](docs/formal/plan.md): what to prove, and the
  security model the proofs have to meet.
- [Decision records](docs/adr/README.md): why the format is shaped the way
  it is.
- [Wiki index](docs/index.md): the knowledge base, built up from the
  sources.
- [Handoff](docs/next.md): where things stand and what's next.

## License

MIT. See [LICENSE](LICENSE).

## Layout

```text
*.go             Package pqsphinx: the packet format.
kem/             The KEM interface and its implementations.
cmd/onionsize/   Prints the packet size tables.
testdata/        Test vectors.
docs/            Spec, architecture, formal plan, ADRs and the wiki.
```

## Checks

```sh
make check   # gofmt, vet, race tests with coverage, doc links
make fuzz    # the fuzz targets
make sizes   # the packet size tables
make lean      # the Lean model and its proofs (needs elan)
make goose     # Go functions against the Lean model (needs elan, builds Perennial)
make easycrypt # the combiner's security proof (needs EasyCrypt)
make vcvio     # the same proof in Lean (needs elan, fetches Mathlib)
make proverif  # the ProVerif model (needs ProVerif)
make proverif-step3  # the unlinkability games, about nine minutes
make proverif-blinding  # the route blinding models, about eight minutes
make tamarin   # the Tamarin tagging model (needs tamarin-prover)
```
