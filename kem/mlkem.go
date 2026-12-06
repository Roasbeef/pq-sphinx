package kem

// The three FIPS 203 parameter sets. They run on the rank-generic code in
// lattice.go, the same code as the Kaiburr sets, and not on a library. Two
// libraries were the alternatives. The standard library's crypto/mlkem has
// no ML-KEM-512 and no derandomized encapsulation. circl has both, but on
// amd64 its assembly made the SHA-256 that follows a decapsulation about
// forty times slower in this package's benchmarks, which cost a hop far more
// than circl's faster arithmetic saved. Both remain in the tests, where they
// are what this code is checked against.
var (
	// MLKEM512 is ML-KEM-512, NIST security category 1. It is the one
	// set whose two noise distributions differ.
	MLKEM512 Scheme = &latticeScheme{
		name: "ML-KEM-512", k: 2, noise: cbd3, encNoise: cbd2,
		du: 10, dv: 4,
	}

	// MLKEM768 is ML-KEM-768, NIST security category 3.
	MLKEM768 Scheme = &latticeScheme{
		name: "ML-KEM-768", k: 3, noise: cbd2, encNoise: cbd2,
		du: 10, dv: 4,
	}

	// MLKEM1024 is ML-KEM-1024, NIST security category 5.
	MLKEM1024 Scheme = &latticeScheme{
		name: "ML-KEM-1024", k: 4, noise: cbd2, encNoise: cbd2,
		du: 11, dv: 5,
	}
)
