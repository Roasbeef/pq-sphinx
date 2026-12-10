# pq-sphinx Architecture

pq-sphinx builds and processes Lightning onion packets whose per-hop secrets
come from a key encapsulation mechanism (KEM) instead of blinded
Diffie-Hellman keys. This document describes the two packages that do that
work, which type owns which state, and how a packet moves from `NewPacket`
at the origin node through `Process` at each hop, and back as a failure
message. It reflects the working tree of 2026-12-05, before the repository's
first commit.

For the wire format and its rationale, see the
[specification](spec/pq-onion-routing.md). For what is tested and what is
not proven, see [the formal verification plan](formal/plan.md).

## Components

The module has two packages. The root package `pqsphinx` owns the packet
format and never names a concrete KEM. The `kem` package owns the
`Scheme` interface and every implementation of it.

```mermaid
flowchart TB
    subgraph P["package pqsphinx"]
        direction TB
        np["NewPacket (packet.go)<br/>origin node"]
        pr["Process (process.go)<br/>one hop, stateless"]
        ro["Router (process.go)<br/>Process plus ReplayLog"]
        fa["EncryptError, WrapError,<br/>DecryptError (failure.go)"]
        cr["deriveKey, keystream,<br/>packetHMAC (crypto.go)"]
        pa["Params (params.go)<br/>Version, KEM, RoutingInfoSize"]
    end

    subgraph K["package kem"]
        direction TB
        sc["Scheme interface (kem.go)"]
        ml["MLKEM512, 768, 1024<br/>(mlkem.go)"]
        dh["dhkem (dhkem.go)<br/>secp256k1, secp384k1, secp512k1, P-521"]
        hy["hybrid (hybrid.go)<br/>split-key PRF combiner"]
        la["latticeScheme (lattice.go)<br/>rank-generic ML-KEM"]
        kb["Kaiburr1792, 4608, 6144<br/>(kaiburr.go)"]
        sz["Sizes (sizes.go)<br/>SizesOf, Plus"]
    end

    np -- "kem.Encapsulate per hop" --> sc
    pr -- "Scheme.Decapsulate" --> sc
    ro --> pr
    np --> cr
    pr --> cr
    fa --> cr
    pa -- "CiphertextSize" --> sc
    ml -- "instances of" --> la
    dh -. implements .-> sc
    la -. implements .-> sc
    kb -- "instances of" --> la
    hy -. implements .-> sc
    hy -- "wraps two" --> sc
```

The only facts about a scheme that reach the packet code are its ciphertext
size, through `Params`, and the 32-byte secret it returns. That is the seam
a new scheme plugs into.

| Package or type | Owns | Does not own |
| --- | --- | --- |
| `Params` | The wire geometry: `Version`, the `kem.Scheme`, `RoutingInfoSize`. `Validate` enforces the 65,533-byte `MaxPacketSize` and a `RoutingInfoSize` of at least `9 + HMACSize`, 41 bytes, the smallest that holds one frame with the longest `BigSize` prefix. | Any assignment of version bytes to schemes. Callers pick both. |
| `NewPacket` | Frame layout, filler, the HMAC chain, and the order randomness is drawn from its `io.Reader`. | Key storage. It returns the per-hop `SharedSecret` values and the caller keeps them. |
| `Process` | Authentication, frame parsing, and building the forwarded `Packet`. | Replay detection. It returns a `ReplayTag` and holds no state. |
| `Router` | The pairing of one private key with one `ReplayLog`. | Persistence or pruning of the log. `MemoryReplayLog` never forgets a tag. |
| `failure.go` | The BOLT 4 failure packet: HMAC, padding to at least 256 bytes, one ChaCha20 layer per hop. | `attribution_data`, BOLT 4's fixed 27 decryption iterations, and the failure codes themselves. |
| `kem.Scheme` implementations | Key derivation, encapsulation, decapsulation, and public key validation, all deterministic in their seeds. | Randomness. `kem.GenerateKey` and `kem.Encapsulate` read seeds from the caller's `io.Reader`. |
| `latticeScheme` | ML-KEM with the module rank, noise sampler and compression widths as parameters, and the six sets built from it: the three ML-KEM sets and the three Kaiburr sets. | Constant-time behavior, which nobody has checked. |
| `kem.Sizes` | The public key and ciphertext lengths of a scheme, read with `SizesOf` and added with `Plus`, for `cmd/onionsize`. | Any cryptography. The three Kaiburr hybrids exist here only as sizes. |

## Packet layout

A serialized packet is `version (1) | ciphertext (C) | routing_info (R) |
hmac (32)`, where `C` is `Scheme.CiphertextSize()` and `R` is
`Params.RoutingInfoSize`. `routing_info` decrypts, one layer per hop, to a
frame followed by the remaining layers:

```text
frame = BigSize(len(payload)) | payload | next_hmac (32) | next_ciphertext (C)
```

The final hop's frame has an all-zero `next_hmac` and no `next_ciphertext`.
`frameSize` in `packet.go` is the one place that encodes this rule, and both
`NewPacket` and the tests size frames through it. `RoutingInfoSize` sizes a
packet for `maxHops` hops at `DefaultFrameSize`, 132 bytes, each.

## Construction

`NewPacket` turns a list of `Hop` values into the packet for the first hop.
It does all public-key work before touching the routing info, so a route
that does not fit is refused without any encapsulation.

```mermaid
flowchart TB
    start["NewPacket(params, rand, hops, assocData)"]
    val{"Params.Validate ok,<br/>len(hops) > 0,<br/>sum of frameSize <= R?"}
    err["return ErrParams or ErrRoute"]
    enc["kem.Encapsulate for each hop<br/>ciphertexts[i], secrets[i]"]
    encerr["return wrapped kem error"]
    fill["generateFiller<br/>tail the final hop will see"]
    pad["io.ReadFull(rand, routingInfo)<br/>random initial padding"]
    loop["for i = n-1 down to 0:<br/>shift right, write frame,<br/>XOR keystream(rho_i)"]
    last{"i == n-1?"}
    tail["overwrite tail with filler"]
    mac["nextHMAC = packetHMAC(secrets[i], version,<br/>ciphertexts[i], routingInfo, assocData)"]
    done["return Packet with ciphertexts[0],<br/>and secrets"]

    start --> val
    val -- no --> err
    val -- yes --> enc
    enc -- "bad key or short read" --> encerr
    enc --> fill --> pad --> loop --> last
    last -- yes --> tail --> mac
    last -- no --> mac
    mac -- "more hops" --> loop
    mac -- "i == 0" --> done
```

1. **Size the route.** `frameSize` gives each hop's frame length. The sum
   must not exceed `RoutingInfoSize`, or `NewPacket` returns `ErrRoute`.
2. **Encapsulate.** One `kem.Encapsulate` call per hop yields the hop's
   ciphertext and `SharedSecret`. The secrets are independent of each
   other, which is the difference from BOLT 4's single blinded key.
3. **Predict the tail.** `generateFiller` replays what hops `0` to `n-2`
   will append when they forward: for each, it extends the filler by that
   hop's frame length and XORs in the hop's `rho` keystream starting at
   offset `R - len(filler)`.
4. **Pad.** The routing info starts as `R` random bytes, so the part a short
   route leaves unused is not a recognizable constant at the final hop.
5. **Wrap.** From the final hop outward, the frame is written at the front,
   the whole block is encrypted under the hop's `rho` stream, and
   `packetHMAC` produces the tag that the previous hop's frame carries as
   `next_hmac`. On the first iteration the filler replaces the tail before
   the HMAC is computed.

## Processing

`Process` peels one layer. It is a pure function of its arguments: it reads
no clock, holds no state and performs no I/O.

```mermaid
flowchart TB
    in["Process(params, sk, pkt, assocData)"]
    valid{"Params.Validate ok?"}
    eparams["ErrParams"]
    shape{"Version and field<br/>lengths match Params?"}
    eshape["ErrVersion or ErrPacketSize"]
    dec["Scheme.Decapsulate(sk, pkt.Ciphertext)"]
    ekem["the kem error, unchanged"]
    hm{"packetHMAC over version, ciphertext,<br/>routing info, assocData == pkt.HMAC?<br/>hmac.Equal"}
    ehmac["ErrHMAC"]
    xor["XOR RoutingInfo with<br/>stream of rho"]
    parse{"readBigSize canonical,<br/>payload and HMAC within R?"}
    eframe["ErrFrame"]
    zero{"next_hmac all zero?"}
    fin["return Processed, Next == nil"]
    fits{"next_ciphertext within R?"}
    fwd["Next = next_ciphertext, next_hmac,<br/>rest of info plus more keystream"]

    in --> valid
    valid -- no --> eparams
    valid -- yes --> shape
    shape -- no --> eshape
    shape -- yes --> dec
    dec -- "kem.ErrCiphertext" --> ehmac
    dec -- "any other error" --> ekem
    dec --> hm
    hm -- no --> ehmac
    hm -- yes --> xor --> parse
    parse -- no --> eframe
    parse -- yes --> zero
    zero -- yes --> fin
    zero -- no --> fits
    fits -- no --> eframe
    fits -- yes --> fwd
```

1. **Shape.** `Params.Validate` runs first and returns `ErrParams` for a
   parameter set it refuses. A wrong version or a wrong field length is
   then rejected before any cryptography.
2. **Decapsulate.** A lattice scheme always returns a secret; a mauled
   ciphertext yields an unrelated one. A `dhkem` returns
   `kem.ErrCiphertext` for an invalid point. `Process` maps that one error
   to `ErrHMAC`, so a caller cannot tell the two apart. Any other error
   from the scheme, such as `kem.ErrKeyType` for a private key of the
   wrong scheme, is the caller's mistake and is returned unchanged.
3. **Authenticate.** `packetHMAC` covers the version byte, the ciphertext,
   the routing info and `assocData`. Covering the version means a packet
   cannot be relabelled as another version at a hop that uses one key for
   two suites. Nothing from the packet is parsed before this check passes.
4. **Decrypt and parse.** The `chacha20.Cipher` for `rho` is kept after
   decrypting the `R` bytes of routing info. `ErrFrame` covers a
   non-minimal `BigSize` and any frame that would extend past `R`. The
   payload length is compared as an unsigned value against
   `R - lenSize - HMACSize`, which the 41-byte floor in `Validate` keeps
   from going negative.
5. **Forward.** The next routing info is the decrypted bytes after the
   frame, followed by the next bytes of the same cipher's keystream. Those
   are the bytes `generateFiller` predicted.

`Router.Process` wraps these steps and then calls `ReplayLog.Record` with
`Processed.ReplayTag`, returning `ErrReplay` if the tag was present. The tag
is `deriveKey("replay", ss)`. `Router.Process` returns before `Record` on
any error from `Process`, so a tag is recorded only for a packet that
authenticated and whose frame parsed. A packet that authenticates and then
fails to parse is not recorded, which is safe because a replay of it fails
to parse again.

## Failure path

A failure message travels from the hop that fails back to the origin node,
gaining one encryption layer per hop.

```mermaid
sequenceDiagram
    autonumber
    participant O as Origin
    participant A as Hop 0
    participant B as Hop 1 (fails)
    O->>A: Packet
    A->>B: Processed.Next
    B->>B: EncryptError(ss1, msg)
    B-->>A: failure packet
    A->>A: WrapError(ss0, packet)
    A-->>O: failure packet
    O->>O: DecryptError(secrets, packet)
    Note over O: returns hop index 1 and msg
```

`EncryptError` builds `hmac | len | msg | pad_len | pad`, padding so that
message plus padding is at least `FailureDataSize`, 256 bytes. A message
may be up to 65,535 bytes, and a longer one is `ErrFailureSize`. The packet
is authenticated with the `um` key and encrypted with the `ammag` stream.
`WrapError` adds another `ammag` layer and is its own inverse.

`DecryptError` accepts any packet of at least 36 bytes. It strips one layer
per stored secret in route order and checks the `um` HMAC after each; it
runs every iteration regardless of where the match falls and returns
`ErrFailureOrigin` if none matches. If a hop's HMAC verifies but the
message length inside overruns the packet, it returns that hop's index
together with `ErrFailureSize`, so the hop is still attributed. The loop
runs once per route hop, so its duration reveals the route length; BOLT 4
recommends a fixed 27 iterations to hide that, which is not implemented.

`TestFailureMatchesBOLT4` checks these functions against BOLT 4's own
"Returning Errors" test vector, stored in `testdata/bolt4-failure.json`
with its attribution data omitted, and reproduces the packet after each of
the five hops byte for byte.

## The KEM seam

`kem.Scheme` has nine methods: a name, four sizes, `DeriveKeyPair`,
`ParsePublicKey`, `Encapsulate` and `Decapsulate`. Three implementations
exist.

| Implementation | Backing | Explicit rejection | Notes |
| --- | --- | --- | --- |
| `latticeScheme` | The code in `kem/lattice.go`, with the parameters of FIPS 203 for ML-KEM and of the Kaiburr paper for Kaiburr | Wrong length, unreduced public key | The ML-KEM sets are checked against circl and `crypto/mlkem` by `TestGenericMatchesMLKEM` and `TestMLKEMMatchesStdlib`. |
| `dhkem` | `dhGroup`: `secp256k1Group`, `secp384k1Group`, `secp512k1Group`, `p521Group` | Invalid point, out-of-range scalar | Hashed ElGamal. The first three groups are not constant time: secp384k1 and secp512k1 scalar multiplication makes no constant-time claim (secp384k1's is documented variable time), and the secp256k1 library's ECDH routine makes no constant-time claim. `p521Group` runs on the standard library's `crypto/ecdh`, whose backend states that it is constant time (ADR-007). |
| `hybrid` | Any two `Scheme` values | Whatever either half rejects | `combine` XORs two HMACs, each keyed by one half's secret over both ciphertexts: the general split-key PRF form of Giacon, Heuer and Poettering. |

Every implementation checks that a key it is handed is its own and returns
`ErrKeyType` otherwise, so a key for one scheme is never interpreted under
another. `kem.All` lists the seventeen implemented schemes; it drives the
table-driven tests, so a scheme added there is exercised end to end without
new test code.

Adding a scheme means writing a type that satisfies `Scheme` and adding it
to `All`. Nothing in the root package changes. `cmd/onionsize` reads the
sizes of implemented schemes with `kem.SizesOf`, and computes the three
Kaiburr hybrids, which are not in `All`, with `Sizes.Plus`.

## Concurrency

The module starts no goroutines and has one piece of shared mutable state.

| Owner | State | Guard |
| --- | --- | --- |
| `MemoryReplayLog` | `seen map[ReplayTag]struct{}` | `sync.Mutex`, held for the whole of `Record` |
| Caller | `[]SharedSecret` from `NewPacket` | The caller's responsibility |

`NewPacket` and `Process` are safe to call concurrently, since they share
nothing. `Scheme` values are immutable after package initialization.
`ReplayLog.Record` must be atomic: of two `Router.Process` calls on the same
packet, exactly one succeeds.

The `io.Reader` passed to `NewPacket` is read sequentially and is not
required to be safe for concurrent use; `crypto/rand.Reader` is.

## Known gaps

- There is no suite registry. `Params.Version` is an arbitrary byte and the
  tests use 1.
- Route blinding, onion messages, trampoline and `attribution_data` are not
  implemented. `DecryptError` does not run BOLT 4's fixed 27 iterations.
- The three Kaiburr hybrids are present as sizes only. The lattice code has had no constant-time audit.
- `MemoryReplayLog` is the only `ReplayLog`. Nothing persists or prunes
  tags.
- Secrets are not zeroized after use. The secp256k1, secp384k1 and secp512k1 `dhkem`
  groups are not constant time; `p521Group` relies on what `crypto/ecdh`
  states about itself (ADR-007).
- Nothing in this document has been checked by a model checker or prover.
  The statements about what `Process` rejects are covered by
  `TestTamperingIsDetected`, `TestMalformedFrames`, `TestSmallRoutingInfo`,
  `FuzzProcess` and `FuzzFrame`. The failure path is covered by
  `TestFailureRoundTrip`, `TestFailureSizes`,
  `TestMalformedFailureIsAttributed` and `TestFailureMatchesBOLT4`.
