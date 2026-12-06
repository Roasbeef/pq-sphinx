package kem

// Sizes describes the wire footprint of a KEM. It lets the packet-size
// tooling reason about a scheme, or about a pairing of two schemes that has
// no Scheme value of its own, without running either.
type Sizes struct {
	// Name identifies the scheme.
	Name string

	// PublicKey is the encoded public key length in bytes.
	PublicKey int

	// Ciphertext is the ciphertext length in bytes.
	Ciphertext int
}

// SizesOf returns the wire footprint of an implemented scheme.
func SizesOf(s Scheme) Sizes {
	return Sizes{
		Name:       s.Name(),
		PublicKey:  s.PublicKeySize(),
		Ciphertext: s.CiphertextSize(),
	}
}

// Plus returns the footprint of the hybrid of s and other, which is the sum
// of the two, as NewHybrid produces.
func (s Sizes) Plus(other Sizes) Sizes {
	return Sizes{
		Name:       s.Name + "+" + other.Name,
		PublicKey:  s.PublicKey + other.PublicKey,
		Ciphertext: s.Ciphertext + other.Ciphertext,
	}
}
