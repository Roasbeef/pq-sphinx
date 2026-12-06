package kem

import (
	"bytes"
	"crypto/mlkem"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"testing"

	"github.com/stretchr/testify/require"
	"golang.org/x/crypto/sha3"
)

// The generic implementation at the parameters of ML-KEM-768 and ML-KEM-1024.
// They exist only to be compared with implementations of the standard, which
// is the check that the code shared with the Kaiburr sets is right.
var (
	genericMLKEM768 = &latticeScheme{
		name: "generic ML-KEM-768", k: 3, noise: cbd2, du: 10, dv: 4,
	}
	genericMLKEM1024 = &latticeScheme{
		name: "generic ML-KEM-1024", k: 4, noise: cbd2, du: 11, dv: 5,
	}
)

// TestFieldReduce checks the Barrett reduction on every input it can be
// given, which is every value below 2q^2.
func TestFieldReduce(t *testing.T) {
	t.Parallel()

	for a := uint32(0); a < 2*latticeQ*latticeQ; a++ {
		if got := feReduce(a); uint32(got) != a%latticeQ {
			t.Fatalf("feReduce(%d) = %d", a, got)
		}
	}
	for a := uint16(0); a < 2*latticeQ; a++ {
		require.EqualValues(t, a%latticeQ, feReduceOnce(a))
	}
}

// TestCompress checks compression and decompression against the formulas of
// FIPS 203, section 4.2.1, evaluated with plain division, for every field
// element and every width in use.
func TestCompress(t *testing.T) {
	t.Parallel()

	for _, d := range []int{1, 4, 5, 10, 11} {
		for x := 0; x < latticeQ; x++ {
			want := ((x<<d + latticeQ/2) / latticeQ) % (1 << d)
			require.EqualValues(
				t, want, compress(fieldElement(x), d), "%d, %d", x, d,
			)
		}
		for y := 0; y < 1<<d; y++ {
			want := (y*latticeQ + 1<<(d-1)) >> d
			require.EqualValues(
				t, want, decompress(uint16(y), d), "%d, %d", y, d,
			)
		}
	}
}

// TestNTT checks that the inverse transform undoes the transform, and that
// multiplication in the NTT domain is multiplication in the ring, against a
// schoolbook product reduced modulo X^256 + 1.
func TestNTT(t *testing.T) {
	t.Parallel()

	// Uniform polynomials are easiest to get from the matrix sampler.
	var n byte
	random := func() poly {
		var f poly
		sampleUniform(&f, []byte("ntt"), n, 0)
		n++

		return f
	}

	for range 20 {
		f, g := random(), random()

		var want poly
		for i := range f {
			for j := range g {
				p := feMul(f[i], g[j])
				if i+j < latticeN {
					want[i+j] = feAdd(want[i+j], p)
				} else {
					k := i + j - latticeN
					want[k] = feSub(want[k], p)
				}
			}
		}

		fHat, gHat := f, g
		ntt(&fHat)
		ntt(&gHat)

		back := fHat
		invNTT(&back)
		require.Equal(t, f, back)

		var got poly
		addMulNTT(&got, &fHat, &gHat)
		invNTT(&got)
		require.Equal(t, want, got)
	}
}

// TestBitPacking checks that every width round-trips, and pins the bit order
// of the 12-bit encoding on a small example.
func TestBitPacking(t *testing.T) {
	t.Parallel()

	for _, d := range []int{1, 4, 5, 10, 11, 12} {
		var in, out [latticeN]uint16
		for i := range in {
			in[i] = uint16(uint32(i)*2654435761>>7) & (1<<d - 1)
		}
		b := packBits(nil, &in, d)
		require.Len(t, b, d*latticeN/8)
		unpackBits(&out, b, d)
		require.Equal(t, in, out, "%d bits", d)
	}

	// 0x123 then 0xabc is 23 c1 ab: the low byte of the first value, then
	// its high nibble below the low nibble of the second.
	var in [latticeN]uint16
	in[0], in[1] = 0x123, 0xabc
	require.Equal(t, []byte{0x23, 0xc1, 0xab}, packBits(nil, &in, 12)[:3])
}

// TestGenericMatchesMLKEM checks the generic implementation, at the
// parameters of ML-KEM-768 and ML-KEM-1024, against circl and against the
// standard library: the same seeds give the same public key, ciphertext and
// secret, and the same secret for ciphertexts that have to be rejected. This
// covers everything the Kaiburr sets use except their noise sampler and the
// uncompressed ciphertext encoding.
func TestGenericMatchesMLKEM(t *testing.T) {
	t.Parallel()

	pairs := []struct {
		generic *latticeScheme
		circl   Scheme
	}{
		{genericMLKEM768, MLKEM768},
		{genericMLKEM1024, MLKEM1024},
	}

	for _, p := range pairs {
		rng := seeded(p.generic.name)
		keySeed := make([]byte, p.generic.KeySeedSize())
		encSeed := make([]byte, p.generic.EncapSeedSize())

		require.Equal(t, p.circl.PublicKeySize(), p.generic.PublicKeySize())
		require.Equal(
			t, p.circl.CiphertextSize(), p.generic.CiphertextSize(),
		)

		for range 50 {
			rng.Read(keySeed)
			rng.Read(encSeed)

			sk, err := p.generic.DeriveKeyPair(keySeed)
			require.NoError(t, err)
			circlSK, err := p.circl.DeriveKeyPair(keySeed)
			require.NoError(t, err)
			require.Equal(
				t, circlSK.Public().Bytes(), sk.Public().Bytes(),
			)

			// Encapsulate to a key parsed from bytes, so that the
			// decoder is on the path too.
			pk, err := p.generic.ParsePublicKey(sk.Public().Bytes())
			require.NoError(t, err)
			ct, ss, err := p.generic.Encapsulate(pk, encSeed)
			require.NoError(t, err)
			circlCT, circlSS, err := p.circl.Encapsulate(
				circlSK.Public(), encSeed,
			)
			require.NoError(t, err)
			require.Equal(t, circlCT, ct)
			require.Equal(t, circlSS, ss)

			got, err := p.generic.Decapsulate(sk, ct)
			require.NoError(t, err)
			require.Equal(t, ss, got)

			// A ciphertext with one bit changed, and one that is
			// random bytes, are both rejected implicitly, and the
			// secret returned has to be the standard's.
			mauled := append([]byte(nil), ct...)
			mauled[len(mauled)/2] ^= 0x10
			random := make([]byte, len(ct))
			rng.Read(random)

			for _, bad := range [][]byte{mauled, random} {
				got, err := p.generic.Decapsulate(sk, bad)
				require.NoError(t, err)
				want, err := p.circl.Decapsulate(circlSK, bad)
				require.NoError(t, err)
				require.Equal(t, want, got)
				require.NotEqual(t, ss, got)
			}
		}
	}

	// And once against the standard library, which shares no code with
	// circl.
	rng := seeded("generic against stdlib")
	seed := make([]byte, mlkem.SeedSize)
	for range 10 {
		rng.Read(seed)

		sk, err := genericMLKEM768.DeriveKeyPair(seed)
		require.NoError(t, err)
		std, err := mlkem.NewDecapsulationKey768(seed)
		require.NoError(t, err)
		require.Equal(
			t, std.EncapsulationKey().Bytes(), sk.Public().Bytes(),
		)
		stdSS, stdCT := std.EncapsulationKey().Encapsulate()
		ss, err := genericMLKEM768.Decapsulate(sk, stdCT)
		require.NoError(t, err)
		require.Equal(t, stdSS, ss[:])

		sk, err = genericMLKEM1024.DeriveKeyPair(seed)
		require.NoError(t, err)
		std1024, err := mlkem.NewDecapsulationKey1024(seed)
		require.NoError(t, err)
		require.Equal(
			t, std1024.EncapsulationKey().Bytes(),
			sk.Public().Bytes(),
		)
		stdSS, stdCT = std1024.EncapsulationKey().Encapsulate()
		ss, err = genericMLKEM1024.Decapsulate(sk, stdCT)
		require.NoError(t, err)
		require.Equal(t, stdSS, ss[:])
	}
}

// centered maps a field element to its representative nearest zero.
func centered(x fieldElement) int {
	if x > latticeQ/2 {
		return int(x) - latticeQ
	}

	return int(x)
}

// TestKaiburrNoise checks the f(t) sampler two ways. Feeding it every t-bit
// pattern once must give exactly the distribution the paper defines. And a
// handful of patterns pin the map from bits to values, including the bit
// order, to the paper's formula.
func TestKaiburrNoise(t *testing.T) {
	t.Parallel()

	for _, bits := range []int{4, 6, 8} {
		sampler := kaiburrNoise(bits)
		require.Equal(t, bits, sampler.bits)

		// Lay out every pattern as consecutive t-bit fields, least
		// significant bit first, in polynomials of 256 coefficients.
		counts := make(map[int]int)
		total := 1 << bits
		for base := 0; base < total; base += latticeN {
			buf := make([]byte, bits*latticeN/8)
			for i := 0; i < latticeN; i++ {
				pattern := (base + i) % total
				for b := 0; b < bits; b++ {
					pos := i*bits + b
					buf[pos/8] |= byte(pattern>>b&1) << (pos % 8)
				}
			}

			var f poly
			sampler.sample(&f, buf)
			for i := 0; i < latticeN && base+i < total; i++ {
				pattern := base + i
				got := centered(f[i])
				counts[got]++

				// The paper's formula, evaluated directly.
				a1 := pattern & 1
				prod := 1
				for b := 0; b < bits-1; b++ {
					prod &= pattern >> b & 1
				}
				an := pattern >> (bits - 1) & 1
				want := (2*an - 1) * (1 - a1 + 2*prod)
				require.Equal(
					t, want, got, "t=%d pattern=%b", bits,
					pattern,
				)
			}
		}

		// Pr[+-2] = 2^-t, Pr[+-1] = 1/4, Pr[0] = 1/2 - 2^-(t-1).
		require.Equal(t, 1, counts[2], "t=%d", bits)
		require.Equal(t, 1, counts[-2], "t=%d", bits)
		require.Equal(t, total/4, counts[1], "t=%d", bits)
		require.Equal(t, total/4, counts[-1], "t=%d", bits)
		require.Equal(t, total/2-2, counts[0], "t=%d", bits)
	}

	// At t = 6 a coefficient straddles a byte boundary. The second
	// coefficient takes bits 6 to 11: all ones there is +2, and clearing
	// bit 11, the sign, makes it -2.
	sampler := kaiburrNoise(6)
	buf := make([]byte, 6*latticeN/8)
	buf[0], buf[1] = 0xc0, 0x0f
	var f poly
	sampler.sample(&f, buf)
	require.Equal(t, 2, centered(f[1]))
	require.Equal(t, -1, centered(f[0]))

	buf[1] = 0x07
	sampler.sample(&f, buf)
	require.Equal(t, -2, centered(f[1]))
}

// TestKaiburrParameters pins each set's rank, noise and sizes to the paper's
// Table 2, and checks that the noise it actually samples stays in the range
// the paper's failure analysis assumes.
func TestKaiburrParameters(t *testing.T) {
	t.Parallel()

	sets := []struct {
		scheme    Scheme
		k, t      int
		pk, ct    int
		noiseSize int
	}{
		{Kaiburr1792, 7, 4, 2720, 3072, 128},
		{Kaiburr4608, 18, 6, 6944, 7296, 192},
		{Kaiburr6144, 24, 8, 9248, 9600, 256},
	}

	for _, set := range sets {
		l := set.scheme.(*latticeScheme)
		require.Equal(t, set.k, l.k, l.name)
		require.Equal(t, set.t, l.noise.bits, l.name)
		require.Equal(t, 12, l.du, l.name)
		require.Equal(t, 12, l.dv, l.name)
		require.Equal(t, set.pk, l.PublicKeySize(), l.name)
		require.Equal(t, set.ct, l.CiphertextSize(), l.name)
		require.Equal(t, set.noiseSize, l.noise.bits*latticeN/8, l.name)

		var f poly
		var counter byte
		l.sampleNoise(&f, []byte(l.name), &counter)
		require.EqualValues(t, 1, counter)
		for _, c := range f {
			require.LessOrEqual(t, centered(c), 2)
			require.GreaterOrEqual(t, centered(c), -2)
		}
	}
}

// TestKaiburrRejectsUnreducedKey checks the modulus check on public keys.
func TestKaiburrRejectsUnreducedKey(t *testing.T) {
	t.Parallel()

	for _, s := range []Scheme{Kaiburr1792, Kaiburr4608, Kaiburr6144} {
		sk, err := GenerateKey(s, seeded(s.Name()))
		require.NoError(t, err)

		// A valid key parses, and the same key with its first
		// coefficient set to 4095 does not.
		good := sk.Public().Bytes()
		_, err = s.ParsePublicKey(good)
		require.NoError(t, err, s.Name())

		bad := append([]byte(nil), good...)
		bad[0], bad[1] = 0xff, bad[1]|0x0f
		_, err = s.ParsePublicKey(bad)
		require.ErrorIs(t, err, ErrPublicKey, s.Name())
	}
}

// TestKaiburrUnreducedCiphertext checks that a ciphertext carrying a
// coefficient of q or more is not accepted as an encoding of the same secret.
// Without compression a ciphertext coefficient has two 12-bit encodings when
// it is below 4096 - q, the value and the value plus q, and both decrypt to
// the same message. The re-encryption check is what tells them apart.
func TestKaiburrUnreducedCiphertext(t *testing.T) {
	t.Parallel()

	for _, s := range []Scheme{Kaiburr1792, Kaiburr4608, Kaiburr6144} {
		rng := seeded(s.Name() + " unreduced")
		sk, err := GenerateKey(s, rng)
		require.NoError(t, err)
		ct, ss, err := Encapsulate(s, rng, sk.Public())
		require.NoError(t, err)

		// Find a coefficient small enough to have a second encoding.
		alias := append([]byte(nil), ct...)
		found := false
		for i := 0; i+3 <= len(alias) && !found; i += 3 {
			c := uint16(alias[i]) | uint16(alias[i+1]&0x0f)<<8
			if c < 4096-latticeQ {
				c += latticeQ
				alias[i] = byte(c)
				alias[i+1] = alias[i+1]&0xf0 | byte(c>>8)
				found = true
			}
		}
		require.True(t, found, s.Name())
		require.False(t, bytes.Equal(ct, alias))

		got, err := s.Decapsulate(sk, alias)
		require.NoError(t, err)
		require.NotEqual(t, ss, got, s.Name())

		// The honest ciphertext still decapsulates.
		got, err = s.Decapsulate(sk, ct)
		require.NoError(t, err)
		require.Equal(t, ss, got, s.Name())
	}
}

// TestKaiburrRankSeparation checks that the rank is bound into key
// generation: one seed gives unrelated public seeds at different ranks.
func TestKaiburrRankSeparation(t *testing.T) {
	t.Parallel()

	seed := make([]byte, 64)
	a, err := Kaiburr1792.DeriveKeyPair(seed)
	require.NoError(t, err)
	b, err := Kaiburr4608.DeriveKeyPair(seed)
	require.NoError(t, err)

	rhoA := a.Public().Bytes()[Kaiburr1792.PublicKeySize()-32:]
	rhoB := b.Public().Bytes()[Kaiburr4608.PublicKeySize()-32:]
	require.NotEqual(t, rhoA, rhoB)
}

// referenceStream reproduces the output of the reference implementation's
// test_vectors program for the first n iterations. That program draws all
// randomness from one SHAKE128 stream over the empty string, and for each
// iteration prints a key pair, a ciphertext with its secret, the secret
// decapsulation returns, and the secret returned for a ciphertext of random
// bytes.
func referenceStream(t *testing.T, s Scheme, n int) []byte {
	t.Helper()

	l := s.(*latticeScheme)
	rng := sha3.NewShake128()

	var out bytes.Buffer
	keySeed := make([]byte, l.KeySeedSize())
	encSeed := make([]byte, l.EncapSeedSize())
	random := make([]byte, l.CiphertextSize())

	for range n {
		rng.Read(keySeed)
		sk, err := l.DeriveKeyPair(keySeed)
		require.NoError(t, err)
		lsk := sk.(*latticePrivateKey)

		// The reference secret key is the secret vector, the public
		// key, its hash, and the rejection seed.
		var skBytes []byte
		for i := range lsk.s {
			skBytes = encodePoly(skBytes, &lsk.s[i], 12)
		}
		skBytes = append(skBytes, lsk.pub.raw...)
		skBytes = append(skBytes, lsk.pub.h[:]...)
		skBytes = append(skBytes, lsk.z[:]...)

		fmt.Fprintf(&out, "Public Key: %x\n", lsk.pub.raw)
		fmt.Fprintf(&out, "Secret Key: %x\n", skBytes)

		rng.Read(encSeed)
		ct, ss, err := l.Encapsulate(sk.Public(), encSeed)
		require.NoError(t, err)
		fmt.Fprintf(&out, "Ciphertext: %x\n", ct)
		fmt.Fprintf(&out, "Shared Secret B: %x\n", ss)

		got, err := l.Decapsulate(sk, ct)
		require.NoError(t, err)
		fmt.Fprintf(&out, "Shared Secret A: %x\n", got)

		rng.Read(random)
		got, err = l.Decapsulate(sk, random)
		require.NoError(t, err)
		fmt.Fprintf(&out, "Pseudorandom shared Secret A: %x\n", got)
	}

	return out.Bytes()
}

// TestKaiburrMatchesReference checks each Kaiburr set against the authors'
// reference C implementation. The expected values are the SHA-256 of the
// first 600 lines, which is 100 iterations, that the test_vectors program in
// the ref directory of github.com/swechchhaad/kaiburr-c prints at commit
// 21c01b8, built with -DKYBER_K set to 7, 18 and 24. They were computed from
// that program's output on 2026-12-05. A match means the same keys,
// ciphertexts, secrets and rejection secrets, byte for byte.
func TestKaiburrMatchesReference(t *testing.T) {
	t.Parallel()

	want := map[string]string{
		"Kaiburr-1792": "5623e3b763a1b7cc2f4d2bb56db0f3e7" +
			"64c472606a99f762bdb77103e1b90f66",
		"Kaiburr-4608": "ac9dcb90db5baba7358790cb47cf9b29" +
			"baf692fd531ff80c0a9abad3db32966f",
		"Kaiburr-6144": "9aa41c80834b3155b4acc8697a1782d8" +
			"425af00f794dd092897478a20b95daa4",
	}

	for _, s := range []Scheme{Kaiburr1792, Kaiburr4608, Kaiburr6144} {
		sum := sha256.Sum256(referenceStream(t, s, 100))
		require.Equal(
			t, want[s.Name()], hex.EncodeToString(sum[:]), s.Name(),
		)
	}
}
