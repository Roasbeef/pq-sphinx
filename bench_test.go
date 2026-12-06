package pqsphinx

import (
	"testing"

	"github.com/roasbeef/pq-sphinx/kem"
	"github.com/stretchr/testify/require"
)

// benchRouteHops is the route length the packet benchmarks use. Five hops
// fit every scheme, and the cost of NewPacket is close to linear in it.
const benchRouteHops = 5

// benchSetup builds a five-hop route and its packet under scheme. The packet
// is sized for twenty hops, or for as many as fit in one message when the
// scheme's ciphertexts are too large for twenty, as TestEndToEnd does.
func benchSetup(b *testing.B, scheme kem.Scheme) (Params, testRoute,
	*Packet) {

	maxHops := min(20, MaxHops(
		scheme.CiphertextSize(), DefaultFrameSize, MaxPacketSize,
	))

	params, err := NewParams(testVersion, scheme, maxHops)
	require.NoError(b, err)

	rng := seeded("bench " + scheme.Name())
	route := newTestRoute(b, scheme, rng, payloadsOf(benchRouteHops, 99))

	pkt, _, err := NewPacket(params, rng, route.hops, benchAssocData)
	require.NoError(b, err)

	return params, route, pkt
}

// benchAssocData stands in for a payment hash.
var benchAssocData = make([]byte, 32)

// BenchmarkNewPacket measures what a sender pays to build the packet for a
// five-hop route: one encapsulation per hop and the layered encryption of the
// routing info.
func BenchmarkNewPacket(b *testing.B) {
	for _, scheme := range kem.All() {
		b.Run(scheme.Name(), func(b *testing.B) {
			params, route, _ := benchSetup(b, scheme)
			rng := seeded("bench packets " + scheme.Name())

			b.ReportAllocs()
			for b.Loop() {
				_, _, err := NewPacket(
					params, rng, route.hops, benchAssocData,
				)
				if err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}

// BenchmarkProcess measures what a forwarding hop pays for one packet: the
// parse of the wire bytes, one decapsulation, the HMAC check and the peel.
// It leaves out the replay log.
func BenchmarkProcess(b *testing.B) {
	for _, scheme := range kem.All() {
		b.Run(scheme.Name(), func(b *testing.B) {
			params, route, pkt := benchSetup(b, scheme)
			wire := pkt.Encode()

			b.SetBytes(int64(len(wire)))
			b.ReportAllocs()
			for b.Loop() {
				decoded, err := DecodePacket(params, wire)
				if err != nil {
					b.Fatal(err)
				}

				_, err = Process(
					params, route.keys[0], decoded,
					benchAssocData,
				)
				if err != nil {
					b.Fatal(err)
				}
			}
		})
	}
}
