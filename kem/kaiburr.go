package kem

// The Kaiburr parameter sets of Adhikari, Lyubashevsky and Schwabe,
// "Kaiburr: ML-KEM at (much) higher security" (eprint 2026/2730). Kaiburr is
// ML-KEM with a larger module rank k, the noise family f(t) in place of the
// centered binomial, and no ciphertext compression, so a public key is
// 384k+32 bytes and a ciphertext is 384(k+1) bytes. The ring, the modulus,
// the transform, the hashes and the Fujisaki-Okamoto construction are those
// of FIPS 203, which is why the sets are three more instances of the generic
// implementation in lattice.go and fit Scheme unchanged.
//
// The name of each set is its lattice dimension, 256k. The paper is a
// preprint and the scheme is not standardized.
var (
	// Kaiburr1792 has module rank 7 and noise f(4).
	Kaiburr1792 Scheme = &latticeScheme{
		name: "Kaiburr-1792", k: 7,
		noise: kaiburrNoise(4), encNoise: kaiburrNoise(4),
		du: 12, dv: 12,
	}

	// Kaiburr4608 has module rank 18 and noise f(6).
	Kaiburr4608 Scheme = &latticeScheme{
		name: "Kaiburr-4608", k: 18,
		noise: kaiburrNoise(6), encNoise: kaiburrNoise(6),
		du: 12, dv: 12,
	}

	// Kaiburr6144 has module rank 24 and noise f(8).
	Kaiburr6144 Scheme = &latticeScheme{
		name: "Kaiburr-6144", k: 24,
		noise: kaiburrNoise(8), encNoise: kaiburrNoise(8),
		du: 12, dv: 12,
	}
)
