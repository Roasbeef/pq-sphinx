# Goose and Perennial: linking the Go code to the Lean model

This directory proves, in Perennial, that functions of the Go package compute
what the hand-written [Lean model](../lean/README.md) computes, by way of
Goose's translation of the Go code. It is the route the
[formal plan](../plan.md) names in step 1. It began as a feasibility spike
on 2026-12-08 and is now a standing Lake project. Nothing here bears on the
security of the scheme.

## Verdict

The route works on this code, on the toolchain the Lean model already pins.
Goose translated the whole root package with no errors and no source
changes, `Process` and `generateFiller` included. A restricted translation
compiles in Lean 4 against Perennial, and the BigSize codec, `frameSize`,
`xorBytes`, `generateFiller` and `Process` are proved against the model's own
definitions. The codec proofs have no hypotheses beyond the package's
initialized state, which is itself proved from the translated initializer.
`generateFiller` is proved under two named contracts for the HMAC key
derivation and the ChaCha20 keystream. `Process` is proved against the
model's `peel` on every path, under the named contracts and hypotheses the
section on it below lists. The `NewPacket` triple is stated and not proved.

### Every Go function

"Translated" means the snapshot gives the function a body. A triple is
proved when it builds and [PqGoose/Audit.lean](PqGoose/Audit.lean) shows it
depends on no axiom beyond Lean's three.

| Go function | Translated | Triple stated | Triple proved | Hypotheses remaining |
|---|---|---|---|---|
| `bigSizeLen` | Yes | Yes | Yes, `wpBigSizeLen`, `wpBigSizeLenCall` | None. |
| `readBigSize` | Yes | Yes, against `bigSizeDec` | Yes, `wpReadBigSize` | None beyond `isPkgInit`. |
| `appendBigSize` | Yes | Yes, against `bigSizeEnc` | Yes, `wpAppendBigSize`; with `readBigSize`, `wpBigSizeRoundTrip` | None beyond `isPkgInit`. |
| `frameSize` | Yes | Yes, against `frameLen` | Yes, `wpFrameSize` | None beyond `isPkgInit`. |
| `xorBytes` | Yes | Yes | Yes, `wpXorBytes` | None beyond `isPkgInit`. |
| `generateFiller` | Yes | Yes, against `filler` | Yes, `wpGenerateFiller`, `wpGenerateFiller_model` | `DeriveKeyContract`, `KeystreamContract`. |
| package initializer | Yes, the ten error variables | Yes | Yes, `wp_initialize'` | Perennial's `HasExt reflectExt`, as its own initializer proofs take. The `kem` initializer it now runs skips 18 variables; see "Process". |
| `deriveKey`, `keystream` | No, contracts instead | As contracts | No | Taken as hypotheses by `generateFiller`; `deriveKey` also by `Process`. |
| `Process` | Yes | Yes, against `peel` | Yes, `wpProcess` (and `wpProcess_bytes` against `processGo`) | Six contracts, array comparability, and two hypotheses on the parameters; see "Process". |
| `newStream`, `Cipher.XORKeyStream`, `packetHMAC`, `hmac.Equal`, `Params.Validate`, `kem.Scheme` methods | No, contracts instead | As contracts | No | Taken as hypotheses by `Process`. |
| `NewPacket` | No | Yes, `NewPacketSpec`, a `Prop` | No | Not proved and not assumed anywhere. |
| `DecodePacket`, `Packet.Encode` | No | No | No | Not attempted. |
| `EncryptError`, `encryptError`, `WrapError`, `DecryptError` | No | No | No | Not attempted. |
| `RoutingInfoSize`, `PacketSize`, `MaxHops`, `NewParams`, `Params.PacketSize` | No | No | No | Not attempted. |
| `NewMemoryReplayLog`, `MemoryReplayLog.Record`, `NewRouter`, `Router.Process` | No | No | No | Not attempted. |

`#print axioms` for every proved theorem, as `Audit.lean` checks it with
`#guard_msgs`:

```text
'Perennial.wpBigSizeLen' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpBigSizeLenCall' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpReadBigSize' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.encoding.binary.wp_BigEndian_Uint16' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.github_com.roasbeef.pq_sphinx.wp_initialize'' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpAppendBigSize' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpBigSizeRoundTrip' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.encoding.binary.wp_BigEndian_AppendUint16' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.encoding.binary.wp_BigEndian_AppendUint32' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.encoding.binary.wp_BigEndian_AppendUint64' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpFrameSize' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpXorBytes' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpGenerateFiller' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpGenerateFiller_model' depends on axioms: [propext, Classical.choice, Quot.sound]
'PqSphinx.peelGo_eq_peel' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.processGo_eq_model' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpProcess_bytes' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.wpProcess' depends on axioms: [propext, Classical.choice, Quot.sound]
'Perennial.github_com.roasbeef.pq_sphinx.kem.wp_initialize'' depends on axioms: [propext, Classical.choice, Quot.sound]
```

Every theorem also carries the hypotheses every Perennial proof of a package
carries: the semantic classes (`GooseSemantics`, `go.Semantics` and so on)
and the package's generated `Assumptions` class, which says each translated
function name unfolds to its translated body.

## What was run, and what came of it

Goose was run on the package three ways: on the whole package with no
configuration, on the `kem` package and on the third-party packages they
import, and with the configuration in [pq_sphinx.toml](PqGoose/Code/github_com/roasbeef/pq_sphinx.toml), which
gives bodies only to the BigSize codec, `frameSize`, `xorBytes`,
`generateFiller` and `Process`, translates every type definition, and leaves
every other function a name with no body. The
restricted translation was then built in Lean, and the proofs were written
against it.

No Go feature in the root package blocked Goose: slices of arrays
(`[]SharedSecret`), the `kem.Scheme` interface, errors, `fmt.Errorf`,
`switch` without a tag, `append` and `copy` all translated. So the smallest
rewrite that makes `generateFiller` and `Process` translate is none.

The blockers are below the root package. These are the results of running
Goose (with `-tags purego`) on each import, as packages on their own:

| Package | Goose result | Where it is used |
|---|---|---|
| `github.com/roasbeef/pq-sphinx/kem` | Translates, exit 0 | The KEM implementations. |
| `golang.org/x/crypto/chacha20` | Translates, exit 0 | The keystream. |
| `crypto/hmac` | Translates, exit 0 | `deriveKey`, `packetHMAC`, `hmac.Equal`. |
| `github.com/cloudflare/circl/kem/mlkem/mlkem768` | Translates, exit 0 (its own imports not tried) | `kem`. |
| `crypto/ecdh` | Translates, exit 0 | `kem`. |
| `github.com/decred/dcrd/dcrec/secp256k1/v4` | Rejected: a struct copied between two memory places (`*f = *val`) | `kem`. |
| `github.com/roasbeef/secp384k1` | Rejected: the same rule (`genTableLam[i].Y = genTable[i].Y`) | `kem`. |
| `crypto/sha3` | Rejected: the same rule (`*s = *New256()`) | `kem`. |

Goose's message for the three rejections is that the semantics copies by
value but the compiler does not when the two sides overlap, and it suggests
copying through a local variable. btclean met the same rejection of
`secp256k1/v4` and patched a dcrd fork to get past it. `Process` does not need
any of the three, because it calls the KEM only through the `kem.Scheme`
interface, and a proof can take a contract for that interface as a hypothesis.

## The proofs

[PqGoose/BigSizeLen.lean](PqGoose/BigSizeLen.lean) proves `wpBigSizeLen`:
for every `uint64` value `v`, the translated `bigSizeLen` returns
`W64 (PqSphinx.bigSizeLen v.toNat)`, where `PqSphinx.bigSizeLen` is the
function in `docs/formal/lean/PqSphinx/LenCodec.lean`. `wpBigSizeLenCall` is
the same triple for a call through the function value.

[PqGoose/ReadBigSize.lean](PqGoose/ReadBigSize.lean) proves `wpReadBigSize`:
for every byte slice holding `bs`, a call of `readBigSize` returns the value
and encoded length that `PqSphinx.bigSizeDec bs` returns, with a nil error,
when the model accepts, and two zeros with the error that `errBigSize` holds
when it rejects, and it gives the slice back unchanged. It covers the empty
slice, the one-byte form, and the three wide forms with short input, and with
minimal and non-minimal encodings.

The spike's version of `wpReadBigSize` took five hypotheses: three
`binary.BigEndian` width specifications, the instance saying a call of
`bigSizeLen` runs its body, and `errBigSize` holding some error. All five are
now discharged, and the theorem's only precondition is the package's
`isPkgInit`:

| Former hypothesis | How it is discharged |
|---|---|
| `BigEndianUint32Spec`, `BigEndianUint64Spec` | Perennial's own `encoding.binary.wp_BigEndian_Uint32` and `wp_BigEndian_Uint64`, restated with the model's `beNat` by a lemma that little-endian decoding of a reversed list is `beNat` ([PqGoose/BigEndian.lean](PqGoose/BigEndian.lean)). |
| `BigEndianUint16Spec` | Perennial has no `Uint16` specification, so `bigEndian.wp_Uint16` proves it from the translated body, and `wp_BigEndian_Uint16` lifts it to the call through the package variable, as Perennial does for the other widths. |
| `FuncUnfold bigSizeLen [] bigSizeLen.impl` | A field of the package's generated `Assumptions` class, which the theorem takes as an instance, as every Perennial proof of a package does. |
| `globalAddr errBigSize ↦□ e` | [PqGoose/Init.lean](PqGoose/Init.lean) defines the package's `isPkgInit` as `errors.newVar` of each of its ten error variables and proves the translated initializer establishes it (`wp_initialize'`, from Perennial's proofs of the `errors` and `encoding/binary` initializers). `wpReadBigSize` reads `errBigSize` out of it and returns the error the variable holds. |

This took adding the package's nine exported error variables to the Goose
configuration, since the initializer runs all of them and a variable without
a body cannot be stepped through.

Each theorem takes Perennial's semantic classes (`GooseSemantics`,
`go.Semantics` and the rest) and the package's `Assumptions` class as
instance parameters; `wp_initialize'` also takes `HasExt reflectExt`, as
Perennial's own initializer proofs do. The trusted base is that of any
Perennial proof: Goose's translation, Perennial's semantics of Go, and the Go
compiler and runtime. The triples are partial correctness.

[PqGoose/AppendBigSize.lean](PqGoose/AppendBigSize.lean) proves
`wpAppendBigSize`: for every slice `b` holding `vs` with its capacity owned and
every `uint64` value `v`, `appendBigSize(b, v)` returns a slice holding `vs`
followed by the model's `bigSizeEnc v`. Perennial has no specifications of
`binary.BigEndian.AppendUint16/32/64`, so
[PqGoose/BigEndian.lean](PqGoose/BigEndian.lean) proves them from their
translated bodies, with results stated as the model's `beBytes`, using
Perennial's `wp_slice_literal` and `wp_slice_append`.

The Go round trip follows as a corollary. `readBigSizeRet_enc` applies the
model's `bigSize_lawful` to the result `wpReadBigSize` predicts for a slice
that starts with `bigSizeEnc v`, and `wpBigSizeRoundTrip` states the triple
for the Go expression `readBigSize(appendBigSize(b, v))` on an empty `b`: it
returns `v`, `bigSizeLen v` and a nil error, for every `uint64`. The
expression is built in the proof file from the two translated functions; the
code has no such call.

### `frameSize`, `xorBytes` and `generateFiller`

[PqGoose/FrameSize.lean](PqGoose/FrameSize.lean) proves `wpFrameSize`:
`frameSize(p, c, final)` returns the model's `frameLen g h final` for a hop
whose payload is `p` bytes, in any geometry whose codec is BigSize, whose
HMAC is 32 bytes and whose ciphertexts are `c` bytes. The result is a Go
`int`, so it is `frameLen` modulo `2 ^ 64`.

[PqGoose/XorBytes.lean](PqGoose/XorBytes.lean) proves `wpXorBytes`:
`xorBytes(dst, src)` with `src` no longer than `dst` XORs `src` into the
front of `dst` and leaves `src` unchanged. The loop invariant is that the
first `i` bytes are done.

[PqGoose/GenerateFiller.lean](PqGoose/GenerateFiller.lean) proves
`wpGenerateFiller`. `deriveKey` (HMAC-SHA256) and `keystream` (ChaCha20) are
not translated, so the theorem takes two contracts as hypotheses, in the
style of btclean's `Crypto/Contracts.lean`: `DeriveKeyContract K` says a call
`deriveKey(label, &ss)` returns `K label ss` and leaves the secret unchanged,
and `KeystreamContract KS` says `keystream(key, n)` returns a fresh slice
holding the first `n` bytes of `KS key`. `K` and `KS` are arbitrary
functions, so nothing is assumed about the strength of either primitive, and
neither contract is an axiom: a caller that wants the theorem must supply
proofs of both. Under them, and given that the frame sizes of every hop but
the last fit in the routing info (`NewPacket`'s route check) and that the
sizes are below `2 ^ 62` so no Go `int` overflows, `generateFiller(R,
frameSizes, secrets)` returns `fillerGo R steps`, where `steps` pairs each
hop but the last with its keystream and frame size. `fillerGo` is the
model's `filler` written over those pairs, and `filler_eq_fillerGo` proves
the two agree; `wpGenerateFiller_model` states the triple with the model's
`filler g hs` directly, for hops `hs` whose keystreams and frame lengths are
the ones the Go arguments give. The loop invariant is that after `k`
iterations the Go `filler` holds `fillerGo R` of the first `k` steps; one
iteration is the list lemma `xorInto_step`.

## How the cryptographic calls are handled

As contracts, which is what btclean does (its decision D10 and
`Verification/Btcd/Txscript/Crypto/Contracts.lean`). A function whose body
calls a package with no Lean translation keeps its name and loses its body,
and a theorem takes a triple for it as a hypothesis. For this code the
natural boundary is three functions of `crypto.go`, stated against the
model's abstractions, which are already abstract: the model's `Keystream` is
a function from position to byte, and its MAC is a parameter.

| Function | Contract |
|---|---|
| `deriveKey(label, ss)` | `DeriveKeyContract K` in [PqGoose/GenerateFiller.lean](PqGoose/GenerateFiller.lean): returns `K label ss` for an arbitrary `K`, and leaves the secret unchanged. |
| `keystream(key, n)` | `KeystreamContract KS`: for `n ≥ 0`, returns a fresh slice holding the first `n` bytes of `KS key`, for an arbitrary `KS` into the model's `Keystream`. |
| `packetHMAC(ss, version, ct, ri, ad)` | `PacketHMACContract MAC` in [PqGoose/Contracts.lean](PqGoose/Contracts.lean): returns `MAC` of those inputs for an arbitrary `MAC`, and leaves them unchanged. |
| `newStream`, `Cipher.XORKeyStream` | `StreamContract isStream KS`: a representation predicate `isStream c ks off` for a cipher at a stream offset. `newStream(key)` returns a cipher at offset 0 of `KS key`; each `XORKeyStream` XORs the next bytes of the stream and advances the offset, for separate slices and for one slice in place. `Process` calls it twice on one cipher, so a stateless contract is not enough. |
| `kem.Scheme.CiphertextSize`, `Decapsulate` | `SchemeContract kem C Dec`, through the interface value: `CiphertextSize()` returns `C`, and `Decapsulate(sk, ct)` returns the secret `Dec sk ct` gives with a nil error, or, where `Dec` gives none, a non-nil error that `errors.Is` can inspect. `Dec` is arbitrary. |
| `hmac.Equal` | `HmacEqualContract`: equality of the two byte strings. Its constant-time property cannot be stated here. |
| `Params.Validate` | `ValidateContract valid`: returns a nil error exactly when `valid` says so, for an arbitrary `valid`. |

These contracts say nothing about the strength of ChaCha20 or HMAC-SHA256.
They tie the Go calls to the same abstract functions the Lean theorems P1 to
P3 already quantify over, so the functional theorems would carry over to the
Go code with the primitives left abstract, exactly as they are in the model.
Removing a contract means proving the translated primitive against a Lean
specification of it; btclean did that for SHA-256, RIPEMD-160 and the
secp256k1 verify path, which is a large body of work.

## What it would cost to finish

The table below sets what each step took, counted with `wc -l` on the files
named, against the estimate the spike made for it. A file's count includes
its comments and the model lemmas it needed.

| Work | Spike's estimate | Lines written | Files |
|---|---|---|---|
| Discharge the hypotheses of `wpReadBigSize` | A few hundred lines | 464 for `Init.lean` (159) and `BigEndian.lean` (305), the latter shared with `appendBigSize`; `ReadBigSize.lean` went from 342 to 333 | `Init.lean`, `BigEndian.lean`, `ReadBigSize.lean` |
| `appendBigSize`, then the Go round trip | Similar to `readBigSize` (342) | 166, using the `AppendUint16/32/64` triples in `BigEndian.lean` | `AppendBigSize.lean` |
| `frameSize`, `xorBytes`, then `generateFiller` against `filler` | One to two thousand lines | 538: 78, 126 and 334 | `FrameSize.lean`, `XorBytes.lean`, `GenerateFiller.lean` |
| `Process` against `peel` | Several thousand lines | 1,211: 183, 149, 130 and 749 | `Stubs.lean`, `Contracts.lean`, `PeelBytes.lean`, `Process.lean` |

All of `PqGoose/` apart from the snapshot and `proofgen`'s output is 2,913
lines, including the 82-line audit. The snapshot is 2,709 lines over four
packages and `proofgen`'s output 1,765. The estimates were high because Perennial's own
`encoding/binary` and `errors` proofs covered most of what was budgeted for
the callees, and because the loop proofs reduced to one list lemma each
(`getElem_xorInto_take` for `xorBytes`, `xorInto_step` for `generateFiller`).

The spike's estimates, kept for the record, were argued as follows.

The spike's two proofs were 96 and 342 lines, the second including three lemmas
about the model's big-endian decoding. Each of the three wide branches of
`readBigSize` took a slice split, a callee triple, the `bigSizeLen` triple and
a case split on the result. btclean's proofs of comparable Go functions are of the
same order: its `Tokenizer/Next.lean` is 850 lines, and its `FindAndDelete`
directory, five functions against a Lean rule, is about 1,800 lines with its
specification and audit. The Lean files under its `Verification/Btcd/`, the
translation snapshots excluded, total about 116,000 lines, which counts its
RISC-V binary proofs as well as its Go proofs.

| Work | What has to be written | Estimate |
|---|---|---|
| Discharge the hypotheses of `wpReadBigSize` | The three width triples from the translated bodies (or from Perennial's `Uint32`/`Uint64` specifications and a new `Uint16`), the package initialisation with every package variable translated, the generated proof module from `proofgen`. | A few hundred lines. |
| `appendBigSize`, then the Go round trip | Specifications of `AppendUint16/32/64` and the use of Perennial's `wp_slice_append`; compose with `wpReadBigSize` and `bigSize_lawful`. | Similar to `readBigSize`. |
| `generateFiller` against `filler` | The two contracts above, a bridge from the Go argument `frameSizes` to the model's `frameLen` of each hop, a loop invariant that the Go `filler` holds `filler` of the hops so far, and a proof of `xorBytes`. | One to two thousand lines. |
| `Process` against `peel` | The contracts above including the stateful cipher and the KEM interface, `Params.Validate`, `packetHMAC`, the three error paths through `fmt.Errorf` and `errors.Is`, the frame bounds, `append` and `copy`, and the final-hop test on a 32-byte array. | Several thousand lines; this is where P3 (no out-of-bounds read) would become a theorem about the Go code, since a proved triple excludes a panic. |

## Process

[PqGoose/Process.lean](PqGoose/Process.lean) proves `wpProcess`: for
parameters `pv`, a private key, a packet and associated data, the translated
`Process` returns `(nil, err)` with a non-nil error exactly when
`processModel` is `none`, and otherwise a `Processed` holding the shared
secret, the replay tag `K "replay" ss`, and what the model's `peel` returns:
the payload, and for a forwarding hop the next packet with its ciphertext,
its shifted and re-extended routing info and its HMAC, each in a freshly
allocated slice. The packet and the associated data come back unchanged.
`processModel` is `none` when the parameters are invalid, when the version
byte differs, or when decapsulation fails, and otherwise it is `peel` with
the keystream `KS (K "rho" ss)` and the MAC `MAC ss version · · ad`. The
triple is partial correctness, and because a proved triple excludes a panic,
it also says the Go code reads and writes no slice out of bounds on any path,
under the same hypotheses.

The proof has two steps. `wpProcess_bytes` proves the translated code against
`processGo`, which is `Process` as a function in the order the Go code
computes it, over `peelGo` in [PqGoose/PeelBytes.lean](PqGoose/PeelBytes.lean).
It walks every path: the rejections before the frame is read (parameters,
version through `fmt.Errorf`, the two sizes, decapsulation through
`errors.Is`, the HMAC), the three frame rejections (the BigSize prefix, the
payload length, the frame end), the final hop and the forwarding hop.
`peelGo_eq_peel` and `processGo_eq_model` then identify `processGo` with the
model, for the BigSize prefix and a 32-byte HMAC, once the routing info is at
least 41 bytes.

What the theorem assumes, all as named hypotheses and none as an axiom:

| Hypothesis | What it says | Why it is not proved |
|---|---|---|
| `DeriveKeyContract`, `StreamContract`, `PacketHMACContract`, `HmacEqualContract` | The contracts in the table above. | The bodies are HMAC-SHA256 and ChaCha20, which are not translated. |
| `SchemeContract` | The two `kem.Scheme` methods, for the interface value the parameters hold. | The KEM implementations import packages Goose rejects. |
| `ValidateContract`, with `valid pv → 41 ≤ RoutingInfoSize` | `Params.Validate` decides `valid`, and valid parameters have room for a frame. | `Validate` is not translated. Its second check is `RoutingInfoSize < 9 + HMACSize`, read from `params.go` and not proved. |
| `hbound` | `RoutingInfoSize + C < 2 ^ 62`, so no Go `int` overflows. | The proof does not get it from `Validate`, which is not translated: see the finding below. |
| `hArr` | `==` on `[32]byte` is equality of the two arrays (`go.IsStrictlyComparable`). | The pinned Perennial states this for scalar types, pointers, channels and structs, and has no rule for arrays. It is an assumption about Go's semantics that the proof of `nextHMAC == [HMACSize]byte{}` needs. |

`Process` does not consult a replay log. It returns the replay tag, and
`Router.Process`, which is not translated, is what records it. So the
theorem has no replay-log contract, and nothing here is proved about
replay protection.

The bytes of the ciphertext and the routing info are quantified as lists of
the model's bytes, viewed in Go through `UInt8.toBitVec`. That view is a
bijection, so this covers every Go byte slice.

### How the translation was widened

An earlier attempt (commit 03369d4, reverted in 242ce4c) stopped on two
things, and both are now removed.

`proofgen` writes the typed points-to instances of a type whose definition is
not translated as `sorry`. The Goose option `translate_types = true`
translates every type definition of a package and no function body, and all
four configurations now set it, so `proofgen`'s output has no `sorry`.
[gen.sh](gen.sh) runs `proofgen`, checks its output into
`PqGoose/GeneratedProof`, and fails if any generated file contains `sorry`.

The root initializer runs the initializers of `crypto/hmac`, `chacha20` and
`kem`. [PqGoose/Stubs.lean](PqGoose/Stubs.lean) proves all three, so
`wp_initialize'` has the hypotheses it had before. For that, `kem`'s four
error variables are translated, and its other 18 package variables (the
scheme values and four tables) are named in `[[skip]]` entries of
[kem.toml](PqGoose/Code/github_com/roasbeef/pq_sphinx/kem.toml), as is
`chacha20`'s one blank variable. A skipped variable has no model in Lean: the
translated initializer does not run it. Each entry carries a written reason
that the Go initializer of the variable only allocates and cannot panic, and
that reason is trusted, not checked. This does not weaken an earlier result,
because before this change `kem`'s initializer was not in the model at all.

### A finding about `Params.Validate`

When this proof was written, `Validate` bounded the packet only by comparing
`p.PacketSize()` with `MaxPacketSize` in Go `int` arithmetic. For a
`RoutingInfoSize` near `math.MaxInt64` the sum wraps negative and that check
passes. Measured then with a scratch test that is not in the tree: for `RoutingInfoSize = math.MaxInt64 - 40` and the first scheme of
`kem.All()`, `PacketSize()` returned -9223372036854775048 and `Validate()`
returned nil. `Process` then rejected every packet at its size check, so the
effect there was nil. `NewPacket` would have called `make` with that size.
The parameters are chosen by the caller and not read from the wire.

The Go code was changed on 2026-12-09
([issue 11](https://github.com/Roasbeef/pq-sphinx/issues/11)): `Validate` now
rejects a `RoutingInfoSize` above `MaxPacketSize` before it computes the sum,
and `TestParamsValidate` fails if that case is removed. The theorem still
takes `hbound` as a hypothesis, because `Validate` is not translated and
`ValidateContract` says nothing about the bound.

### `NewPacket`

`NewPacketSpec` in `Process.lean` states the `NewPacket` triple as a `Prop`:
when `NewPacket` returns a nil error, its packet is the model's `wrap` of the
route for some ciphertexts, secrets and padding, and the secrets come back in
route order. It is not proved, and no theorem takes it as a hypothesis. It is
weaker than a full specification in two stated ways: it does not say which
inputs make `NewPacket` fail, and it leaves the ciphertexts, the secrets and
the padding existential, because `kem.Encapsulate` and `io.ReadFull` have no
contracts yet. `NewPacket` itself is not translated.

The alternatives, as read from their repositories on 2026-12-08 and not run:

| Route | What it needs | Assessment |
|---|---|---|
| Perennial in Lean 4 (this project) | Goose and Perennial at a pinned commit, a separate Lake project, contracts for the primitives. | Works now. The model and the proofs share one Lean kernel, so a Go triple can name the model's definitions directly, as `wpReadBigSize` names `bigSizeDec`. |
| Perennial in Coq | Perennial's `master` branch, whose last commit is from 2026-10-25, and a Coq copy of the Lean model. | Not needed. The Lean branch is Perennial's primary branch, and a Coq copy of the model would be a second transcription to keep in step. |
| Gobra | Specifications written as annotations in the Go source, the Viper toolchain (Java, Z3), and a separate specification language. | Automated, and it has verified protocol code (VerifiedSCION, WireGuard). It cannot state a result about the Lean model: the model would be restated in Gobra's language, which is the staleness problem this route is meant to remove. |
| Generate Go from Lean | Extraction from Lean to Go, which does not exist as a tool, or hand-written Go checked against compiled Lean. | Replaces the production code or adds a second implementation; not a link between the existing code and the model. |
| Generate the Lean model from Go | A generator from Go to Lean definitions, reviewed. | This is what Goose is, with a semantics and a program logic attached, so a separate generator is redundant. |

## The btclean template, and where this project differs from it

The owner's repository btclean proves btcd's Script engine, translated by
Goose, against an independent Lean rule. This spike followed its conventions,
read from these files: `wiki/triples.md` (stating a triple over the
translated `.impl` and returning the Lean function's value), its
`Verification/Btcd/TxscriptAsBool.lean` (the shape of the `asBool` proof, used
for `wpBigSizeLen`), `Verification/Btcd/Txscript/Tokenizer/State.lean`
(callee specifications as named `Prop` hypotheses, used for the BigEndian
widths), `Verification/Btcd/Txscript/Crypto/Contracts.lean` and decision D10 in
`Verification/Btcd/decisions.md` (cryptography as a contract boundary),
`Verification/Btcd/Txscript/Crypto/Secp/KeyParse.lean` (splitting a slice with
`ownSlice_slice`), D12, D15 and D16 in the decision register (toolchain, a
non-default Lake library, a checked-in translation snapshot), and
`Verification/Btcd/findings.md` (its findings 9 and 34 on Goose's limits).

What btclean pins, and how this project differs:

| | btclean | This project |
|---|---|---|
| Perennial | `4b18a8f4bb14e57a2eec31007f881afa45711f2e` (2026-11-28) | `61b3c582c99d3912f7c03587e813dab141ee12b7` (branch `lean`, 2026-12-08), 72 commits later |
| Lean | v4.34.1, with mathlib v4.34.1 | v4.36.0, the version the pq-sphinx model pins; Perennial moved to it in `791f9c8` on 2026-12-02 |
| iris-lean | `6d6544a4394c1f89ce43b26a35f09de9b2158bc9` | `40e6418437a794dcd0429bfbe4d6b60fdafb2ecd`, as Perennial's manifest pins |
| Go for Goose | Go 1.26.11, the version Perennial's standard-library translation was made with | Go 1.27.3, the local toolchain, which this module's `go.mod` requires |
| Where proofs build | Perennial is a Lake dependency of btclean; the Go proofs are the non-default library `GoProof` | The same: this directory is its own Lake project, `pqgoose`, with Perennial as a dependency, built only by `make goose` |
| Translation | Checked in as a snapshot and regenerated and compared by a script | The same: [gen.sh](gen.sh) regenerates the snapshot under `PqGoose/Code` and fails if it is stale |

So btclean's pins do not apply unchanged: its Perennial predates Perennial's
move to Lean v4.36.0, and the pq-sphinx model is on v4.36.0, so this spike
used Perennial's current `lean` branch instead. Its workflow does apply
unchanged, and the project now follows it. One difference remains. Goose
runs here with Go 1.27.3 while Perennial's standard library was translated
from Go 1.26.11, which btclean's `check.sh` pins. This module's `go.mod`
requires Go 1.27.3, so Goose cannot load the package with Go 1.26.11; the
standard-library translations it uses (`encoding/binary`, `errors`) are
Perennial's own and were not regenerated.

## Layout and build

This directory is a Lake project of its own, `pqgoose`, in the layout of
btclean's decisions D15 and D16. [lakefile.toml](lakefile.toml) requires
Perennial at `61b3c582c99d3912f7c03587e813dab141ee12b7` from Git, and the
Lean model as the package `pqsphinx` by the path `../lean`, so the proofs
import `PqSphinx.LenCodec` from the model's own sources rather than a copy.
The library `PqGoose` holds the checked-in translation under
`PqGoose/Code/github_com/roasbeef/`, next to the Goose configuration that
produced it, the instances `proofgen` wrote under `PqGoose/GeneratedProof`,
and the proofs. The same layout holds the type-only translations of `kem`,
`crypto/hmac` and `golang.org/x/crypto/chacha20`. `PqGoose/Audit.lean` checks the axioms of every
theorem with `#guard_msgs`, so the build fails if one gains an axiom.

```bash
make goose
```

runs [gen.sh](gen.sh), which builds Goose and `proofgen` from the Perennial
checkout Lake fetched, translates the four packages into a temporary
directory, runs `proofgen` on them, and fails if a generated file contains
`sorry` or if the result differs from the snapshot (`gen.sh -update` rewrites
it), and then `lake build` here. Neither `make check` nor `make lean` builds this project.
A change to a translated Go function therefore fails `make goose` until the
snapshot is regenerated and the proofs are repaired; changing one comparison
in `bigSizeLen` made `gen.sh` exit 1 with the diff. The same was checked for
`Process` on 2026-12-08: changing `frameEnd > riSize` to `frameEnd >= riSize`
made `gen.sh` exit 1, and with the snapshot regenerated `lake build
PqGoose.Process` exited 1 at the forwarding hop's bounds. Removing
`translate_types` from `chacha20.toml` made `gen.sh` exit 1 on the `sorry`
check. All three changes were reverted.

Measured on 2026-12-08 on 16 cores, from an empty `.lake`: `lake update`
took 32.9 s, and `lake build` took 3:25.6 of wall time for 2,221 jobs, at
the first commit of this layout. The current build is 4,277 jobs, because
the proofs now import Perennial's `errors`, `encoding/binary`, `fmt` and
`sync` proofs; its time from empty was not measured again.
`.lake` is then 959 MB: Perennial 397 MB, iris-lean 370 MB, batteries 151 MB,
Qq 25 MB, each including its Git checkout and build output. Before the build,
the checkouts alone were 72 MB. The model's own `.lake`, which the path
dependency builds into, was 11 MB.

## Next steps, in order

1. Translate `Params.Validate` and prove `ValidateContract` for it. With
   the bound `Validate` has had since 2026-12-09, that should let `hbound`
   be derived instead of assumed; this has not been tried.
2. Remove `hArr`: prove array equality from Perennial's semantics if a later
   Perennial has the rule, or change the test to one Perennial can step.
3. Write contracts for `kem.Encapsulate` and `io.ReadFull`, translate
   `NewPacket`, and prove `NewPacketSpec` in a stronger form, using
   `wpGenerateFiller_model`. With `wpProcess` that would give the model's
   round trip (P1) for the Go code.
4. Translate `Router.Process` and `MemoryReplayLog` and state the replay
   log as an interface contract.
