# Vector experiment on the lattice arithmetic, 2026-12-05

An experiment, not code in the tree. The owner asked whether Go's new SIMD
support speeds up the lattice code. The code below was written in a scratch
copy of the tree at `12ec273` and run on the benchmark host of
`2026-12-05-benchmarks.md` (13th Gen Intel Core i9-13900K, linux/amd64,
Go 1.27.3). `simd/archsimd` is experimental in that release: it exists only
with `GOEXPERIMENT=simd` and only on amd64, as `go doc simd/archsimd` on the
host states.

## What was built

`ntt`, `invNTT` and `addMulNTT` on 16 lanes of 16 bits (AVX2), with signed
Montgomery multiplication, behind the build tag `goexperiment.simd && amd64`.
The transform's layers of length 4 and 2 stay scalar. Every routine leaves
its output fully reduced, as the scalar code does. The samplers, the packing
and Keccak are untouched.

## What was checked

With `GOEXPERIMENT=simd` on the host: `go test ./...` passes, including
`TestGenericMatchesMLKEM` (circl and `crypto/mlkem`),
`TestKaiburrMatchesReference`, `TestVectors`, and a new
`TestVectorMatchesScalar` that compares the three vector routines with the
scalar ones on 20,000 polynomials, random and at the edges of the range.
Not checked: constant-time behavior, and the Lean model, which describes
the scalar code only.

## First run: the vector code without clearing the upper bits

Medians of five, microseconds. The KEM benchmarks got faster and every hop
got several times slower, the pattern the first benchmark run showed under
circl. Benchmarks of schemes with no lattice KEM slowed down as well, since
they run later in the same process.

| Benchmark | Scalar, same session | Vector, upper bits not cleared |
|---|---:|---:|
| Process/ML-KEM-512 | 140.5 | 1,043.0 |
| Process/ML-KEM-768 | 177.3 | 1,390.0 |
| Process/ML-KEM-1024 | 228.2 | 1,904.5 |
| Process/Kaiburr-1792 | 471.6 | 3,642.6 |
| Process/Kaiburr-4608 | 1,162.3 | 3,988.1 |
| Process/Kaiburr-6144 | 1,827.7 | 4,462.6 |
| Process/DHKEM-secp256k1 | 128.1 | 286.3 |
| Process/DHKEM-secp384k1 | 87.0 | 88.4 |
| Process/DHKEM-secp256k1+ML-KEM-768 | 298.8 | 1,706.6 |
| Process/DHKEM-secp384k1+ML-KEM-768 | 250.6 | 1,672.3 |
| Process/DHKEM-secp384k1+ML-KEM-1024 | 332.6 | 2,264.7 |
| KEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate | 188.8 | 322.8 |
| KEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate | 140.4 | 274.4 |
| KEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate | 170.0 | 347.7 |

Adding `archsimd.ClearAVXUpperBits()` (the VZEROUPPER instruction) at the
end of each of the three vector routines removed the slowdown; the second
run below has it.

## Second run: with the upper bits cleared

Both passes were made back to back,
`taskset -c 0-15 go test -run xxx -bench . -count 5 ./...`, first without
and then with `GOEXPERIMENT=simd`. The host's load average was about 2
throughout, and the scalar pass reads higher than the run recorded in
`2026-12-05-benchmarks-after-switch.md` (for example 173.1 against 129.7
for a hop under ML-KEM-768), so only the two columns of this table should
be compared with each other. Medians of five, microseconds.

| Benchmark | Scalar | Vector | Ratio |
|---|---:|---:|---:|
| NewPacket/ML-KEM-512 | 719.5 | 716.1 | 1.00 |
| NewPacket/ML-KEM-768 | 991.6 | 1,069.8 | 1.08 |
| NewPacket/ML-KEM-1024 | 1,543.9 | 1,521.0 | 0.99 |
| NewPacket/Kaiburr-1792 | 3,159.4 | 3,268.9 | 1.03 |
| NewPacket/Kaiburr-4608 | 6,245.7 | 5,520.0 | 0.88 |
| NewPacket/Kaiburr-6144 | 9,062.9 | 7,413.4 | 0.82 |
| NewPacket/DHKEM-secp256k1 | 829.5 | 827.5 | 1.00 |
| NewPacket/DHKEM-secp384k1 | 610.0 | 610.1 | 1.00 |
| NewPacket/DHKEM-secp256k1+ML-KEM-768 | 1,562.7 | 1,524.7 | 0.98 |
| NewPacket/DHKEM-secp384k1+ML-KEM-768 | 1,391.8 | 1,354.5 | 0.97 |
| NewPacket/DHKEM-secp384k1+ML-KEM-1024 | 1,762.4 | 1,766.6 | 1.00 |
| Process/ML-KEM-512 | 126.8 | 113.9 | 0.90 |
| Process/ML-KEM-768 | 173.1 | 142.7 | 0.82 |
| Process/ML-KEM-1024 | 238.5 | 203.9 | 0.85 |
| Process/Kaiburr-1792 | 464.4 | 391.1 | 0.84 |
| Process/Kaiburr-4608 | 1,155.0 | 887.1 | 0.77 |
| Process/Kaiburr-6144 | 1,820.7 | 1,342.9 | 0.74 |
| Process/DHKEM-secp256k1 | 127.8 | 283.8 | 2.22 |
| Process/DHKEM-secp384k1 | 87.0 | 87.5 | 1.01 |
| Process/DHKEM-secp256k1+ML-KEM-768 | 288.7 | 267.1 | 0.93 |
| Process/DHKEM-secp384k1+ML-KEM-768 | 251.7 | 233.0 | 0.93 |
| Process/DHKEM-secp384k1+ML-KEM-1024 | 352.0 | 302.3 | 0.86 |
| KEM/ML-KEM-512/DeriveKeyPair | 27.5 | 20.3 | 0.74 |
| KEM/ML-KEM-512/Encapsulate | 31.4 | 20.3 | 0.65 |
| KEM/ML-KEM-512/Decapsulate | 44.4 | 27.5 | 0.62 |
| KEM/ML-KEM-768/DeriveKeyPair | 42.5 | 29.9 | 0.70 |
| KEM/ML-KEM-768/Encapsulate | 47.5 | 30.4 | 0.64 |
| KEM/ML-KEM-768/Decapsulate | 65.0 | 40.0 | 0.62 |
| KEM/ML-KEM-1024/DeriveKeyPair | 63.1 | 42.7 | 0.68 |
| KEM/ML-KEM-1024/Encapsulate | 68.3 | 43.1 | 0.63 |
| KEM/ML-KEM-1024/Decapsulate | 90.8 | 55.1 | 0.61 |
| KEM/Kaiburr-1792/DeriveKeyPair | 161.7 | 111.9 | 0.69 |
| KEM/Kaiburr-1792/Encapsulate | 166.2 | 109.2 | 0.66 |
| KEM/Kaiburr-1792/Decapsulate | 203.7 | 130.7 | 0.64 |
| KEM/Kaiburr-4608/DeriveKeyPair | 893.8 | 647.1 | 0.72 |
| KEM/Kaiburr-4608/Encapsulate | 898.8 | 639.2 | 0.71 |
| KEM/Kaiburr-4608/Decapsulate | 990.2 | 690.4 | 0.70 |
| KEM/Kaiburr-6144/DeriveKeyPair | 1,555.2 | 1,134.4 | 0.73 |
| KEM/Kaiburr-6144/Encapsulate | 1,556.5 | 1,119.7 | 0.72 |
| KEM/Kaiburr-6144/Decapsulate | 1,677.7 | 1,183.5 | 0.71 |
| KEM/DHKEM-secp256k1/DeriveKeyPair | 29.9 | 30.0 | 1.00 |
| KEM/DHKEM-secp256k1/Encapsulate | 154.1 | 154.2 | 1.00 |
| KEM/DHKEM-secp256k1/Decapsulate | 116.1 | 116.0 | 1.00 |
| KEM/DHKEM-secp384k1/DeriveKeyPair | 30.4 | 30.3 | 1.00 |
| KEM/DHKEM-secp384k1/Encapsulate | 102.3 | 102.4 | 1.00 |
| KEM/DHKEM-secp384k1/Decapsulate | 72.1 | 72.2 | 1.00 |
| KEM/DHKEM-secp256k1+ML-KEM-768/DeriveKeyPair | 74.7 | 62.9 | 0.84 |
| KEM/DHKEM-secp256k1+ML-KEM-768/Encapsulate | 199.1 | 180.6 | 0.91 |
| KEM/DHKEM-secp256k1+ML-KEM-768/Decapsulate | 189.0 | 162.9 | 0.86 |
| KEM/DHKEM-secp384k1+ML-KEM-768/DeriveKeyPair | 74.8 | 61.6 | 0.82 |
| KEM/DHKEM-secp384k1+ML-KEM-768/Encapsulate | 155.7 | 137.3 | 0.88 |
| KEM/DHKEM-secp384k1+ML-KEM-768/Decapsulate | 140.4 | 114.5 | 0.82 |
| KEM/DHKEM-secp384k1+ML-KEM-1024/DeriveKeyPair | 96.7 | 78.1 | 0.81 |
| KEM/DHKEM-secp384k1+ML-KEM-1024/Encapsulate | 176.8 | 151.3 | 0.86 |
| KEM/DHKEM-secp384k1+ML-KEM-1024/Decapsulate | 170.3 | 134.6 | 0.79 |

## The experiment flag alone slows one benchmark

`Process/DHKEM-secp256k1` has no lattice KEM in it and is 2.2 times slower
in the vector column. Run alone, three passes each, on the scratch copy and
then on a tree without the vector code:

```text
scratch copy, GOEXPERIMENT unset:   128689  129011  129452 ns/op
scratch copy, GOEXPERIMENT=simd:    275342  305632  281314 ns/op
tree without vector code, simd on:  184061  294373  276445 ns/op
```

So the flag itself does this, without any code of this repository using
the package. The cause was not looked for.

## The code

Changes to `kem/lattice.go` (the three scalar routines are renamed, nothing
else):

```diff
--- kem/lattice.go	2026-12-05 20:20:09
+++ /private/tmp/claude-501/s/475449940160/scratchpad/simd/kem/lattice.go	2026-12-05 20:21:18
@@ -110,7 +110,7 @@
 }()
 
 // ntt maps a polynomial to the NTT domain in place (FIPS 203, algorithm 9).
-func ntt(f *poly) {
+func nttGeneric(f *poly) {
 	k := 1
 	for length := 128; length >= 2; length /= 2 {
 		for start := 0; start < latticeN; start += 2 * length {
@@ -127,7 +127,7 @@
 
 // invNTT maps a polynomial back to the coefficient domain in place (FIPS 203,
 // algorithm 10).
-func invNTT(f *poly) {
+func invNTTGeneric(f *poly) {
 	k := 127
 	for length := 2; length <= 128; length *= 2 {
 		for start := 0; start < latticeN; start += 2 * length {
@@ -151,7 +151,7 @@
 // algorithms 11 and 12). Every term is reduced as it is added, so the sum
 // stays reduced at any rank. Implementations that accumulate unreduced
 // products overflow above rank 4.
-func addMulNTT(acc, f, g *poly) {
+func addMulNTTGeneric(acc, f, g *poly) {
 	for i := range 128 {
 		a0, a1 := f[2*i], f[2*i+1]
 		b0, b1 := g[2*i], g[2*i+1]
```

`kem/lattice_dispatch.go`:

```go
//go:build !(goexperiment.simd && amd64)

package kem

// ntt is the scalar transform on builds without the vector code.
func ntt(f *poly) { nttGeneric(f) }

// invNTT is the scalar inverse transform on builds without the vector code.
func invNTT(f *poly) { invNTTGeneric(f) }

// addMulNTT is the scalar multiply-accumulate on builds without the vector
// code.
func addMulNTT(acc, f, g *poly) { addMulNTTGeneric(acc, f, g) }
```

`kem/lattice_simd_amd64.go`:

```go
//go:build goexperiment.simd && amd64

package kem

import (
	"simd/archsimd"
	"unsafe"
)

// The vector code holds coefficients as signed 16-bit lanes and multiplies
// with signed Montgomery reduction, R = 2^16. Every function leaves its
// output fully reduced, in [0, q), which is the invariant the scalar code
// keeps.

// useAVX2 says whether the vector path can run on this machine.
var useAVX2 = archsimd.X86.AVX2()

// montQInv is q^-1 modulo 2^16, as a signed value.
const montQInv = -3327

// montCentered returns the representative of x modulo q in (-q/2, q/2].
func montCentered(x uint32) int16 {
	x %= latticeQ
	if x > latticeQ/2 {
		return int16(int32(x) - latticeQ)
	}

	return int16(x)
}

// mulQInv returns b * q^-1 modulo 2^16.
func mulQInv(b int16) int16 {
	return int16(uint16(b) * 62209)
}

// zetaMont holds zetas[k] * R, and zetaMontQ the same times q^-1 mod 2^16.
// baseMont holds, for each pair i, the lanes (R, gammas[i] * R), and
// baseMontQ the same times q^-1. All are built from the scalar tables.
var zetaMont, zetaMontQ [128]int16
var baseMont, baseMontQ [256]int16

func init() {
	const r = 1 << 16 % latticeQ

	for k := range 128 {
		zetaMont[k] = montCentered(uint32(zetas[k]) * r)
		zetaMontQ[k] = mulQInv(zetaMont[k])

		baseMont[2*k] = montCentered(r)
		baseMont[2*k+1] = montCentered(uint32(gammas[k]) * r)
		baseMontQ[2*k] = mulQInv(baseMont[2*k])
		baseMontQ[2*k+1] = mulQInv(baseMont[2*k+1])
	}
}

func ld16(f *poly, i int) archsimd.Int16x16 {
	return archsimd.LoadInt16x16Array((*[16]int16)(unsafe.Pointer(&f[i])))
}

func st16(f *poly, i int, v archsimd.Int16x16) {
	v.StoreArray((*[16]int16)(unsafe.Pointer(&f[i])))
}

func ld8(f *poly, i int) archsimd.Int16x8 {
	return archsimd.LoadInt16x8Array((*[8]int16)(unsafe.Pointer(&f[i])))
}

func st8(f *poly, i int, v archsimd.Int16x8) {
	v.StoreArray((*[8]int16)(unsafe.Pointer(&f[i])))
}

// montC returns a * b / R for a constant b, given b and b * q^-1. The result
// is in (-q, q).
func montC(a, b, bq, q archsimd.Int16x16) archsimd.Int16x16 {
	return a.MulHigh(b).Sub(a.Mul(bq).MulHigh(q))
}

// montC8 is montC on eight lanes.
func montC8(a, b, bq, q archsimd.Int16x8) archsimd.Int16x8 {
	return a.MulHigh(b).Sub(a.Mul(bq).MulHigh(q))
}

// montV returns a * b / R for two variable inputs.
func montV(a, b, qinv, q archsimd.Int16x16) archsimd.Int16x16 {
	return a.MulHigh(b).Sub(a.Mul(b).Mul(qinv).MulHigh(q))
}

// addQIfNeg maps (-q, q) to [0, q): for a negative lane x + q is the smaller
// unsigned value.
func addQIfNeg(x, q archsimd.Int16x16) archsimd.Int16x16 {
	return x.AsUint16x16().Min(x.Add(q).AsUint16x16()).AsInt16x16()
}

// subQIfGe maps [0, 2q) to [0, q): for a lane below q, x - q wraps to a large
// unsigned value.
func subQIfGe(x, q archsimd.Int16x16) archsimd.Int16x16 {
	return x.AsUint16x16().Min(x.Sub(q).AsUint16x16()).AsInt16x16()
}

func addQIfNeg8(x, q archsimd.Int16x8) archsimd.Int16x8 {
	return x.AsUint16x8().Min(x.Add(q).AsUint16x8()).AsInt16x8()
}

func subQIfGe8(x, q archsimd.Int16x8) archsimd.Int16x8 {
	return x.AsUint16x8().Min(x.Sub(q).AsUint16x8()).AsInt16x8()
}

// ntt maps a polynomial to the NTT domain in place.
func ntt(f *poly) {
	if !useAVX2 {
		nttGeneric(f)
		return
	}

	q := archsimd.BroadcastInt16x16(latticeQ)

	k := 1
	for length := 128; length >= 16; length /= 2 {
		for start := 0; start < latticeN; start += 2 * length {
			z := archsimd.BroadcastInt16x16(zetaMont[k])
			zq := archsimd.BroadcastInt16x16(zetaMontQ[k])
			k++
			for j := start; j < start+length; j += 16 {
				a := ld16(f, j)
				t := montC(ld16(f, j+length), z, zq, q)

				st16(f, j, subQIfGe(addQIfNeg(a.Add(t), q), q))
				st16(f, j+length, subQIfGe(addQIfNeg(a.Sub(t), q), q))
			}
		}
	}

	q8 := archsimd.BroadcastInt16x8(latticeQ)
	for start := 0; start < latticeN; start += 16 {
		z := archsimd.BroadcastInt16x8(zetaMont[k])
		zq := archsimd.BroadcastInt16x8(zetaMontQ[k])
		k++

		a := ld8(f, start)
		t := montC8(ld8(f, start+8), z, zq, q8)

		st8(f, start, subQIfGe8(addQIfNeg8(a.Add(t), q8), q8))
		st8(f, start+8, subQIfGe8(addQIfNeg8(a.Sub(t), q8), q8))
	}

	for length := 4; length >= 2; length /= 2 {
		for start := 0; start < latticeN; start += 2 * length {
			zeta := zetas[k]
			k++
			for j := start; j < start+length; j++ {
				t := feMul(zeta, f[j+length])
				f[j+length] = feSub(f[j], t)
				f[j] = feAdd(f[j], t)
			}
		}
	}

	archsimd.ClearAVXUpperBits()
}

// invNTT maps a polynomial back to the coefficient domain in place.
func invNTT(f *poly) {
	if !useAVX2 {
		invNTTGeneric(f)
		return
	}

	k := 127
	for length := 2; length <= 4; length *= 2 {
		for start := 0; start < latticeN; start += 2 * length {
			zeta := zetas[k]
			k--
			for j := start; j < start+length; j++ {
				t := f[j]
				f[j] = feAdd(t, f[j+length])
				f[j+length] = feMul(zeta, feSub(f[j+length], t))
			}
		}
	}

	q8 := archsimd.BroadcastInt16x8(latticeQ)
	for start := 0; start < latticeN; start += 16 {
		z := archsimd.BroadcastInt16x8(zetaMont[k])
		zq := archsimd.BroadcastInt16x8(zetaMontQ[k])
		k--

		t := ld8(f, start)
		b := ld8(f, start+8)

		st8(f, start, subQIfGe8(t.Add(b), q8))
		st8(f, start+8, addQIfNeg8(montC8(b.Sub(t), z, zq, q8), q8))
	}

	q := archsimd.BroadcastInt16x16(latticeQ)
	for length := 16; length <= 128; length *= 2 {
		for start := 0; start < latticeN; start += 2 * length {
			z := archsimd.BroadcastInt16x16(zetaMont[k])
			zq := archsimd.BroadcastInt16x16(zetaMontQ[k])
			k--
			for j := start; j < start+length; j += 16 {
				t := ld16(f, j)
				b := ld16(f, j+length)

				st16(f, j, subQIfGe(t.Add(b), q))
				st16(f, j+length, addQIfNeg(
					montC(b.Sub(t), z, zq, q), q,
				))
			}
		}
	}

	// 3303 is the inverse of 128 modulo q.
	c := montCentered(3303 * (1 << 16 % latticeQ))
	s := archsimd.BroadcastInt16x16(c)
	sq := archsimd.BroadcastInt16x16(mulQInv(c))
	for j := 0; j < latticeN; j += 16 {
		st16(f, j, addQIfNeg(montC(ld16(f, j), s, sq, q), q))
	}

	archsimd.ClearAVXUpperBits()
}

// swapPairs exchanges the two lanes of every pair.
func swapPairs(x archsimd.Int16x16) archsimd.Int16x16 {
	w := x.AsUint32x8()

	return w.ShiftAllLeft(16).Or(w.ShiftAllRight(16)).AsInt16x16()
}

// addMulNTT adds the product of two NTT-domain polynomials to acc.
func addMulNTT(acc, f, g *poly) {
	if !useAVX2 {
		addMulNTTGeneric(acc, f, g)
		return
	}

	const r2 = (1 << 16 % latticeQ) * (1 << 16 % latticeQ)

	q := archsimd.BroadcastInt16x16(latticeQ)
	qinv := archsimd.BroadcastInt16x16(montQInv)
	rr := archsimd.BroadcastInt16x16(montCentered(r2))
	rrq := archsimd.BroadcastInt16x16(mulQInv(montCentered(r2)))
	even := archsimd.BroadcastUint32x8(0x0000ffff).AsInt16x16()
	odd := archsimd.BroadcastUint32x8(0xffff0000).AsInt16x16()
	twoQ := archsimd.BroadcastInt16x16(2 * latticeQ)
	fourQ := archsimd.BroadcastInt16x16(4 * latticeQ)

	for j := 0; j < latticeN; j += 16 {
		// a holds f times R, so that the products below come out
		// without a Montgomery factor.
		a := montC(ld16(f, j), rr, rrq, q)
		b := ld16(g, j)

		// p is (a0*b0, a1*b1) and x is (a0*b1, a1*b0).
		p := montV(a, b, qinv, q)
		x := montV(a, swapPairs(b), qinv, q)

		// pg is (a0*b0, a1*b1*gamma).
		gm := archsimd.LoadInt16x16Array(
			(*[16]int16)(unsafe.Pointer(&baseMont[j])),
		)
		gmq := archsimd.LoadInt16x16Array(
			(*[16]int16)(unsafe.Pointer(&baseMontQ[j])),
		)
		pg := montC(p, gm, gmq, q)

		// Both lanes of c0 hold the even output and both lanes of c1
		// the odd one, each in (-2q, 2q).
		c0 := pg.Add(swapPairs(pg))
		c1 := x.Add(swapPairs(x))
		c := c0.And(even).Or(c1.And(odd))

		// v is in (0, 5q), which fits in 16 bits.
		v := c.Add(twoQ).Add(ld16(acc, j))
		v = v.AsUint16x16().Min(v.Sub(fourQ).AsUint16x16()).AsInt16x16()
		v = v.AsUint16x16().Min(v.Sub(twoQ).AsUint16x16()).AsInt16x16()
		st16(acc, j, subQIfGe(v, q))
	}

	archsimd.ClearAVXUpperBits()
}
```

`kem/lattice_simd_amd64_test.go`:

```go
//go:build goexperiment.simd && amd64

package kem

import (
	"math/rand/v2"
	"testing"

	"github.com/stretchr/testify/require"
)

// TestVectorMatchesScalar checks the vector transform, its inverse and the
// multiply-accumulate against the scalar code, on random polynomials and on
// polynomials at the edges of the range.
func TestVectorMatchesScalar(t *testing.T) {
	require.True(t, useAVX2)

	rng := rand.New(rand.NewPCG(1, 2))
	fill := func(p *poly, mode int) {
		for i := range p {
			switch mode {
			case 0:
				p[i] = fieldElement(rng.IntN(latticeQ))
			case 1:
				p[i] = latticeQ - 1
			case 2:
				p[i] = 0
			default:
				p[i] = fieldElement(
					[]int{0, 1, latticeQ / 2, latticeQ/2 + 1,
						latticeQ - 1}[rng.IntN(5)],
				)
			}
		}
	}

	for i := range 20000 {
		var f, g, acc poly
		fill(&f, i%4)
		fill(&g, (i/4)%4)
		fill(&acc, (i/16)%4)

		a, b := f, f
		ntt(&a)
		nttGeneric(&b)
		require.Equal(t, b, a)

		a, b = f, f
		invNTT(&a)
		invNTTGeneric(&b)
		require.Equal(t, b, a)

		a, b = acc, acc
		addMulNTT(&a, &f, &g)
		addMulNTTGeneric(&b, &f, &g)
		require.Equal(t, b, a)
	}
}
```

