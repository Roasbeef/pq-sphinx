# Lean model of the lattice KEM arithmetic

The `PqKaiburr` library is a hand-written Lean 4 model of the integer
arithmetic in `kem/lattice.go`: the field operations, compression, the two
noise samplers' per-coefficient maps, and bit packing. It proves that these
compute what FIPS 203 and the Kaiburr paper say they compute, for every input
in a stated range. These are statements about arithmetic. They say nothing
about the security of ML-KEM or Kaiburr, and nothing here is a proof that
either scheme is secure.

It lives in the same lake project as the packet model (`../README.md`) and
shares its toolchain and its rule of no dependencies.

## Building

```bash
make lean
```

`PqKaiburr` is one of the project's default targets, so `make lean` (which
runs `lake build` in `docs/formal/lean`) checks it. On 2026-12-05,
`make lean` with the `PqKaiburr` modules rebuilt from scratch and the packet
modules already built took 5.46 s of wall time and exited 0. The slowest
module, `Field.lean`, took 2.7 s.

No proof is left open, none uses compiled evaluation or `bv_decide`, and the
library declares no axioms of its own. `PqKaiburr/Axioms.lean` runs
`#print axioms` on the main theorems, and the build log shows each one
depending on at most `propext`, `Classical.choice` and `Quot.sound`. Proofs that check finitely many cases
use `decide`, which the kernel evaluates. The rest use `omega`, `grind` and
induction.

## How the model is written

Go's `uint16`, `uint32` and `uint64` are Lean's `UInt16`, `UInt32` and
`UInt64`, whose operations wrap exactly as Go's do. `fieldElement` is
`UInt16`. Each Go conversion is the matching `toUInt16`, `toUInt32` or
`toUInt64`, and each function keeps the Go operation order. Theorems are
stated on `toNat` of results, with q written as the literal 3329.

The bit count `d` is an `int` in Go and a `Nat` here, converted where Go
converts it implicitly in a shift. Lean takes a shift count modulo the width
and Go does not, so the model matches Go only for counts below the width;
every theorem's hypotheses keep the counts there. Go's untyped constant 1 in
`1<<d - 1` and `1<<(d-1)` takes its type from the surrounding expression
(`uint16` and `uint32`), and the model writes those types out.

## What is modelled

| Lean | Go | Notes |
|---|---|---|
| `feReduceOnce`, `feAdd`, `feSub`, `feReduce`, `feMul`, `feAddMul` | the same names | Exact transcriptions. |
| `addMulPair`, `accumulate` | one index `i` of `addMulNTT`, repeated over a module | `accumulate` is a list of `(f, g)` coefficient pairs, one per module entry, so its length is the rank. |
| `fePow17`, `bitRev7`, `zeta`, `gamma` | the `zetas`, `gammas` initializer | Entry `i` as the initializer computes it. |
| `compress`, `decompress` | the same names | |
| `bitAt` | `bitAt` | |
| `kaiburrCoeff`, `kaiburrSample` | the loop body of `kaiburrNoise(t)`, and the loop | `kaiburrCoeff` reads its bits from a function `bit`, where `bit j` is `bitAt(buf, b+j)`. |
| `cbd2Coeff`, `cbd2Sample` | the loop body of `cbd2`, and the loop | As above. |
| `flush`, `packLoop`, `packBits` | `packBits` | `flush` is the inner `for n >= 8` loop. |
| `fill`, `unpackLoop`, `unpackBits` | `unpackBits` | `fill` is the inner `for n < d` loop. |

Files: `Field.lean` (field arithmetic, accumulation, roots), `Compress.lean`,
`Noise.lean`, `Pack.lean`, and `Axioms.lean` (the axiom report).

## What is abstracted

- **Arrays are lists.** `packBits` and `unpackBits` take a list of any length
  where Go takes a `[256]uint16`, and `unpackBits` takes the count.
- **Reads past the end.** `bitAt` and `fill` read a zero byte past the end of
  their buffer, where Go would panic. No theorem shows that the Go code's
  reads stay in range; `unpackBits_spec` holds either way, because the bytes
  past the end of a buffer are zero in its number too.
- **Sampler input.** The noise theorems are about one coefficient as a
  function of its `t` input bits, for every assignment of them. That the
  bits come from SHAKE-256 and are uniform is not modelled.
- **The polynomial operations** (`ntt`, `invNTT`, `polyAdd`, `encodePoly`,
  `decodePoly`) and everything above them are not modelled.

## What is proven

Every theorem below is checked by `lake build`. Each holds for every input in
the stated range, not for samples.

| Area | Theorem | Statement |
|---|---|---|
| Reduce once | `feReduceOnce_spec`, `feReduceOnce_reduced` | For `a < 2q`, the result is `a mod q`, so it is below q. |
| Barrett | `barrett_bound` | For `a < 2q^2`, `floor(a * 5039 / 2^24) * q ≤ a` and the remainder is below `2q`. |
| Barrett | `feReduce_remainder`, `feReduce_spec`, `feReduce_reduced` | For `a < 2q^2`, no `uint64`, `uint32` or `uint16` step wraps, and `feReduce a = a mod q`. |
| Add | `feAdd_noOverflow`, `feAdd_spec`, `feAdd_reduced` | On reduced inputs the `uint16` sum does not wrap and the result is `(a + b) mod q`. |
| Subtract | `feSub_noOverflow`, `feSub_spec`, `feSub_reduced` | On reduced inputs `a - b + q` as `uint16` equals the integer `a - b + q` (the inner subtraction wraps when `a < b` and the addition wraps back), and the result is `(a - b) mod q` as an integer. |
| Multiply | `feMul_noOverflow`, `feMul_spec`, `feMul_reduced` | On reduced inputs the `uint32` product does not wrap and the result is `a * b mod q`. |
| Multiply-add | `feAddMul_noOverflow`, `feAddMul_spec`, `feAddMul_reduced` | On reduced inputs neither `uint32` product nor their sum wraps, the sum is below `2q^2`, and the result is `(a*b + c*d) mod q`. |
| Accumulation | `addMulPair_spec`, `accumulate_spec` | On reduced inputs, one `addMulNTT` step leaves the accumulator reduced and equal to the base-case product added modulo q, and so does accumulation over a module of any rank. |
| Roots | `fePow17_spec`, `zeta_gamma_spec` | The initializer's `pow(e)` is `17^e mod q`, so `zetas[i] = 17^BitRev7(i) mod q` and `gammas[i] = 17^(2*BitRev7(i)+1) mod q`. |
| Roots | `bitRev7_involutive`, `zeta_examples` | `bitRev7` is its own inverse on `[0, 128)`. `zetas[1] = 1729` and `zetas[127] = 2154`, by evaluation. |
| Roots | `seventeen_primitive`, `inv128` | `17^256 mod q = 1` and `17^k mod q ≠ 1` for `0 < k < 256`. `3303 * 128 mod q = 1`. |
| Compress | `magic_div` | `floor(D * 20642679 / 2^36) = floor(D / q)` for every `D < 2^25`. |
| Compress | `compress_spec`, `compress_round` | For every reduced `x` and `1 ≤ d ≤ 11`, `compress x d = floor((2^d * x + floor(q/2)) / q) mod 2^d`, no `uint64` step wraps, and that formula is `2^d * x / q` rounded to nearest with ties up. |
| Decompress | `decompress_spec` | For `1 ≤ d ≤ 11` and `y < 2^d`, `decompress y d = floor((q * y + 2^(d-1)) / 2^d)` and the result is reduced. |
| One bit | `compress_one_iff`, `compress_one_nearest`, `compress_one_bit` | `compress x 1 = 1` exactly when `833 ≤ x ≤ 2496`, which is exactly when `x` is strictly closer to `q/2` than to 0 and to q; otherwise it is 0. |
| One bit | `decompress_one`, `compress_decompress_one` | `decompress b 1 = 1665 * b`, and `compress (decompress b 1) 1 = b` for a bit `b`. |
| Decoding margin | `compress_decompress_noise`, `compress_decompress_noise_tight` | For a bit `b` and an integer error `e` with `-832 ≤ e ≤ 831`, compressing `(decompress b 1 + e) mod q` to one bit returns `b`. An error of 832 on the bit 1, or -833 on either bit, flips it. |
| Bit reader | `bitAt_spec` | `bitAt buf i` is bit `i mod 8` of byte `i / 8`, least significant first. |
| Kaiburr noise | `select_spec`, `kaiburrCoeff_spec`, `kaiburrSample_spec` | For every `t ≥ 2` and every assignment of bits, the loop body, including its branchless masked select, outputs the field element of `(2*a_t - 1) * (1 - a_1 + 2 * a_1*...*a_(t-1))`. Every coefficient of `kaiburrSample` is that formula of its `t` bits of the buffer. |
| Kaiburr noise | `kaiburrFormula_range` | For every `t ≥ 2`, the formula is in `{-2, ..., 2}`. |
| Kaiburr noise | `kaiburr_distribution_4`, `_6`, `_8` | Over all `2^t` inputs, for `t` = 4, 6, 8: one gives +2, one gives -2, `2^(t-2)` give +1, `2^(t-2)` give -1, and the remaining `2^(t-1) - 2` give 0. Stated for the Go loop body (as field elements 2, q-2, 1, q-1, 0) and for the formula. |
| cbd2 | `cbd2Coeff_spec` | The loop body is `(a_0 + a_1 - a_2 - a_3) mod q`. |
| cbd2 | `kaiburr4_perm_cbd2` | Over all 16 inputs, `kaiburrCoeff 4` and `cbd2Coeff` produce the same multiset of field elements. |
| Packing | `packBits_spec`, `unpackBits_spec` | Packing values below `2^d` writes the little-endian bytes of the number whose base `2^d` digits they are; unpacking reads those digits back. |
| Packing | `unpackBits_packBits`, `unpackBits_packBits_256` | For every `1 ≤ d ≤ 12` and every list of values below `2^d` whose bit count is a multiple of 8, unpacking what was packed returns the list. In particular for 256 values at d = 1, 4, 5, 10, 11, 12. |
| Packing | `packBits_append`, `unpackBits_packBits_slice` | `packBits` leaves the bytes already in its buffer alone, and the round trip holds when the polynomial is packed onto the end of other bytes and unpacked from its offset with more bytes after it, as `encrypt` and `decrypt` use it. |
| Packing | `packBits_unmasked` | `packBits` does not mask its inputs to `d` bits (see below). |

`TestFieldReduce` and `TestCompress` in `kem/lattice_test.go` already run the
Go `feReduce`, `feReduceOnce`, `compress` and `decompress` on every input in
these ranges, so for those functions the Lean theorems add a reason rather
than more coverage. What the tests do not cover is the overflow facts, the
accumulation at an arbitrary rank, the noise formula for every `t ≥ 2`, and
the packing round trip on every input rather than one per width.

## Findings

No theorem attempted here turned out false of the code as written.

- `packBits`'s comment said it appends "the low d bits of each value", but
  it ORs the whole value in, so a value at or above `2^d` corrupts the next
  one. `packBits_unmasked` shows `packBits [] [2, 0, 0, 0, 0, 0, 0, 0] 1`
  is `[2]` where the low bits would give `[0]`. The callers pass only values
  below `2^d`: `compress` masks its output, and at `d = 12` `encodePoly`
  passes reduced coefficients, which are below `2^12`. So the comment
  overstated and the encoding was never wrong. The comment has since been
  corrected to state the precondition.
- The one-bit decoding margin is asymmetric. Since 1 decompresses to 1665
  rather than to `q/2 = 1664.5`, an error up to 832 in either direction
  preserves the bit 0, but the bit 1 survives only `[-832, 831]`.

## What is not proven

- **The model is a transcription, not an extraction.** Nothing connects it
  to the Go source mechanically. A later change to `lattice.go` can leave it
  stale, and nothing in the build would notice.
- **The transform.** `ntt`, `invNTT`, `invNTT(ntt(f)) = f`, and that
  `addMulNTT` is multiplication in the ring were not attempted. Without
  Mathlib this needs polynomial algebra modulo q that the project does not
  have. `TestNTT` checks them on 20 random polynomials.
- **Security and correctness of the KEM.** Nothing about IND-CCA security,
  the decryption-failure probability of any parameter set, the
  Fujisaki-Okamoto transform, implicit rejection, or that decapsulation
  recovers the encapsulated secret.
- **Constant time.** The model says nothing about timing. That the select in
  `kaiburrCoeff` is branch-free is a property of the Go source, not of
  anything proven here.
- **Hashing and sampling.** SHAKE-128, SHAKE-256, SHA3, `sampleUniform`'s
  rejection sampling of the matrix, and the uniformity of the noise input
  bits are not modelled.
- **The rest of the code.** `encodePoly`, `decodePoly` and its canonical
  check, `DeriveKeyPair`, `ParsePublicKey`, `encrypt`, `decrypt`,
  `Encapsulate` and `Decapsulate` are not modelled.
