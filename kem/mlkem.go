package kem

import (
	"fmt"

	ckem "github.com/cloudflare/circl/kem"
	"github.com/cloudflare/circl/kem/mlkem/mlkem1024"
	"github.com/cloudflare/circl/kem/mlkem/mlkem512"
	"github.com/cloudflare/circl/kem/mlkem/mlkem768"
)

// The three FIPS 203 parameter sets. They are backed by circl, because it
// covers ML-KEM-512 and exposes derandomized encapsulation, neither of which
// the standard library's crypto/mlkem does. The tests check that the 768 and
// 1024 sets agree with crypto/mlkem key for key and secret for secret.
var (
	// MLKEM512 is ML-KEM-512, NIST security category 1.
	MLKEM512 Scheme = &circlScheme{name: "ML-KEM-512", s: mlkem512.Scheme()}

	// MLKEM768 is ML-KEM-768, NIST security category 3.
	MLKEM768 Scheme = &circlScheme{name: "ML-KEM-768", s: mlkem768.Scheme()}

	// MLKEM1024 is ML-KEM-1024, NIST security category 5.
	MLKEM1024 Scheme = &circlScheme{
		name: "ML-KEM-1024", s: mlkem1024.Scheme(),
	}
)

// circlScheme adapts any circl KEM with a 32-byte shared secret to Scheme.
type circlScheme struct {
	name string
	s    ckem.Scheme
}

// circlPublicKey is a parsed circl public key with its encoding cached.
type circlPublicKey struct {
	scheme *circlScheme
	pk     ckem.PublicKey
	raw    []byte
}

// Bytes returns the wire encoding of the key.
func (p *circlPublicKey) Bytes() []byte {
	return p.raw
}

// circlPrivateKey is a circl private key and its public half.
type circlPrivateKey struct {
	sk  ckem.PrivateKey
	pub *circlPublicKey
}

// Public returns the matching encapsulation key.
func (p *circlPrivateKey) Public() PublicKey {
	return p.pub
}

// Name returns the scheme name.
func (c *circlScheme) Name() string {
	return c.name
}

// PublicKeySize returns the encoded public key length.
func (c *circlScheme) PublicKeySize() int {
	return c.s.PublicKeySize()
}

// CiphertextSize returns the ciphertext length.
func (c *circlScheme) CiphertextSize() int {
	return c.s.CiphertextSize()
}

// KeySeedSize returns the key derivation seed length.
func (c *circlScheme) KeySeedSize() int {
	return c.s.SeedSize()
}

// EncapSeedSize returns the encapsulation seed length.
func (c *circlScheme) EncapSeedSize() int {
	return c.s.EncapsulationSeedSize()
}

// DeriveKeyPair derives a key pair from seed.
func (c *circlScheme) DeriveKeyPair(seed []byte) (PrivateKey, error) {
	if len(seed) != c.s.SeedSize() {
		return nil, ErrSeed
	}

	pk, sk := c.s.DeriveKeyPair(seed)
	raw, err := pk.MarshalBinary()
	if err != nil {
		return nil, fmt.Errorf("kem: encoding public key: %w", err)
	}

	return &circlPrivateKey{
		sk:  sk,
		pub: &circlPublicKey{scheme: c, pk: pk, raw: raw},
	}, nil
}

// ParsePublicKey decodes and validates an encoded public key.
func (c *circlScheme) ParsePublicKey(b []byte) (PublicKey, error) {
	if len(b) != c.s.PublicKeySize() {
		return nil, ErrPublicKey
	}

	pk, err := c.s.UnmarshalBinaryPublicKey(b)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrPublicKey, err)
	}

	return &circlPublicKey{
		scheme: c, pk: pk, raw: append([]byte(nil), b...),
	}, nil
}

// Encapsulate produces a ciphertext for pk and the secret it carries.
func (c *circlScheme) Encapsulate(pk PublicKey, seed []byte) ([]byte,
	[SharedSecretSize]byte, error) {

	var ss [SharedSecretSize]byte

	cpk, ok := pk.(*circlPublicKey)
	if !ok || cpk.scheme != c {
		return nil, ss, ErrKeyType
	}
	if len(seed) != c.s.EncapsulationSeedSize() {
		return nil, ss, ErrSeed
	}

	ct, secret, err := c.s.EncapsulateDeterministically(cpk.pk, seed)
	if err != nil {
		return nil, ss, fmt.Errorf("kem: encapsulating: %w", err)
	}
	copy(ss[:], secret)

	return ct, ss, nil
}

// Decapsulate recovers the secret carried by ct.
func (c *circlScheme) Decapsulate(sk PrivateKey,
	ct []byte) ([SharedSecretSize]byte, error) {

	var ss [SharedSecretSize]byte

	csk, ok := sk.(*circlPrivateKey)
	if !ok || csk.pub.scheme != c {
		return ss, ErrKeyType
	}
	if len(ct) != c.s.CiphertextSize() {
		return ss, ErrCiphertext
	}

	secret, err := c.s.Decapsulate(csk.sk, ct)
	if err != nil {
		return ss, fmt.Errorf("%w: %v", ErrCiphertext, err)
	}
	copy(ss[:], secret)

	return ss, nil
}
