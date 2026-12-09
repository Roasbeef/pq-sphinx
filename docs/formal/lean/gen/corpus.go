package main

import (
	"fmt"
	"io"
	"log"

	pqsphinx "github.com/roasbeef/pq-sphinx"
	"github.com/roasbeef/pq-sphinx/kem"
)

// routeSpec is one corpus route: a scheme, a routing-info size and the payload
// lengths. The payload bytes, keys, associated data and every other random
// input come from a SHAKE-256 stream seeded by the name, so the output is a
// fixed function of the spec.
type routeSpec struct {
	name    string
	scheme  kem.Scheme
	riSize  int
	version byte
	lens    []int
}

// repeat returns n copies of l.
func repeat(n, l int) []int {
	out := make([]int, n)
	for i := range out {
		out[i] = l
	}

	return out
}

// sweepScheme is the small-ciphertext scheme the hop-count sweep uses. Its
// 33-byte ciphertext keeps a twenty-hop route small enough to check.
var sweepScheme = kem.DHKEMSecp256k1

// sweepHops is the maximum hop count of the sweep's parameter set, sized as
// NewParams sizes it, at 132 bytes per hop.
const sweepHops = 20

// largestRI is the largest routing info a packet with a 33-byte ciphertext
// can have: Params.Validate caps a packet at 65,533 bytes.
const largestRI = pqsphinx.MaxPacketSize - 1 - 33 - hmacSize

// corpusSpecs lists the corpus. Each spec's comment in the generated file is
// its name, so the names say what each route is for.
func corpusSpecs() []routeSpec {
	sweepRI := pqsphinx.RoutingInfoSize(
		sweepScheme.CiphertextSize(), sweepHops,
		pqsphinx.DefaultFrameSize,
	)

	var specs []routeSpec

	// Every hop count from one to the parameter set's maximum, each hop
	// at the 99-byte payload the default frame budget allows. The
	// twenty-hop route fills the routing info exactly.
	for n := 1; n <= sweepHops; n++ {
		specs = append(specs, routeSpec{
			name: fmt.Sprintf("DHKEM-secp256k1, %d of %d hops", n,
				sweepHops),
			scheme: sweepScheme, version: 1, riSize: sweepRI,
			lens: repeat(n, 99),
		})
	}

	// The same twenty hops, one byte short of filling it.
	specs = append(specs, routeSpec{
		name:   "DHKEM-secp256k1, 20 hops, one byte under full",
		scheme: sweepScheme, version: 1, riSize: sweepRI,
		lens: append(repeat(19, 99), 98),
	})

	// Empty payloads: the most hops the same routing info can hold. The
	// fifty frames fill it exactly.
	specs = append(specs, routeSpec{
		name:   "DHKEM-secp256k1, 50 empty payloads, the most hops R holds",
		scheme: sweepScheme, version: 1, riSize: sweepRI,
		lens: repeat(50, 0),
	})

	// Each side of the one-byte to three-byte BigSize boundary at a final
	// hop. Params.Validate requires at least 41 bytes of routing info.
	for _, l := range []int{0, 1, 252, 253, 254} {
		ri := max(41, routeSize([]int{l}, 33))
		specs = append(specs, routeSpec{
			name: fmt.Sprintf("DHKEM-secp256k1, single hop, "+
				"%d-byte payload", l),
			scheme: sweepScheme, version: 1, riSize: ri,
			lens: []int{l},
		})
	}

	// The same lengths at forwarding hops, mixed in one route, once
	// filling the routing info and once a byte short.
	mixed := []int{253, 0, 252, 1, 254, 99}
	specs = append(specs,
		routeSpec{
			name:   "DHKEM-secp256k1, mixed lengths, exact fit",
			scheme: sweepScheme, version: 0xff,
			riSize: routeSize(mixed, 33), lens: mixed,
		},
		routeSpec{
			name:   "DHKEM-secp256k1, mixed lengths, one byte under full",
			scheme: sweepScheme, version: 0,
			riSize: routeSize(mixed, 33) + 1, lens: mixed,
		},
	)

	// The largest routing info a packet can carry, with three-byte
	// prefixes on large values. A payload over 65,535 bytes, which would
	// need the five-byte form, cannot fit in a packet that Validate
	// accepts; the negative cases cover that form.
	specs = append(specs, routeSpec{
		name:   "DHKEM-secp256k1, largest routing info, large payloads",
		scheme: sweepScheme, version: 1, riSize: largestRI,
		lens: []int{60000, largestRI - (3 + 60000 + 32 + 33) - 3 - 32},
	}, routeSpec{
		name:   "DHKEM-secp256k1, largest routing info, largest payload",
		scheme: sweepScheme, version: 1, riSize: largestRI,
		lens: []int{largestRI - 3 - 32},
	})

	// One route or more per scheme family at its NewParams size.
	family := func(name string, s kem.Scheme, maxHops int,
		lens []int) routeSpec {

		return routeSpec{
			name: name, scheme: s, version: 1, lens: lens,
			riSize: pqsphinx.RoutingInfoSize(
				s.CiphertextSize(), maxHops,
				pqsphinx.DefaultFrameSize,
			),
		}
	}
	specs = append(specs,
		family("ML-KEM-512, three of three hops", kem.MLKEM512, 3,
			repeat(3, 99)),
		family("ML-KEM-1024, two of three hops", kem.MLKEM1024, 3,
			[]int{40, 140}),
		family("Kaiburr-1792, three of three hops", kem.Kaiburr1792, 3,
			repeat(3, 99)),
		family("DHKEM-secp384k1, four of five hops", kem.DHKEMSecp384k1,
			5, []int{0, 253, 7, 30}),
		family("DHKEM-P521, three of four hops", kem.DHKEMP521, 4,
			[]int{99, 1, 252}),
		family("DHKEM-secp384k1+ML-KEM-1024, two of two hops",
			kem.Secp384k1MLKEM1024, 2, repeat(2, 99)),
		family("DHKEM-P521+ML-KEM-1024, two of three hops",
			kem.P521MLKEM1024, 3, []int{12, 200}),
	)

	return specs
}

// readN reads n bytes from rng or exits.
func readN(rng io.Reader, n int) []byte {
	b := make([]byte, n)
	if _, err := io.ReadFull(rng, b); err != nil {
		log.Fatal(err)
	}

	return b
}

// specRoute draws the keys, payloads and associated data of a spec from its
// seed and returns the parameters, keys, payloads and associated data, with
// rng positioned for NewPacket.
func specRoute(s routeSpec) (pqsphinx.Params, []kem.PrivateKey, [][]byte,
	[]byte, io.Reader) {

	params := pqsphinx.Params{
		Version: s.version, KEM: s.scheme, RoutingInfoSize: s.riSize,
	}
	if err := params.Validate(); err != nil {
		log.Fatalf("%s: %v", s.name, err)
	}

	rng := seeded("pq-sphinx lean corpus " + s.name)
	var (
		keys     []kem.PrivateKey
		payloads [][]byte
	)
	for _, l := range s.lens {
		sk, err := kem.GenerateKey(s.scheme, rng)
		if err != nil {
			log.Fatal(err)
		}
		keys = append(keys, sk)
		payloads = append(payloads, readN(rng, l))
	}
	ad := readN(rng, 32)

	return params, keys, payloads, ad, rng
}

// corpusRoutes builds every corpus route.
func corpusRoutes() []routeData {
	var out []routeData
	for _, s := range corpusSpecs() {
		params, keys, payloads, ad, rng := specRoute(s)
		total := routeSize(s.lens, s.scheme.CiphertextSize())
		if total > s.riSize {
			log.Fatalf("%s: does not fit", s.name)
		}
		out = append(out, buildRoute(s.name, params, keys, payloads, ad,
			rng))
	}

	return out
}

// refusedRoute is a route NewPacket rejects, with the error class.
type refusedRoute struct {
	name    string
	r, c    int
	lens    []int
	verdict string
}

// refusedRoutes runs NewPacket on routes that do not fit and records its
// verdict. The Lean side checks that the model's wrap rejects them too.
func refusedRoutes() []refusedRoute {
	sweepRI := pqsphinx.RoutingInfoSize(
		33, sweepHops, pqsphinx.DefaultFrameSize,
	)
	mixed := []int{253, 0, 252, 1, 254, 99}
	specs := []routeSpec{
		{
			name:   "DHKEM-secp256k1, 20 hops, one byte over full",
			scheme: sweepScheme, riSize: sweepRI,
			lens: append(repeat(19, 99), 100),
		},
		{
			name:   "DHKEM-secp256k1, 51 empty payloads",
			scheme: sweepScheme, riSize: sweepRI, lens: repeat(51, 0),
		},
		{
			name:   "DHKEM-secp256k1, mixed lengths, one byte over full",
			scheme: sweepScheme,
			riSize: routeSize(mixed, 33) - 1, lens: mixed,
		},
		{
			name:   "DHKEM-secp256k1, a 253-byte payload where 252 fits",
			scheme: sweepScheme, riSize: routeSize([]int{252}, 33),
			lens: []int{253},
		},
		{
			name:   "DHKEM-secp256k1, no hops",
			scheme: sweepScheme, riSize: sweepRI, lens: nil,
		},
	}

	var out []refusedRoute
	for _, s := range specs {
		s.version = 1
		params, keys, payloads, ad, rng := specRoute(s)
		hops := make([]pqsphinx.Hop, len(keys))
		for i, sk := range keys {
			hops[i] = pqsphinx.Hop{
				PublicKey: sk.Public(), Payload: payloads[i],
			}
		}
		_, _, err := pqsphinx.NewPacket(params, rng, hops, ad)
		if err == nil {
			log.Fatalf("%s: NewPacket accepted it", s.name)
		}
		out = append(out, refusedRoute{
			name: s.name, r: s.riSize,
			c: s.scheme.CiphertextSize(), lens: s.lens,
			verdict: errClass(err),
		})
	}

	return out
}
