package kem

import (
	"crypto/sha3"
	"crypto/subtle"
)

// This file is ML-KEM (FIPS 203) written with the module rank, the noise
// sampler and the ciphertext compression as parameters. The standard's three
// parameter sets fix all of them, and circl and the standard library hard
// code those sets, so neither can run at any other rank. Kaiburr needs
// exactly that: the same ring, modulus, transform and Fujisaki-Okamoto
// construction at ranks 7, 18 and 24, with a different noise distribution and
// no compression. The three standard sets run on this code too. Keeping one
// implementation for both means the Kaiburr sets inherit every check the
// code passes against circl and the standard library at ranks 2, 3 and 4.
//
// The code favors being easy to compare with FIPS 203 over speed. Secret
// values are handled without secret-dependent branches or table lookups, but
// the code has not been audited or measured for constant-time behavior.

const (
	// latticeN is the degree of the ring Z_q[X]/(X^256 + 1).
	latticeN = 256

	// latticeQ is the modulus.
	latticeQ = 3329

	// polyBytes is the size of a polynomial with 12-bit coefficients.
	polyBytes = 384

	// latticeSeedSize is the size of every seed and hash in the scheme.
	latticeSeedSize = 32
)

// fieldElement is an integer modulo q, always held fully reduced.
type fieldElement uint16

// poly is an element of the ring, in either the coefficient domain or the
// NTT domain. Which one is a matter of convention at each use.
type poly [latticeN]fieldElement

// feReduceOnce reduces a value below 2q.
func feReduceOnce(a uint16) fieldElement {
	x := a - latticeQ

	// If the subtraction wrapped, the top bit is set, and q is added back.
	x += (x >> 15) * latticeQ

	return fieldElement(x)
}

// feAdd returns a + b.
func feAdd(a, b fieldElement) fieldElement {
	return feReduceOnce(uint16(a + b))
}

// feSub returns a - b.
func feSub(a, b fieldElement) fieldElement {
	return feReduceOnce(uint16(a - b + latticeQ))
}

// feReduce reduces a value below 2q^2 by Barrett reduction. The multiplier is
// floor(2^24 / q). The estimated quotient is at most one too small on that
// range, so one conditional subtraction finishes the job.
func feReduce(a uint32) fieldElement {
	const barrettMultiplier = 5039

	quotient := uint32((uint64(a) * barrettMultiplier) >> 24)

	return feReduceOnce(uint16(a - quotient*latticeQ))
}

// feMul returns a * b.
func feMul(a, b fieldElement) fieldElement {
	return feReduce(uint32(a) * uint32(b))
}

// feAddMul returns a*b + c*d.
func feAddMul(a, b, c, d fieldElement) fieldElement {
	return feReduce(uint32(a)*uint32(b) + uint32(c)*uint32(d))
}

// zetas holds 17^BitRev7(i) and gammas holds 17^(2*BitRev7(i)+1), the roots
// the transform and the base-case multiplication use. They are computed at
// start-up from the definition in FIPS 203, section 4.3, so there is no table
// to mistype.
var zetas, gammas = func() ([128]fieldElement, [128]fieldElement) {
	var z, g [128]fieldElement

	pow := func(e int) fieldElement {
		r := fieldElement(1)
		for range e {
			r = feMul(r, 17)
		}

		return r
	}

	for i := range 128 {
		rev := 0
		for bit := range 7 {
			rev |= ((i >> bit) & 1) << (6 - bit)
		}
		z[i] = pow(rev)
		g[i] = pow(2*rev + 1)
	}

	return z, g
}()

// ntt maps a polynomial to the NTT domain in place (FIPS 203, algorithm 9).
func ntt(f *poly) {
	k := 1
	for length := 128; length >= 2; length /= 2 {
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
}

// invNTT maps a polynomial back to the coefficient domain in place (FIPS 203,
// algorithm 10).
func invNTT(f *poly) {
	k := 127
	for length := 2; length <= 128; length *= 2 {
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

	// 3303 is the inverse of 128 modulo q.
	for i := range f {
		f[i] = feMul(f[i], 3303)
	}
}

// addMulNTT adds the product of two NTT-domain polynomials to acc (FIPS 203,
// algorithms 11 and 12). Every term is reduced as it is added, so the sum
// stays reduced at any rank. Implementations that accumulate unreduced
// products overflow above rank 4.
func addMulNTT(acc, f, g *poly) {
	for i := range 128 {
		a0, a1 := f[2*i], f[2*i+1]
		b0, b1 := g[2*i], g[2*i+1]

		c0 := feAddMul(a0, b0, feMul(a1, b1), gammas[i])
		c1 := feAddMul(a0, b1, a1, b0)

		acc[2*i] = feAdd(acc[2*i], c0)
		acc[2*i+1] = feAdd(acc[2*i+1], c1)
	}
}

// polyAdd adds g to f in place.
func polyAdd(f, g *poly) {
	for i := range f {
		f[i] = feAdd(f[i], g[i])
	}
}

// sampleUniform expands the public seed into one entry of the matrix, already
// in the NTT domain, by rejection sampling (FIPS 203, algorithm 7). The two
// index bytes are absorbed in the order given.
func sampleUniform(f *poly, rho []byte, a, b byte) {
	xof := sha3.NewSHAKE128()
	xof.Write(rho)
	xof.Write([]byte{a, b})

	var buf [3 * 56]byte
	for j := 0; j < latticeN; {
		xof.Read(buf[:])
		for i := 0; i < len(buf) && j < latticeN; i += 3 {
			d1 := uint16(buf[i]) | uint16(buf[i+1]&0x0f)<<8
			d2 := uint16(buf[i+1])>>4 | uint16(buf[i+2])<<4

			if d1 < latticeQ {
				f[j] = fieldElement(d1)
				j++
			}
			if d2 < latticeQ && j < latticeN {
				f[j] = fieldElement(d2)
				j++
			}
		}
	}
}

// noiseSampler turns pseudo-random bytes into a polynomial with small
// coefficients. bits is how many input bits one coefficient consumes.
type noiseSampler struct {
	bits   int
	sample func(f *poly, buf []byte)
}

// bitAt returns bit i of buf, counting from the least significant bit of the
// first byte.
func bitAt(buf []byte, i int) uint16 {
	return uint16(buf[i>>3]>>(i&7)) & 1
}

// cbd2 is the centered binomial distribution with eta = 2 (FIPS 203,
// algorithm 8), the noise of ML-KEM-768 and ML-KEM-1024 and of the encryption
// error terms of ML-KEM-512. A coefficient is the sum of two bits minus the
// sum of the next two.
var cbd2 = noiseSampler{
	bits: 4,
	sample: func(f *poly, buf []byte) {
		for i := range f {
			b := 4 * i
			x := bitAt(buf, b) + bitAt(buf, b+1)
			y := bitAt(buf, b+2) + bitAt(buf, b+3)
			f[i] = feSub(fieldElement(x), fieldElement(y))
		}
	},
}

// cbd3 is the centered binomial distribution with eta = 3, which ML-KEM-512
// uses for its keys and its encryption randomness. A coefficient is the sum
// of three bits minus the sum of the next three.
var cbd3 = noiseSampler{
	bits: 6,
	sample: func(f *poly, buf []byte) {
		for i := range f {
			b := 6 * i
			x := bitAt(buf, b) + bitAt(buf, b+1) + bitAt(buf, b+2)
			y := bitAt(buf, b+3) + bitAt(buf, b+4) + bitAt(buf, b+5)
			f[i] = feSub(fieldElement(x), fieldElement(y))
		}
	},
}

// kaiburrNoise returns the sampler for Kaiburr's noise family f(t) (the
// paper's algorithm 1, with the bit order of its section 6.2). A coefficient
// takes t bits a_1 to a_t, least significant first, and is
//
//	(2*a_t - 1) * (1 - a_1 + 2 * a_1*a_2*...*a_(t-1)).
//
// The magnitude is 2 with probability 2^-(t-1) and 1 with probability 1/2,
// and the last bit is the sign, which gives the distribution the paper
// defines: plus or minus 2 with probability 2^-t each, plus or minus 1 with
// probability 1/4 each. At t = 4 that is the same distribution as cbd2,
// sampled by a different map from bits to values.
func kaiburrNoise(t int) noiseSampler {
	return noiseSampler{
		bits: t,
		sample: func(f *poly, buf []byte) {
			for i := range f {
				b := t * i

				a1 := bitAt(buf, b)
				prod := a1
				for j := 1; j < t-1; j++ {
					prod &= bitAt(buf, b+j)
				}
				sign := bitAt(buf, b+t-1)

				// Select between the magnitude and its
				// negation without branching on the sign.
				mag := fieldElement(1 - a1 + 2*prod)
				neg := feSub(0, mag)
				mask := -sign
				f[i] = fieldElement(
					uint16(mag)&mask | uint16(neg)&^mask,
				)
			}
		},
	}
}

// compress maps a field element to d bits: round(2^d / q * x) mod 2^d (FIPS
// 203, section 4.2.1). The division by q is a multiplication by a rounded-up
// 2^36 / q, which is exact for every dividend that can occur, and keeps a
// division instruction away from secret data.
func compress(x fieldElement, d int) uint16 {
	const magic = 20642679

	dividend := uint64(x)<<d + latticeQ/2
	quotient := (dividend * magic) >> 36

	return uint16(quotient) & (1<<d - 1)
}

// decompress maps d bits back to a field element: round(q / 2^d * y).
func decompress(y uint16, d int) fieldElement {
	return fieldElement((uint32(y)*latticeQ + 1<<(d-1)) >> d)
}

// packBits appends each value to out as d bits of one little-endian bit
// string (FIPS 203, algorithm 5). Every value must be below 2^d: the values
// are not masked, so a larger one would spill into its neighbor.
func packBits(out []byte, values *[latticeN]uint16, d int) []byte {
	var acc uint32
	var n int
	for _, v := range values {
		acc |= uint32(v) << n
		n += d
		for n >= 8 {
			out = append(out, byte(acc))
			acc >>= 8
			n -= 8
		}
	}

	return out
}

// unpackBits reads 256 d-bit values from b (FIPS 203, algorithm 6).
func unpackBits(values *[latticeN]uint16, b []byte, d int) {
	var acc uint32
	var n, pos int
	for i := range values {
		for n < d {
			acc |= uint32(b[pos]) << n
			pos++
			n += 8
		}
		values[i] = uint16(acc) & (1<<d - 1)
		acc >>= d
		n -= d
	}
}

// encodePoly appends f to out with d bits per coefficient. At d = 12 the
// coefficients are written as they are. Below that they are compressed first.
func encodePoly(out []byte, f *poly, d int) []byte {
	var values [latticeN]uint16
	for i, c := range f {
		if d == 12 {
			values[i] = uint16(c)
		} else {
			values[i] = compress(c, d)
		}
	}

	return packBits(out, &values, d)
}

// decodePoly reads a polynomial with d bits per coefficient. At d = 12 it
// reports whether every value was below q, and reduces any that were not. A
// public key with such a value is invalid. A ciphertext with one is not
// rejected here: its re-encryption cannot match it, so decapsulation rejects
// it implicitly, as the reference implementation does.
func decodePoly(f *poly, b []byte, d int) bool {
	var values [latticeN]uint16
	unpackBits(&values, b, d)

	canonical := true
	for i, v := range values {
		if d == 12 {
			canonical = canonical && v < latticeQ
			f[i] = feReduceOnce(v)
		} else {
			f[i] = decompress(v, d)
		}
	}

	return canonical
}

// latticeScheme is ML-KEM at an arbitrary module rank. It implements Scheme.
type latticeScheme struct {
	name string

	// k is the module rank.
	k int

	// noise samples the secret and the error of a key, and the
	// randomness vector of an encryption (eta_1 in FIPS 203).
	noise noiseSampler

	// encNoise samples the two error terms of an encryption (eta_2).
	// Only ML-KEM-512 uses a different distribution here.
	encNoise noiseSampler

	// du and dv are the bits per coefficient of the two ciphertext
	// parts. 12 means no compression.
	du, dv int
}

// latticePublicKey is a parsed encapsulation key.
type latticePublicKey struct {
	scheme *latticeScheme

	// t is the public vector, in the NTT domain.
	t []poly

	// rho is the seed of the public matrix.
	rho [latticeSeedSize]byte

	// h is the hash of the encoded key, which encapsulation binds into
	// the shared secret.
	h [latticeSeedSize]byte

	raw []byte
}

// Bytes returns the wire encoding of the key.
func (p *latticePublicKey) Bytes() []byte {
	return p.raw
}

// latticePrivateKey is a decapsulation key.
type latticePrivateKey struct {
	pub *latticePublicKey

	// s is the secret vector, in the NTT domain.
	s []poly

	// z is the seed of the secret returned for a rejected ciphertext.
	z [latticeSeedSize]byte
}

// Public returns the matching encapsulation key.
func (p *latticePrivateKey) Public() PublicKey {
	return p.pub
}

// Name returns the scheme name.
func (l *latticeScheme) Name() string {
	return l.name
}

// PublicKeySize returns the encoded public key length.
func (l *latticeScheme) PublicKeySize() int {
	return l.k*polyBytes + latticeSeedSize
}

// CiphertextSize returns the ciphertext length.
func (l *latticeScheme) CiphertextSize() int {
	return (l.k*l.du + l.dv) * latticeN / 8
}

// KeySeedSize returns the key derivation seed length: the seeds FIPS 203
// calls d and z, in that order.
func (l *latticeScheme) KeySeedSize() int {
	return 2 * latticeSeedSize
}

// EncapSeedSize returns the encapsulation seed length: the message FIPS 203
// calls m.
func (l *latticeScheme) EncapSeedSize() int {
	return latticeSeedSize
}

// sampleNoise fills f with noise from the given sampler, seed and counter, and
// advances the counter (the PRF of FIPS 203, section 4.1).
func sampleNoise(noise noiseSampler, f *poly, seed []byte, counter *byte) {
	buf := make([]byte, noise.bits*latticeN/8)

	xof := sha3.NewSHAKE256()
	xof.Write(seed)
	xof.Write([]byte{*counter})
	xof.Read(buf)
	*counter++

	noise.sample(f, buf)
}

// DeriveKeyPair derives a key pair from seed (FIPS 203, algorithms 13 and
// 16).
func (l *latticeScheme) DeriveKeyPair(seed []byte) (PrivateKey, error) {
	if len(seed) != l.KeySeedSize() {
		return nil, ErrSeed
	}
	d, z := seed[:latticeSeedSize], seed[latticeSeedSize:]

	// The rank is hashed in with the seed, so one seed yields unrelated
	// keys at different ranks.
	g := sha3.Sum512(append(append([]byte(nil), d...), byte(l.k)))
	rho, sigma := g[:latticeSeedSize], g[latticeSeedSize:]

	var counter byte
	s := make([]poly, l.k)
	for i := range s {
		sampleNoise(l.noise, &s[i], sigma, &counter)
	}
	e := make([]poly, l.k)
	for i := range e {
		sampleNoise(l.noise, &e[i], sigma, &counter)
	}
	for i := range s {
		ntt(&s[i])
		ntt(&e[i])
	}

	// t = A*s + e, with A[i][j] expanded from rho as it is needed.
	t := make([]poly, l.k)
	raw := make([]byte, 0, l.PublicKeySize())
	var a poly
	for i := range t {
		for j := range s {
			sampleUniform(&a, rho, byte(j), byte(i))
			addMulNTT(&t[i], &a, &s[j])
		}
		polyAdd(&t[i], &e[i])
		raw = encodePoly(raw, &t[i], 12)
	}
	raw = append(raw, rho...)

	pub := &latticePublicKey{scheme: l, t: t, raw: raw}
	copy(pub.rho[:], rho)
	pub.h = sha3.Sum256(raw)

	sk := &latticePrivateKey{pub: pub, s: s}
	copy(sk.z[:], z)

	return sk, nil
}

// ParsePublicKey decodes an encoded public key. It rejects a key with a
// coefficient that is not reduced modulo q, which is the modulus check of
// FIPS 203, section 7.2.
func (l *latticeScheme) ParsePublicKey(b []byte) (PublicKey, error) {
	if len(b) != l.PublicKeySize() {
		return nil, ErrPublicKey
	}

	pub := &latticePublicKey{
		scheme: l,
		t:      make([]poly, l.k),
		raw:    append([]byte(nil), b...),
	}
	for i := range pub.t {
		if !decodePoly(&pub.t[i], b[i*polyBytes:], 12) {
			return nil, ErrPublicKey
		}
	}
	copy(pub.rho[:], b[l.k*polyBytes:])
	pub.h = sha3.Sum256(pub.raw)

	return pub, nil
}

// encrypt is the public-key encryption underneath the KEM (FIPS 203,
// algorithm 14): it encrypts the 32-byte message m to pk with all randomness
// derived from r.
func (l *latticeScheme) encrypt(pk *latticePublicKey, m, r []byte) []byte {
	var counter byte
	y := make([]poly, l.k)
	for i := range y {
		sampleNoise(l.noise, &y[i], r, &counter)
	}
	e1 := make([]poly, l.k)
	for i := range e1 {
		sampleNoise(l.encNoise, &e1[i], r, &counter)
	}
	var e2 poly
	sampleNoise(l.encNoise, &e2, r, &counter)

	for i := range y {
		ntt(&y[i])
	}

	// u = A^T*y + e1.
	ct := make([]byte, 0, l.CiphertextSize())
	var a poly
	for i := range l.k {
		var u poly
		for j := range y {
			sampleUniform(&a, pk.rho[:], byte(i), byte(j))
			addMulNTT(&u, &a, &y[j])
		}
		invNTT(&u)
		polyAdd(&u, &e1[i])
		ct = encodePoly(ct, &u, l.du)
	}

	// v = t^T*y + e2 + mu, where mu carries one message bit per
	// coefficient.
	var v, mu poly
	for i := range y {
		addMulNTT(&v, &pk.t[i], &y[i])
	}
	invNTT(&v)
	polyAdd(&v, &e2)
	decodePoly(&mu, m, 1)
	polyAdd(&v, &mu)

	return encodePoly(ct, &v, l.dv)
}

// decrypt recovers the 32-byte message from a ciphertext of the right length
// (FIPS 203, algorithm 15).
func (l *latticeScheme) decrypt(sk *latticePrivateKey, ct []byte) []byte {
	uBytes := l.du * latticeN / 8

	// w = v - s^T*u.
	var acc poly
	for i := range sk.s {
		var u poly
		decodePoly(&u, ct[i*uBytes:], l.du)
		ntt(&u)
		addMulNTT(&acc, &sk.s[i], &u)
	}
	invNTT(&acc)

	var w poly
	decodePoly(&w, ct[l.k*uBytes:], l.dv)
	for i := range w {
		w[i] = feSub(w[i], acc[i])
	}

	return encodePoly(make([]byte, 0, latticeSeedSize), &w, 1)
}

// deriveSecret computes the shared secret and the encryption randomness from
// a message and the hash of the public key.
func deriveSecret(m, h []byte) (ss [SharedSecretSize]byte, r []byte) {
	g := sha3.Sum512(append(append([]byte(nil), m...), h...))
	copy(ss[:], g[:latticeSeedSize])

	return ss, g[latticeSeedSize:]
}

// Encapsulate produces a ciphertext for pk and the secret it carries (FIPS
// 203, algorithm 17).
func (l *latticeScheme) Encapsulate(pk PublicKey, seed []byte) ([]byte,
	[SharedSecretSize]byte, error) {

	var ss [SharedSecretSize]byte

	lpk, ok := pk.(*latticePublicKey)
	if !ok || lpk.scheme != l {
		return nil, ss, ErrKeyType
	}
	if len(seed) != l.EncapSeedSize() {
		return nil, ss, ErrSeed
	}

	ss, r := deriveSecret(seed, lpk.h[:])

	return l.encrypt(lpk, seed, r), ss, nil
}

// Decapsulate recovers the secret carried by ct (FIPS 203, algorithm 18). A
// ciphertext of the right length never fails: if it is not what encryption of
// the decrypted message produces, the result is a secret derived from the
// private seed z and the ciphertext.
func (l *latticeScheme) Decapsulate(sk PrivateKey,
	ct []byte) ([SharedSecretSize]byte, error) {

	var ss [SharedSecretSize]byte

	lsk, ok := sk.(*latticePrivateKey)
	if !ok || lsk.pub.scheme != l {
		return ss, ErrKeyType
	}
	if len(ct) != l.CiphertextSize() {
		return ss, ErrCiphertext
	}

	m := l.decrypt(lsk, ct)
	ss, r := deriveSecret(m, lsk.pub.h[:])

	var reject [SharedSecretSize]byte
	xof := sha3.NewSHAKE256()
	xof.Write(lsk.z[:])
	xof.Write(ct)
	xof.Read(reject[:])

	same := subtle.ConstantTimeCompare(ct, l.encrypt(lsk.pub, m, r))
	subtle.ConstantTimeCopy(1-same, ss[:], reject[:])

	return ss, nil
}
