package kem

import (
	"testing"

	"github.com/stretchr/testify/require"
)

// BenchmarkKEM measures the three operations of every scheme. Decapsulate is
// what a hop pays for each packet, Encapsulate is what a sender pays for each
// hop, and DeriveKeyPair is what a hop on a blinded path would pay under the
// delegated-key construction.
func BenchmarkKEM(b *testing.B) {
	for _, scheme := range All() {
		rng := seeded("bench " + scheme.Name())

		keySeed := make([]byte, scheme.KeySeedSize())
		_, err := rng.Read(keySeed)
		require.NoError(b, err)

		encSeed := make([]byte, scheme.EncapSeedSize())
		_, err = rng.Read(encSeed)
		require.NoError(b, err)

		sk, err := scheme.DeriveKeyPair(keySeed)
		require.NoError(b, err)

		ct, _, err := scheme.Encapsulate(sk.Public(), encSeed)
		require.NoError(b, err)

		b.Run(scheme.Name()+"/DeriveKeyPair", func(b *testing.B) {
			b.ReportAllocs()
			for b.Loop() {
				_, err := scheme.DeriveKeyPair(keySeed)
				if err != nil {
					b.Fatal(err)
				}
			}
		})

		b.Run(scheme.Name()+"/Encapsulate", func(b *testing.B) {
			b.ReportAllocs()
			for b.Loop() {
				_, _, err := scheme.Encapsulate(
					sk.Public(), encSeed,
				)
				if err != nil {
					b.Fatal(err)
				}
			}
		})

		b.Run(scheme.Name()+"/Decapsulate", func(b *testing.B) {
			b.ReportAllocs()
			for b.Loop() {
				_, err := scheme.Decapsulate(sk, ct)
				if err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}
