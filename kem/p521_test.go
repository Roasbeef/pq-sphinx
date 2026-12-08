package kem

import (
	"bytes"
	"crypto/ecdh"
	"crypto/elliptic"
	"encoding/hex"
	"math/big"
	"testing"

	"github.com/stretchr/testify/require"
)

// The 521-bit random ECP group test vector of RFC 5903, section 8.3. RFC
// 5903's group 21 is NIST P-521, and its Diffie-Hellman shared secret is the
// x-coordinate of the shared point, which is what p521Group.dh returns.
const (
	rfc5903I = "0037ade9319a89f4dabdb3ef411aaccca5123c61acab57b5" +
		"393dce47608172a095aa85a30fe1c2952c6771d937ba9777" +
		"f5957b2639bab072462f68c27a57382d4a52"
	rfc5903GIX = "0015417e84dbf28c0ad3c278713349dc7df153c897a1891b" +
		"d98bab4357c9ecbee1e3bf42e00b8e380aeae57c2d107564" +
		"941885942af5a7f4601723c4195d176ced3e"
	rfc5903GIY = "017cae20b6641d2eeb695786d8c946146239d099e18e1d5a" +
		"514c739d7cb4a10ad8a788015ac405d7799dc75e7b7d5b6c" +
		"f2261a6a7f1507438bf01beb6ca3926f9582"
	rfc5903R = "0145ba99a847af43793fdd0e872e7cdfa16be30fdc780f97" +
		"bccc3f078380201e9c677d600b343757a3bdbf2a3163e4c2" +
		"f869cca7458aa4a4effc311f5cb151685eb9"
	rfc5903GRX = "00d0b3975ac4b799f5bea16d5e13e9af971d5e9b984c9f39" +
		"728b5e5739735a219b97c356436adc6e95bb0352f6be64a6" +
		"c2912d4ef2d0433ced2b6171640012d9460f"
	rfc5903GRY = "015c68226383956e3bd066e797b623c27ce0eac2f551a10c" +
		"2c724d9852077b87220b6536c5c408a1d2aebb8e86d678ae" +
		"49cb57091f4732296579ab44fcd17f0fc56a"
	rfc5903GIRX = "01144c7d79ae6956bc8edb8e7c787c4521cb086fa64407f9" +
		"7894e5e6b2d79b04d1427e73ca4baa240a34786859810c06" +
		"b3c715a3a8cc3151f2bee417996d19f3ddea"
)

// p521Compressed returns the SEC 1 compressed encoding of the point with
// the given hex coordinates, built with the standard library's compressor.
func p521Compressed(t *testing.T, xHex, yHex string) []byte {
	x, ok := new(big.Int).SetString(xHex, 16)
	require.True(t, ok)
	y, ok := new(big.Int).SetString(yHex, 16)
	require.True(t, ok)

	return elliptic.MarshalCompressed(elliptic.P521(), x, y)
}

// TestP521KnownAnswer checks the P-521 group against RFC 5903: each private
// key gives the published public key, and each side computes the published
// shared secret from the other's public key.
func TestP521KnownAnswer(t *testing.T) {
	t.Parallel()

	var g p521Group
	unhex := func(s string) []byte {
		b, err := hex.DecodeString(s)
		require.NoError(t, err)

		return b
	}

	gi := p521Compressed(t, rfc5903GIX, rfc5903GIY)
	gr := p521Compressed(t, rfc5903GRX, rfc5903GRY)

	pub, ok := g.basePoint(unhex(rfc5903I))
	require.True(t, ok)
	require.Equal(t, gi, pub)

	pub, ok = g.basePoint(unhex(rfc5903R))
	require.True(t, ok)
	require.Equal(t, gr, pub)

	shared, ok := g.dh(unhex(rfc5903I), gr)
	require.True(t, ok)
	require.Equal(t, rfc5903GIRX, hex.EncodeToString(shared))

	shared, ok = g.dh(unhex(rfc5903R), gi)
	require.True(t, ok)
	require.Equal(t, rfc5903GIRX, hex.EncodeToString(shared))
}

// TestP521CompressedEncoding checks that the public keys DHKEMP521 produces
// are the standard library's compressed encoding of the key crypto/ecdh
// derives. Diffie-Hellman over x-coordinates does not depend on the sign of
// y, so a wrong parity bit would pass every round trip; this test is what
// catches it.
func TestP521CompressedEncoding(t *testing.T) {
	t.Parallel()

	rng := seeded("p521 encoding")
	odd, even := 0, 0
	for i := 0; i < 32; i++ {
		seed := make([]byte, DHKEMP521.KeySeedSize())
		rng.Read(seed)
		seed[0] &= 0x01

		sk, err := DHKEMP521.DeriveKeyPair(seed)
		require.NoError(t, err)

		std, err := ecdh.P521().NewPrivateKey(seed)
		require.NoError(t, err)
		raw := std.PublicKey().Bytes()
		x := new(big.Int).SetBytes(raw[1:67])
		y := new(big.Int).SetBytes(raw[67:])
		require.Equal(
			t, elliptic.MarshalCompressed(elliptic.P521(), x, y),
			sk.Public().Bytes(),
		)

		if y.Bit(0) == 1 {
			odd++
		} else {
			even++
		}
	}

	// Both parities occurred, so both prefixes were checked.
	require.NotZero(t, odd)
	require.NotZero(t, even)
}

// TestP521ScalarMask checks that the seven high bits of a P-521 seed are
// ignored: a uniform 66-byte seed would otherwise fall outside the group
// order about 127 times in 128.
func TestP521ScalarMask(t *testing.T) {
	t.Parallel()

	seed := make([]byte, DHKEMP521.KeySeedSize())
	seeded("p521 mask").Read(seed)
	seed[0] = 0x01

	sk, err := DHKEMP521.DeriveKeyPair(seed)
	require.NoError(t, err)

	high := bytes.Clone(seed)
	high[0] = 0xff
	skHigh, err := DHKEMP521.DeriveKeyPair(high)
	require.NoError(t, err)
	require.Equal(t, sk.Public().Bytes(), skHigh.Public().Bytes())

	// The mask also applies to the encapsulation seed.
	ct, ss, err := DHKEMP521.Encapsulate(sk.Public(), seed)
	require.NoError(t, err)
	ctHigh, ssHigh, err := DHKEMP521.Encapsulate(sk.Public(), high)
	require.NoError(t, err)
	require.Equal(t, ct, ctHigh)
	require.Equal(t, ss, ssHigh)

	// The group order itself is out of range after masking.
	order := elliptic.P521().Params().N.FillBytes(
		make([]byte, DHKEMP521.KeySeedSize()),
	)
	_, err = DHKEMP521.DeriveKeyPair(order)
	require.ErrorIs(t, err, ErrSeed)
}

// TestP521RejectsInvalidPoints checks each way a 67-byte string can fail to
// be a compressed P-521 point, as a public key and as a ciphertext.
func TestP521RejectsInvalidPoints(t *testing.T) {
	t.Parallel()

	s := DHKEMP521
	sk, err := GenerateKey(s, seeded("p521 invalid"))
	require.NoError(t, err)
	valid := sk.Public().Bytes()

	params := elliptic.P521().Params()

	// The first x for which x^3 - 3x + b has no square root mod p, so no
	// point has that x-coordinate.
	var offCurve *big.Int
	for x := int64(1); offCurve == nil; x++ {
		bx := big.NewInt(x)
		rhs := new(big.Int).Exp(bx, big.NewInt(3), nil)
		rhs.Sub(rhs, new(big.Int).Mul(bx, big.NewInt(3)))
		rhs.Add(rhs, params.B)
		rhs.Mod(rhs, params.P)
		if new(big.Int).ModSqrt(rhs, params.P) == nil {
			offCurve = bx
		}
	}

	encode := func(prefix byte, x *big.Int) []byte {
		out := make([]byte, s.PublicKeySize())
		out[0] = prefix
		x.FillBytes(out[1:])

		return out
	}

	cases := map[string][]byte{
		// A valid x with the uncompressed prefix.
		"uncompressed prefix": append([]byte{0x04}, valid[1:]...),

		// A valid x with no prefix at all.
		"zero prefix": append([]byte{0x00}, valid[1:]...),

		// The field prime as an x-coordinate is not reduced.
		"x equal to p": encode(0x02, params.P),

		// An x with no matching y.
		"x off the curve": encode(0x02, offCurve),
	}
	for name, bad := range cases {
		_, err := s.ParsePublicKey(bad)
		require.ErrorIs(t, err, ErrPublicKey, name)

		_, err = s.Decapsulate(sk, bad)
		require.ErrorIs(t, err, ErrCiphertext, name)
	}

	// The 133-byte uncompressed form crypto/ecdh itself would accept is
	// refused.
	std, err := ecdh.P521().NewPrivateKey(
		bytes.Repeat([]byte{0x01}, s.KeySeedSize()),
	)
	require.NoError(t, err)
	_, err = s.ParsePublicKey(std.PublicKey().Bytes())
	require.ErrorIs(t, err, ErrPublicKey)
}
