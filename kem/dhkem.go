package kem

import (
	"crypto/ecdh"
	"crypto/elliptic"
	"crypto/sha256"

	"github.com/decred/dcrd/dcrec/secp256k1/v4"
	"github.com/roasbeef/finneycurves/secp512k1"
	"github.com/roasbeef/secp384k1"
)

// The classical halves of the hybrid schemes. None is post-quantum on its
// own. They exist so that a hybrid stays secure against a classical attacker
// even if the lattice half is broken.
var (
	// DHKEMSecp256k1 is hashed ElGamal over secp256k1. The library
	// routine it uses for the shared point makes no constant-time claim.
	DHKEMSecp256k1 Scheme = &dhkem{group: secp256k1Group{}}

	// DHKEMSecp384k1 is hashed ElGamal over secp384k1, the 384-bit
	// analogue of secp256k1. The curve implementation is experimental,
	// has had no outside review, and its variable-base scalar
	// multiplication is not constant time.
	DHKEMSecp384k1 Scheme = &dhkem{group: secp384k1Group{}}

	// DHKEMSecp512k1 is hashed ElGamal over secp512k1, the 512-bit
	// candidate of the same curve family, nicknamed Finney-512. The same
	// cautions apply as for secp384k1: the curve implementation is
	// experimental, has had no outside review, and its variable-base
	// scalar multiplication makes no constant-time claim here.
	DHKEMSecp512k1 Scheme = &dhkem{group: secp512k1Group{}}

	// DHKEMP521 is hashed ElGamal over NIST P-521 (secp521r1). Every
	// operation on a scalar goes through the standard library's
	// crypto/ecdh, whose backend states that it is constant time, so
	// unlike the two curves above this one makes a constant-time claim
	// for the hop's long-term key. Nothing here measures it.
	DHKEMP521 Scheme = &dhkem{group: p521Group{}}
)

// dhGroup is the Diffie-Hellman group a dhkem runs over. Scalars and points
// travel as fixed-length byte strings so that dhkem itself stays generic.
type dhGroup interface {
	// name identifies the group. It is part of the KDF input.
	name() string

	// scalarSize is the length of an encoded private scalar.
	scalarSize() int

	// pointSize is the length of an encoded public point.
	pointSize() int

	// basePoint returns the encoded public point for scalar, or false if
	// scalar is zero or not below the group order.
	basePoint(scalar []byte) ([]byte, bool)

	// dh returns the encoded x-coordinate of scalar times point, or
	// false if point is not a valid encoding of a curve point.
	dh(scalar, point []byte) ([]byte, bool)
}

// dhkem turns a Diffie-Hellman group into a KEM. It is the hashed ElGamal
// construction of Stainton's "Post Quantum Sphinx", section 5.1: the
// ciphertext is an ephemeral public key, and the secret is a hash of the
// Diffie-Hellman output together with both public keys.
type dhkem struct {
	group dhGroup
}

// dhPublicKey is a validated, encoded group element.
type dhPublicKey struct {
	group dhGroup
	raw   []byte
}

// Bytes returns the wire encoding of the key.
func (p *dhPublicKey) Bytes() []byte {
	return p.raw
}

// dhPrivateKey is a private scalar and its public point.
type dhPrivateKey struct {
	scalar []byte
	pub    *dhPublicKey
}

// Public returns the matching encapsulation key.
func (p *dhPrivateKey) Public() PublicKey {
	return p.pub
}

// Name returns the scheme name.
func (d *dhkem) Name() string {
	return "DHKEM-" + d.group.name()
}

// PublicKeySize returns the encoded public key length.
func (d *dhkem) PublicKeySize() int {
	return d.group.pointSize()
}

// CiphertextSize returns the ciphertext length, which is one encoded point.
func (d *dhkem) CiphertextSize() int {
	return d.group.pointSize()
}

// KeySeedSize returns the key derivation seed length.
func (d *dhkem) KeySeedSize() int {
	return d.group.scalarSize()
}

// EncapSeedSize returns the encapsulation seed length.
func (d *dhkem) EncapSeedSize() int {
	return d.group.scalarSize()
}

// DeriveKeyPair interprets seed as a big-endian private scalar. A seed that
// is zero or not below the group order is rejected. For a uniform seed that
// happens with probability below 2^-127 on every curve here, so callers
// treat it as an error and do not retry. P-521 clears the seven high bits of
// its 66-byte seed first, which is what keeps it under that bound.
func (d *dhkem) DeriveKeyPair(seed []byte) (PrivateKey, error) {
	if len(seed) != d.group.scalarSize() {
		return nil, ErrSeed
	}

	point, ok := d.group.basePoint(seed)
	if !ok {
		return nil, ErrSeed
	}

	return &dhPrivateKey{
		scalar: append([]byte(nil), seed...),
		pub:    &dhPublicKey{group: d.group, raw: point},
	}, nil
}

// ParsePublicKey decodes and validates an encoded public key.
func (d *dhkem) ParsePublicKey(b []byte) (PublicKey, error) {
	// Running the group operation with the scalar one is the cheapest way
	// to validate the point through the dhGroup interface.
	one := make([]byte, d.group.scalarSize())
	one[len(one)-1] = 1

	if len(b) != d.group.pointSize() {
		return nil, ErrPublicKey
	}
	if _, ok := d.group.dh(one, b); !ok {
		return nil, ErrPublicKey
	}

	return &dhPublicKey{
		group: d.group, raw: append([]byte(nil), b...),
	}, nil
}

// kdf derives the shared secret from the Diffie-Hellman output and both
// public keys. Every input has a fixed length for a given group, so plain
// concatenation is unambiguous.
func (d *dhkem) kdf(dh, recipient, ephemeral []byte) [SharedSecretSize]byte {
	h := sha256.New()
	h.Write([]byte("pq-sphinx/dhkem/" + d.group.name()))
	h.Write(dh)
	h.Write(recipient)
	h.Write(ephemeral)

	var ss [SharedSecretSize]byte
	h.Sum(ss[:0])

	return ss
}

// Encapsulate produces a ciphertext for pk and the secret it carries.
func (d *dhkem) Encapsulate(pk PublicKey, seed []byte) ([]byte,
	[SharedSecretSize]byte, error) {

	var ss [SharedSecretSize]byte

	dpk, ok := pk.(*dhPublicKey)
	if !ok || dpk.group != d.group {
		return nil, ss, ErrKeyType
	}
	if len(seed) != d.group.scalarSize() {
		return nil, ss, ErrSeed
	}

	ephemeral, ok := d.group.basePoint(seed)
	if !ok {
		return nil, ss, ErrSeed
	}
	shared, ok := d.group.dh(seed, dpk.raw)
	if !ok {
		return nil, ss, ErrPublicKey
	}

	return ephemeral, d.kdf(shared, dpk.raw, ephemeral), nil
}

// Decapsulate recovers the secret carried by ct.
func (d *dhkem) Decapsulate(sk PrivateKey,
	ct []byte) ([SharedSecretSize]byte, error) {

	var ss [SharedSecretSize]byte

	dsk, ok := sk.(*dhPrivateKey)
	if !ok || dsk.pub.group != d.group {
		return ss, ErrKeyType
	}
	if len(ct) != d.group.pointSize() {
		return ss, ErrCiphertext
	}

	shared, ok := d.group.dh(dsk.scalar, ct)
	if !ok {
		return ss, ErrCiphertext
	}

	return d.kdf(shared, dsk.pub.raw, ct), nil
}

// secp256k1Group is secp256k1 with 33-byte compressed points.
type secp256k1Group struct{}

func (secp256k1Group) name() string    { return "secp256k1" }
func (secp256k1Group) scalarSize() int { return 32 }
func (secp256k1Group) pointSize() int  { return 33 }

// scalar decodes a private scalar, rejecting zero and values not below n.
func (secp256k1Group) scalar(b []byte) (*secp256k1.ModNScalar, bool) {
	var s secp256k1.ModNScalar
	if overflow := s.SetByteSlice(b); overflow || s.IsZero() {
		return nil, false
	}

	return &s, true
}

func (g secp256k1Group) basePoint(scalar []byte) ([]byte, bool) {
	s, ok := g.scalar(scalar)
	if !ok {
		return nil, false
	}

	return secp256k1.NewPrivateKey(s).PubKey().SerializeCompressed(), true
}

// dh relies on its callers for the length of point. The curve library also
// parses 65-byte uncompressed keys, which dhkem refuses before calling.
func (g secp256k1Group) dh(scalar, point []byte) ([]byte, bool) {
	s, ok := g.scalar(scalar)
	if !ok {
		return nil, false
	}
	pub, err := secp256k1.ParsePubKey(point)
	if err != nil {
		return nil, false
	}

	return secp256k1.GenerateSharedSecret(
		secp256k1.NewPrivateKey(s), pub,
	), true
}

// secp384k1Group is secp384k1 with 48-byte x-only points. An x-coordinate
// names a point up to sign, and the x-coordinate of a scalar multiple does
// not depend on that sign, so x-only Diffie-Hellman is well defined.
type secp384k1Group struct{}

func (secp384k1Group) name() string    { return "secp384k1" }
func (secp384k1Group) scalarSize() int { return 48 }
func (secp384k1Group) pointSize() int  { return 48 }

// scalar decodes a private scalar, rejecting zero and values not below n.
func (secp384k1Group) scalar(b []byte) (*secp384k1.Scalar, bool) {
	var (
		s   secp384k1.Scalar
		buf [48]byte
	)
	copy(buf[:], b)
	if _, canonical := s.SetBytes(&buf); !canonical || s.IsZero() {
		return nil, false
	}

	return &s, true
}

func (g secp384k1Group) basePoint(scalar []byte) ([]byte, bool) {
	s, ok := g.scalar(scalar)
	if !ok {
		return nil, false
	}

	jac := secp384k1.ScalarBaseMult(s)
	aff := jac.Affine()
	x := aff.X.Bytes()

	return x[:], true
}

func (g secp384k1Group) dh(scalar, point []byte) ([]byte, bool) {
	s, ok := g.scalar(scalar)
	if !ok || len(point) != g.pointSize() {
		return nil, false
	}

	var (
		buf [48]byte
		x   secp384k1.FieldVal
		p   secp384k1.AffinePoint
	)
	copy(buf[:], point)
	if _, canonical := x.SetBytes(&buf); !canonical {
		return nil, false
	}
	if !p.LiftX(&x, false) {
		return nil, false
	}

	// The group has prime order and cofactor one, so a nonzero scalar
	// times a valid point is never the point at infinity.
	jac := secp384k1.ScalarMult(s, &p)
	aff := jac.Affine()
	out := aff.X.Bytes()

	return out[:], true
}

// secp512k1Group is secp512k1 with 64-byte x-only points, encoded as
// secp384k1Group encodes its points.
type secp512k1Group struct{}

func (secp512k1Group) name() string    { return "secp512k1" }
func (secp512k1Group) scalarSize() int { return 64 }
func (secp512k1Group) pointSize() int  { return 64 }

// scalar decodes a private scalar, rejecting zero and values not below n.
func (secp512k1Group) scalar(b []byte) (*secp512k1.Scalar, bool) {
	var (
		s   secp512k1.Scalar
		buf [64]byte
	)
	copy(buf[:], b)
	if _, canonical := s.SetBytes(&buf); !canonical || s.IsZero() {
		return nil, false
	}

	return &s, true
}

func (g secp512k1Group) basePoint(scalar []byte) ([]byte, bool) {
	s, ok := g.scalar(scalar)
	if !ok {
		return nil, false
	}

	jac := secp512k1.ScalarBaseMult(s)
	aff := jac.Affine()
	x := aff.X.Bytes()

	return x[:], true
}

func (g secp512k1Group) dh(scalar, point []byte) ([]byte, bool) {
	s, ok := g.scalar(scalar)
	if !ok || len(point) != g.pointSize() {
		return nil, false
	}

	var (
		buf [64]byte
		x   secp512k1.FieldVal
		p   secp512k1.AffinePoint
	)
	copy(buf[:], point)
	if _, canonical := x.SetBytes(&buf); !canonical {
		return nil, false
	}
	if !p.LiftX(&x, false) {
		return nil, false
	}

	// The group has prime order and cofactor one, so a nonzero scalar
	// times a valid point is never the point at infinity.
	jac := secp512k1.ScalarMult(s, &p)
	aff := jac.Affine()
	out := aff.X.Bytes()

	return out[:], true
}

// p521Group is NIST P-521 with 67-byte SEC 1 compressed points, the same
// encoding secp256k1Group uses. The standard library's crypto/ecdh accepts
// only the 133-byte uncompressed form, so a point is decompressed with
// crypto/elliptic and re-encoded before it reaches crypto/ecdh. An x-only
// encoding, as secp384k1Group uses, would save one byte, but crypto/ecdh has
// no x-only parser and the compressed form is the standard encoding other
// P-521 software reads.
//
// Decompression passes the point through math/big, which makes no
// constant-time claim, but it only ever handles public points. Every
// operation on a private scalar is a crypto/ecdh call.
type p521Group struct{}

// p521FieldSize is the length of an encoded P-521 field element or scalar.
const p521FieldSize = 66

func (p521Group) name() string    { return "P521" }
func (p521Group) scalarSize() int { return p521FieldSize }
func (p521Group) pointSize() int  { return 1 + p521FieldSize }

// scalar decodes a private scalar. The group order is just below 2^521, so
// the seven high bits of the 66-byte encoding are cleared first; without
// that, most uniform seeds would be out of range. What is left is rejected
// if it is zero or not below n, which for a uniform seed happens with
// probability below 2^-260. Callers check the length of b.
func (p521Group) scalar(b []byte) (*ecdh.PrivateKey, bool) {
	masked := append([]byte(nil), b...)
	masked[0] &= 0x01

	sk, err := ecdh.P521().NewPrivateKey(masked)
	if err != nil {
		return nil, false
	}

	return sk, true
}

func (g p521Group) basePoint(scalar []byte) ([]byte, bool) {
	sk, ok := g.scalar(scalar)
	if !ok {
		return nil, false
	}

	// The uncompressed encoding is 0x04, then x, then y. The compressed
	// encoding is 0x02 or 0x03 by the parity of y, then x.
	raw := sk.PublicKey().Bytes()
	out := make([]byte, g.pointSize())
	out[0] = 0x02 | raw[len(raw)-1]&1
	copy(out[1:], raw[1:1+p521FieldSize])

	return out, true
}

// publicKey decodes a compressed point. elliptic.UnmarshalCompressed rejects
// any length but 67 bytes, a prefix other than 0x02 or 0x03, an
// x-coordinate not below p, and an x for which no y is on the curve.
func (g p521Group) publicKey(point []byte) (*ecdh.PublicKey, bool) {
	x, y := elliptic.UnmarshalCompressed(elliptic.P521(), point)
	if x == nil {
		return nil, false
	}

	raw := make([]byte, 1+2*p521FieldSize)
	raw[0] = 0x04
	x.FillBytes(raw[1 : 1+p521FieldSize])
	y.FillBytes(raw[1+p521FieldSize:])

	// The point was checked above, so crypto/ecdh accepts it. Its own
	// check is kept rather than trusted to agree.
	pub, err := ecdh.P521().NewPublicKey(raw)
	if err != nil {
		return nil, false
	}

	return pub, true
}

func (g p521Group) dh(scalar, point []byte) ([]byte, bool) {
	sk, ok := g.scalar(scalar)
	if !ok {
		return nil, false
	}
	pub, ok := g.publicKey(point)
	if !ok {
		return nil, false
	}

	// ECDH returns the 66-byte x-coordinate of the shared point. The
	// group has prime order and the scalar is nonzero, so the result is
	// never the point at infinity and ECDH does not fail here.
	shared, err := sk.ECDH(pub)
	if err != nil {
		return nil, false
	}

	return shared, true
}
