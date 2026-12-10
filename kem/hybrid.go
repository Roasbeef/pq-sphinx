package kem

import (
	"crypto/hmac"
	"crypto/sha256"
)

// The hybrid pairings the specification names. Each pairs a classical
// Diffie-Hellman KEM with a lattice KEM, so that the result is secure as long
// as either half is.
var (
	// Secp256k1MLKEM768 pairs today's Lightning curve with ML-KEM-768.
	Secp256k1MLKEM768 = NewHybrid(DHKEMSecp256k1, MLKEM768)

	// Secp384k1MLKEM768 pairs secp384k1 with ML-KEM-768.
	Secp384k1MLKEM768 = NewHybrid(DHKEMSecp384k1, MLKEM768)

	// Secp384k1MLKEM1024 pairs secp384k1 with ML-KEM-1024.
	Secp384k1MLKEM1024 = NewHybrid(DHKEMSecp384k1, MLKEM1024)

	// Secp512k1MLKEM768 pairs secp512k1 with ML-KEM-768.
	Secp512k1MLKEM768 = NewHybrid(DHKEMSecp512k1, MLKEM768)

	// Secp512k1MLKEM1024 pairs secp512k1 with ML-KEM-1024.
	Secp512k1MLKEM1024 = NewHybrid(DHKEMSecp512k1, MLKEM1024)

	// P521MLKEM768 pairs NIST P-521 with ML-KEM-768.
	P521MLKEM768 = NewHybrid(DHKEMP521, MLKEM768)

	// P521MLKEM1024 pairs NIST P-521 with ML-KEM-1024.
	P521MLKEM1024 = NewHybrid(DHKEMP521, MLKEM1024)
)

// hybrid combines two KEMs into one. Public keys, ciphertexts and seeds are
// the concatenation of the halves, first then second. The secret comes from
// the split-key PRF combiner of Giacon, Heuer and Poettering ("KEM
// Combiners", eprint 2018/024), which Stainton's paper also uses: each half's
// secret keys a PRF over both ciphertexts, and the outputs are XORed. The
// combined KEM is IND-CCA2 if either half is.
type hybrid struct {
	first, second Scheme
}

// NewHybrid returns the hybrid of first and second.
func NewHybrid(first, second Scheme) Scheme {
	return &hybrid{first: first, second: second}
}

// hybridPublicKey is the pair of public keys with the joint encoding cached.
type hybridPublicKey struct {
	scheme        *hybrid
	first, second PublicKey
	raw           []byte
}

// Bytes returns the wire encoding of the key.
func (p *hybridPublicKey) Bytes() []byte {
	return p.raw
}

// hybridPrivateKey is the pair of private keys.
type hybridPrivateKey struct {
	first, second PrivateKey
	pub           *hybridPublicKey
}

// Public returns the matching encapsulation key.
func (p *hybridPrivateKey) Public() PublicKey {
	return p.pub
}

// Name returns the scheme name.
func (h *hybrid) Name() string {
	return h.first.Name() + "+" + h.second.Name()
}

// PublicKeySize returns the encoded public key length.
func (h *hybrid) PublicKeySize() int {
	return h.first.PublicKeySize() + h.second.PublicKeySize()
}

// CiphertextSize returns the ciphertext length.
func (h *hybrid) CiphertextSize() int {
	return h.first.CiphertextSize() + h.second.CiphertextSize()
}

// KeySeedSize returns the key derivation seed length.
func (h *hybrid) KeySeedSize() int {
	return h.first.KeySeedSize() + h.second.KeySeedSize()
}

// EncapSeedSize returns the encapsulation seed length.
func (h *hybrid) EncapSeedSize() int {
	return h.first.EncapSeedSize() + h.second.EncapSeedSize()
}

// newPublicKey joins two parsed public keys.
func (h *hybrid) newPublicKey(first, second PublicKey) *hybridPublicKey {
	raw := make([]byte, 0, h.PublicKeySize())
	raw = append(raw, first.Bytes()...)
	raw = append(raw, second.Bytes()...)

	return &hybridPublicKey{
		scheme: h, first: first, second: second, raw: raw,
	}
}

// DeriveKeyPair derives each half's key pair from its share of seed.
func (h *hybrid) DeriveKeyPair(seed []byte) (PrivateKey, error) {
	if len(seed) != h.KeySeedSize() {
		return nil, ErrSeed
	}

	split := h.first.KeySeedSize()
	first, err := h.first.DeriveKeyPair(seed[:split])
	if err != nil {
		return nil, err
	}
	second, err := h.second.DeriveKeyPair(seed[split:])
	if err != nil {
		return nil, err
	}

	return &hybridPrivateKey{
		first:  first,
		second: second,
		pub:    h.newPublicKey(first.Public(), second.Public()),
	}, nil
}

// ParsePublicKey decodes and validates an encoded public key.
func (h *hybrid) ParsePublicKey(b []byte) (PublicKey, error) {
	if len(b) != h.PublicKeySize() {
		return nil, ErrPublicKey
	}

	split := h.first.PublicKeySize()
	first, err := h.first.ParsePublicKey(b[:split])
	if err != nil {
		return nil, err
	}
	second, err := h.second.ParsePublicKey(b[split:])
	if err != nil {
		return nil, err
	}

	return h.newPublicKey(first, second), nil
}

// combine is the split-key PRF. HMAC-SHA256 keyed by each half's secret is
// the PRF, and the index byte keeps the two instances distinct.
func (h *hybrid) combine(ss1, ss2 [SharedSecretSize]byte,
	ct []byte) [SharedSecretSize]byte {

	prf := func(key [SharedSecretSize]byte, index byte) []byte {
		mac := hmac.New(sha256.New, key[:])
		mac.Write([]byte("pq-sphinx/hybrid/" + h.Name()))
		mac.Write([]byte{index})
		mac.Write(ct)

		return mac.Sum(nil)
	}

	var ss [SharedSecretSize]byte
	a, b := prf(ss1, 1), prf(ss2, 2)
	for i := range ss {
		ss[i] = a[i] ^ b[i]
	}

	return ss
}

// Encapsulate produces a ciphertext for pk and the secret it carries.
func (h *hybrid) Encapsulate(pk PublicKey, seed []byte) ([]byte,
	[SharedSecretSize]byte, error) {

	var zero [SharedSecretSize]byte

	hpk, ok := pk.(*hybridPublicKey)
	if !ok || hpk.scheme != h {
		return nil, zero, ErrKeyType
	}
	if len(seed) != h.EncapSeedSize() {
		return nil, zero, ErrSeed
	}

	split := h.first.EncapSeedSize()
	ct1, ss1, err := h.first.Encapsulate(hpk.first, seed[:split])
	if err != nil {
		return nil, zero, err
	}
	ct2, ss2, err := h.second.Encapsulate(hpk.second, seed[split:])
	if err != nil {
		return nil, zero, err
	}

	ct := make([]byte, 0, h.CiphertextSize())
	ct = append(ct, ct1...)
	ct = append(ct, ct2...)

	return ct, h.combine(ss1, ss2, ct), nil
}

// Decapsulate recovers the secret carried by ct.
func (h *hybrid) Decapsulate(sk PrivateKey,
	ct []byte) ([SharedSecretSize]byte, error) {

	var zero [SharedSecretSize]byte

	hsk, ok := sk.(*hybridPrivateKey)
	if !ok || hsk.pub.scheme != h {
		return zero, ErrKeyType
	}
	if len(ct) != h.CiphertextSize() {
		return zero, ErrCiphertext
	}

	split := h.first.CiphertextSize()
	ss1, err := h.first.Decapsulate(hsk.first, ct[:split])
	if err != nil {
		return zero, err
	}
	ss2, err := h.second.Decapsulate(hsk.second, ct[split:])
	if err != nil {
		return zero, err
	}

	return h.combine(ss1, ss2, ct), nil
}
