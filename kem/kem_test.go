package kem

import (
	"bytes"
	"crypto/mlkem"
	"testing"

	"github.com/stretchr/testify/require"
	"golang.org/x/crypto/sha3"
)

// seeded returns a deterministic byte stream for the given label.
func seeded(label string) sha3.ShakeHash {
	h := sha3.NewShake256()
	h.Write([]byte(label))

	return h
}

// TestWireSizes pins the sizes that reach the onion wire format to the
// published values for each scheme.
func TestWireSizes(t *testing.T) {
	t.Parallel()

	sizes := map[string]struct{ pk, ct int }{
		"ML-KEM-512":                  {800, 768},
		"ML-KEM-768":                  {1184, 1088},
		"ML-KEM-1024":                 {1568, 1568},
		"Kaiburr-1792":                {2720, 3072},
		"Kaiburr-4608":                {6944, 7296},
		"Kaiburr-6144":                {9248, 9600},
		"DHKEM-secp256k1":             {33, 33},
		"DHKEM-secp384k1":             {48, 48},
		"DHKEM-secp512k1":             {64, 64},
		"DHKEM-P521":                  {67, 67},
		"DHKEM-secp256k1+ML-KEM-768":  {1217, 1121},
		"DHKEM-secp384k1+ML-KEM-768":  {1232, 1136},
		"DHKEM-secp384k1+ML-KEM-1024": {1616, 1616},
		"DHKEM-secp512k1+ML-KEM-768":  {1248, 1152},
		"DHKEM-secp512k1+ML-KEM-1024": {1632, 1632},
		"DHKEM-P521+ML-KEM-768":       {1251, 1155},
		"DHKEM-P521+ML-KEM-1024":      {1635, 1635},
	}

	require.Len(t, All(), len(sizes))
	for _, s := range All() {
		want, ok := sizes[s.Name()]
		require.True(t, ok, s.Name())
		require.Equal(t, want.pk, s.PublicKeySize(), s.Name())
		require.Equal(t, want.ct, s.CiphertextSize(), s.Name())

		byName, ok := ByName(s.Name())
		require.True(t, ok)
		require.Equal(t, s, byName)
	}
}

// TestRoundTrip checks, for every scheme, that decapsulation recovers the
// encapsulated secret, that the encodings have the advertised sizes, and
// that both operations are deterministic in their seeds.
func TestRoundTrip(t *testing.T) {
	t.Parallel()

	for _, s := range All() {
		t.Run(s.Name(), func(t *testing.T) {
			t.Parallel()

			rng := seeded(s.Name())
			keySeed := make([]byte, s.KeySeedSize())
			encSeed := make([]byte, s.EncapSeedSize())
			rng.Read(keySeed)
			rng.Read(encSeed)

			sk, err := s.DeriveKeyPair(keySeed)
			require.NoError(t, err)
			pk := sk.Public()
			require.Len(t, pk.Bytes(), s.PublicKeySize())

			ct, ss, err := s.Encapsulate(pk, encSeed)
			require.NoError(t, err)
			require.Len(t, ct, s.CiphertextSize())
			require.NotZero(t, ss)

			got, err := s.Decapsulate(sk, ct)
			require.NoError(t, err)
			require.Equal(t, ss, got)

			// The same seeds give the same keys and ciphertext.
			sk2, err := s.DeriveKeyPair(keySeed)
			require.NoError(t, err)
			require.Equal(t, pk.Bytes(), sk2.Public().Bytes())

			ct2, ss2, err := s.Encapsulate(pk, encSeed)
			require.NoError(t, err)
			require.Equal(t, ct, ct2)
			require.Equal(t, ss, ss2)

			// A public key survives its wire encoding.
			parsed, err := s.ParsePublicKey(pk.Bytes())
			require.NoError(t, err)
			ct3, ss3, err := s.Encapsulate(parsed, encSeed)
			require.NoError(t, err)
			require.Equal(t, ct, ct3)
			require.Equal(t, ss, ss3)

			// A fresh seed gives a different ciphertext and secret.
			rng.Read(encSeed)
			ct4, ss4, err := s.Encapsulate(pk, encSeed)
			require.NoError(t, err)
			require.NotEqual(t, ct, ct4)
			require.NotEqual(t, ss, ss4)
		})
	}
}

// TestCiphertextBinding checks that flipping any single bit of a ciphertext
// never yields the original secret: the scheme either rejects the ciphertext
// or returns a different secret.
func TestCiphertextBinding(t *testing.T) {
	t.Parallel()

	for _, s := range All() {
		t.Run(s.Name(), func(t *testing.T) {
			t.Parallel()

			rng := seeded("binding/" + s.Name())
			sk, err := GenerateKey(s, rng)
			require.NoError(t, err)
			ct, ss, err := Encapsulate(s, rng, sk.Public())
			require.NoError(t, err)

			// Every byte for the small ciphertexts, a spread of
			// bytes that still touches both halves of a hybrid for
			// the large ones.
			step := 1
			if len(ct) > 256 {
				step = 37
			}
			for i := 0; i < len(ct); i += step {
				mauled := bytes.Clone(ct)
				mauled[i] ^= 1 << (i % 8)

				got, err := s.Decapsulate(sk, mauled)
				if err != nil {
					require.ErrorIs(t, err, ErrCiphertext)
					continue
				}
				require.NotEqual(t, ss, got, "byte %d", i)
			}
		})
	}
}

// TestRejectsBadInput checks the explicit error paths every scheme shares.
func TestRejectsBadInput(t *testing.T) {
	t.Parallel()

	for i, s := range All() {
		rng := seeded("bad/" + s.Name())
		sk, err := GenerateKey(s, rng)
		require.NoError(t, err)
		ct, _, err := Encapsulate(s, rng, sk.Public())
		require.NoError(t, err)

		_, err = s.DeriveKeyPair(make([]byte, s.KeySeedSize()+1))
		require.ErrorIs(t, err, ErrSeed, s.Name())

		_, _, err = s.Encapsulate(sk.Public(), nil)
		require.ErrorIs(t, err, ErrSeed, s.Name())

		_, err = s.ParsePublicKey(sk.Public().Bytes()[1:])
		require.ErrorIs(t, err, ErrPublicKey, s.Name())

		_, err = s.Decapsulate(sk, ct[1:])
		require.ErrorIs(t, err, ErrCiphertext, s.Name())

		// Keys from another scheme are refused, not misused.
		other := All()[(i+1)%len(All())]
		otherKey, err := GenerateKey(other, rng)
		require.NoError(t, err)

		_, _, err = s.Encapsulate(
			otherKey.Public(), make([]byte, s.EncapSeedSize()),
		)
		require.ErrorIs(t, err, ErrKeyType, s.Name())

		_, err = s.Decapsulate(otherKey, ct)
		require.ErrorIs(t, err, ErrKeyType, s.Name())
	}
}

// TestDHKEMRejectsInvalidPoints checks that the Diffie-Hellman schemes refuse
// keys and ciphertexts that are not curve points, and scalars out of range.
func TestDHKEMRejectsInvalidPoints(t *testing.T) {
	t.Parallel()

	for _, s := range []Scheme{
		DHKEMSecp256k1, DHKEMSecp384k1, DHKEMSecp512k1, DHKEMP521,
	} {
		sk, err := GenerateKey(s, seeded("invalid/"+s.Name()))
		require.NoError(t, err)

		// An all-zero encoding is not a point on any of the curves:
		// zero is not a valid compressed-point prefix, and x = 0 has
		// no square root for y^2 = 7 in the field of secp256k1,
		// secp384k1 or secp512k1.
		zero := make([]byte, s.PublicKeySize())
		_, err = s.ParsePublicKey(zero)
		require.ErrorIs(t, err, ErrPublicKey, s.Name())
		_, err = s.Decapsulate(sk, zero)
		require.ErrorIs(t, err, ErrCiphertext, s.Name())

		// A point in a longer encoding than the compressed or x-only
		// form is refused. The secp256k1 library would parse a
		// 65-byte key, so for that curve this checks dhkem's length
		// test.
		_, err = s.ParsePublicKey(append(
			bytes.Clone(sk.Public().Bytes()), make([]byte, 32)...,
		))
		require.ErrorIs(t, err, ErrPublicKey, s.Name())

		// The zero scalar and the all-ones scalar are out of range.
		_, err = s.DeriveKeyPair(make([]byte, s.KeySeedSize()))
		require.ErrorIs(t, err, ErrSeed, s.Name())
		_, err = s.DeriveKeyPair(
			bytes.Repeat([]byte{0xff}, s.KeySeedSize()),
		)
		require.ErrorIs(t, err, ErrSeed, s.Name())
	}
}

// TestHybridNeedsBothHalves checks that the hybrid secret depends on each
// component: replacing either half of the ciphertext with a valid ciphertext
// for the same key changes the secret.
func TestHybridNeedsBothHalves(t *testing.T) {
	t.Parallel()

	s := Secp384k1MLKEM768
	rng := seeded("hybrid halves")
	sk, err := GenerateKey(s, rng)
	require.NoError(t, err)

	ctA, ssA, err := Encapsulate(s, rng, sk.Public())
	require.NoError(t, err)
	ctB, ssB, err := Encapsulate(s, rng, sk.Public())
	require.NoError(t, err)

	split := DHKEMSecp384k1.CiphertextSize()
	for _, mixed := range [][]byte{
		append(bytes.Clone(ctA[:split]), ctB[split:]...),
		append(bytes.Clone(ctB[:split]), ctA[split:]...),
	} {
		got, err := s.Decapsulate(sk, mixed)
		require.NoError(t, err)
		require.NotEqual(t, ssA, got)
		require.NotEqual(t, ssB, got)
	}
}

// TestMLKEMMatchesStdlib checks ML-KEM-768 and ML-KEM-1024 against the
// standard library's FIPS 203 implementation: the same seed gives the same
// public key, and each side decapsulates the other's ciphertexts.
func TestMLKEMMatchesStdlib(t *testing.T) {
	t.Parallel()

	rng := seeded("stdlib interop")
	seed := make([]byte, mlkem.SeedSize)

	for i := 0; i < 20; i++ {
		rng.Read(seed)

		// ML-KEM-768.
		sk, err := MLKEM768.DeriveKeyPair(seed)
		require.NoError(t, err)
		std, err := mlkem.NewDecapsulationKey768(seed)
		require.NoError(t, err)
		require.Equal(
			t, std.EncapsulationKey().Bytes(), sk.Public().Bytes(),
		)

		ct, ss, err := Encapsulate(MLKEM768, rng, sk.Public())
		require.NoError(t, err)
		stdSS, err := std.Decapsulate(ct)
		require.NoError(t, err)
		require.Equal(t, ss[:], stdSS)

		stdSS, stdCT := std.EncapsulationKey().Encapsulate()
		ss, err = MLKEM768.Decapsulate(sk, stdCT)
		require.NoError(t, err)
		require.Equal(t, stdSS, ss[:])

		// ML-KEM-1024.
		sk, err = MLKEM1024.DeriveKeyPair(seed)
		require.NoError(t, err)
		std1024, err := mlkem.NewDecapsulationKey1024(seed)
		require.NoError(t, err)
		require.Equal(
			t, std1024.EncapsulationKey().Bytes(),
			sk.Public().Bytes(),
		)

		ct, ss, err = Encapsulate(MLKEM1024, rng, sk.Public())
		require.NoError(t, err)
		stdSS, err = std1024.Decapsulate(ct)
		require.NoError(t, err)
		require.Equal(t, ss[:], stdSS)

		stdSS, stdCT = std1024.EncapsulationKey().Encapsulate()
		ss, err = MLKEM1024.Decapsulate(sk, stdCT)
		require.NoError(t, err)
		require.Equal(t, stdSS, ss[:])
	}
}

// TestMLKEMRejectsUnreducedKey checks the FIPS 203 modulus check on public
// keys: an encoding whose coefficients are not reduced modulo q is refused.
func TestMLKEMRejectsUnreducedKey(t *testing.T) {
	t.Parallel()

	for _, s := range []Scheme{MLKEM512, MLKEM768, MLKEM1024} {
		// Twelve set bits decode to 4095, which exceeds q = 3329.
		bad := bytes.Repeat([]byte{0xff}, s.PublicKeySize())
		_, err := s.ParsePublicKey(bad)
		require.ErrorIs(t, err, ErrPublicKey, s.Name())
	}
}
