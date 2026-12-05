package kem

// Sizes describes the wire footprint of a KEM without implementing it. It
// lets the packet-size tooling reason about schemes that have no Go
// implementation yet.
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

// The Kaiburr parameter sets of Adhikari, Lyubashevsky and Schwabe,
// "Kaiburr: ML-KEM at (much) higher security" (eprint 2026/2730), Table 4.
// Kaiburr is ML-KEM with a larger module rank k, a generalized noise
// distribution, and no ciphertext compression, so a public key is 384k+32
// bytes and a ciphertext is 384(k+1) bytes. It keeps the KeyGen, Encaps and
// Decaps interface of ML-KEM, which is why it fits Scheme unchanged. There is
// no Go implementation in this module yet.
var (
	// Kaiburr1792 has module rank 7.
	Kaiburr1792 = Sizes{Name: "Kaiburr-1792", PublicKey: 2720, Ciphertext: 3072}

	// Kaiburr4608 has module rank 18.
	Kaiburr4608 = Sizes{Name: "Kaiburr-4608", PublicKey: 6944, Ciphertext: 7296}

	// Kaiburr6144 has module rank 24.
	Kaiburr6144 = Sizes{Name: "Kaiburr-6144", PublicKey: 9248, Ciphertext: 9600}
)
