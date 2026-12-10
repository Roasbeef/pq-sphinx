// Package kem defines the key encapsulation interface that the onion packet
// code is written against, along with the schemes that implement it.
//
// The packet format needs exactly three things from its public-key primitive:
// a key pair, a way to encapsulate a fresh 32-byte secret to a public key, and
// a way to recover that secret from the ciphertext. Nothing in the packet code
// knows which scheme it is running, so swapping ML-KEM for a hybrid, or for a
// higher-margin lattice scheme such as Kaiburr, is a matter of supplying
// another Scheme value. The only scheme properties that reach the wire format
// are the two sizes, PublicKeySize and CiphertextSize.
//
// Every scheme here is deterministic given its seeds. Callers that want fresh
// randomness use GenerateKey and Encapsulate, which draw the seed from an
// io.Reader. Keeping the randomness outside the scheme is what makes test
// vectors reproducible.
package kem

import (
	"errors"
	"fmt"
	"io"
)

// SharedSecretSize is the size in bytes of the secret every scheme produces.
// The onion key schedule assumes this size, so a scheme with a longer native
// secret must hash it down itself.
const SharedSecretSize = 32

var (
	// ErrKeyType is returned when a key that belongs to one scheme is
	// handed to another.
	ErrKeyType = errors.New("kem: key belongs to a different scheme")

	// ErrSeed is returned when a seed has the wrong length, or encodes a
	// value the scheme cannot use, such as an out-of-range scalar.
	ErrSeed = errors.New("kem: invalid seed")

	// ErrPublicKey is returned when a public key fails to parse or
	// validate.
	ErrPublicKey = errors.New("kem: invalid public key")

	// ErrCiphertext is returned when a ciphertext is malformed in a way
	// the scheme detects explicitly, such as a wrong length or an invalid
	// curve point. Lattice schemes reject implicitly instead: a mauled
	// ciphertext of the right length decapsulates to an unrelated secret.
	ErrCiphertext = errors.New("kem: invalid ciphertext")
)

// PublicKey is an encapsulation key. A node advertises one of these, and a
// sender encapsulates to it.
type PublicKey interface {
	// Bytes returns the wire encoding of the key. The caller must not
	// modify the returned slice.
	Bytes() []byte
}

// PrivateKey is a decapsulation key.
type PrivateKey interface {
	// Public returns the matching encapsulation key.
	Public() PublicKey
}

// Scheme is one concrete KEM. Implementations must be safe for concurrent
// use, and must provide IND-CCA2 security: the packet format hands attacker
// chosen ciphertexts to Decapsulate and reveals, through the packet HMAC
// check, whether the resulting secret was the expected one.
type Scheme interface {
	// Name is a stable, human-readable identifier such as "ML-KEM-768".
	Name() string

	// PublicKeySize is the length in bytes of an encoded public key.
	PublicKeySize() int

	// CiphertextSize is the length in bytes of a ciphertext. This is the
	// per-hop cost the scheme adds to an onion packet.
	CiphertextSize() int

	// KeySeedSize is the length of the seed DeriveKeyPair consumes.
	KeySeedSize() int

	// EncapSeedSize is the length of the seed Encapsulate consumes.
	EncapSeedSize() int

	// DeriveKeyPair deterministically derives a key pair from seed, which
	// must be KeySeedSize bytes of uniform randomness.
	DeriveKeyPair(seed []byte) (PrivateKey, error)

	// ParsePublicKey decodes and validates an encoded public key.
	ParsePublicKey(b []byte) (PublicKey, error)

	// Encapsulate produces a ciphertext for pk and the secret it carries.
	// The result is a deterministic function of pk and seed, which must
	// be EncapSeedSize bytes of uniform randomness that is never reused.
	Encapsulate(pk PublicKey, seed []byte) (ct []byte,
		ss [SharedSecretSize]byte, err error)

	// Decapsulate recovers the secret carried by ct. Every failure that
	// depends on ct must wrap ErrCiphertext. The packet code reports that
	// error exactly as it reports a failed HMAC, and passes any other
	// error to the caller, so a different error for a bad ciphertext
	// would tell a sender which of the two happened.
	Decapsulate(sk PrivateKey, ct []byte) ([SharedSecretSize]byte, error)
}

// GenerateKey creates a fresh key pair for s using randomness from rand.
func GenerateKey(s Scheme, rand io.Reader) (PrivateKey, error) {
	seed := make([]byte, s.KeySeedSize())
	if _, err := io.ReadFull(rand, seed); err != nil {
		return nil, fmt.Errorf("kem: reading key seed: %w", err)
	}

	return s.DeriveKeyPair(seed)
}

// Encapsulate encapsulates to pk under s using randomness from rand.
func Encapsulate(s Scheme, rand io.Reader, pk PublicKey) ([]byte,
	[SharedSecretSize]byte, error) {

	seed := make([]byte, s.EncapSeedSize())
	if _, err := io.ReadFull(rand, seed); err != nil {
		var zero [SharedSecretSize]byte
		return nil, zero, fmt.Errorf("kem: reading encapsulation "+
			"seed: %w", err)
	}

	return s.Encapsulate(pk, seed)
}

// All returns every implemented scheme, in a stable order. The hybrids listed
// are the pairings the specification names, not every possible combination.
func All() []Scheme {
	return []Scheme{
		MLKEM512, MLKEM768, MLKEM1024,
		Kaiburr1792, Kaiburr4608, Kaiburr6144,
		DHKEMSecp256k1, DHKEMSecp384k1, DHKEMSecp512k1, DHKEMP521,
		Secp256k1MLKEM768, Secp384k1MLKEM768, Secp384k1MLKEM1024,
		Secp512k1MLKEM768, Secp512k1MLKEM1024,
		P521MLKEM768, P521MLKEM1024,
	}
}

// ByName returns the implemented scheme with the given name.
func ByName(name string) (Scheme, bool) {
	for _, s := range All() {
		if s.Name() == name {
			return s, true
		}
	}

	return nil, false
}
