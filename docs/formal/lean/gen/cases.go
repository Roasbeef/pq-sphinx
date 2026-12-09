package main

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"log"
	"strings"

	pqsphinx "github.com/roasbeef/pq-sphinx"
	"github.com/roasbeef/pq-sphinx/kem"
)

// peelCase is one packet handed to Process at one hop, with the verdict
// Process gave. The Lean side runs the model's peel on the same packet, with
// the hop's keystream and an HMAC keyed from the hop's shared secret, and
// requires the same verdict.
type peelCase struct {
	name string

	// r, c and version are the hop's parameters.
	r, c    int
	version byte

	// ss is the shared secret the hop's key and the honest ciphertext
	// carry. The model's MAC and keystream are derived from it, whatever
	// ciphertext the case holds.
	ss []byte

	// ks is the hop's keystream, as far as the model may read it.
	ks []byte

	// ad is the associated data the hop processes the packet with.
	ad []byte

	// The packet as the hop receives it.
	pktVersion   byte
	ct, ri, hmac []byte

	// verdict is "final", "forward" or the error class.
	verdict string

	// payload and next are Process's output when it accepted.
	payload               []byte
	nextCt, nextRi, nextH []byte
}

// caseRI is the routing-info size of the negative cases: small, so the cases
// stay small, and large enough for a three-byte BigSize payload.
const caseRI = 400

// caseScheme is the scheme of the negative cases.
var caseScheme = kem.DHKEMSecp256k1

// flip returns a copy of b with bit 0 of byte i flipped.
func flip(b []byte, i int) []byte {
	out := append([]byte(nil), b...)
	out[i] ^= 1

	return out
}

// bigSize encodes v as BigSize with an explicit form, minimal or not: the
// prefix byte selects the width, 0 meaning the one-byte form.
func bigSize(prefix byte, v uint64) []byte {
	switch prefix {
	case 0xfd:
		return binary.BigEndian.AppendUint16([]byte{0xfd}, uint16(v))
	case 0xfe:
		return binary.BigEndian.AppendUint32([]byte{0xfe}, uint32(v))
	case 0xff:
		return binary.BigEndian.AppendUint64([]byte{0xff}, v)
	default:
		return []byte{byte(v)}
	}
}

// peelCases builds the single-packet cases. They share one hop: the first hop
// of an honest two-hop route, with its key, shared secret and associated
// data. Some cases alter the honest packet in transit. The rest are what a
// faulty sender could build: a routing info whose plaintext is chosen here,
// encrypted under the hop's stream and given a valid HMAC, so that Process
// reaches the frame parser.
func peelCases() []peelCase {
	s := routeSpec{
		name: "negative cases base", scheme: caseScheme, version: 1,
		riSize: caseRI, lens: []int{10, 20},
	}
	params, keys, payloads, ad, rng := specRoute(s)
	honest := buildRoute(s.name, params, keys, payloads, ad, rng)
	h0 := honest.hops[0]
	c := params.KEM.CiphertextSize()

	run := func(name string, pktVersion byte, ct, ri, mac,
		useAD []byte) peelCase {

		pkt := &pqsphinx.Packet{
			Version: pktVersion, Ciphertext: ct, RoutingInfo: ri,
		}
		if len(mac) != hmacSize {
			log.Fatalf("%s: HMAC of %d bytes", name, len(mac))
		}
		copy(pkt.HMAC[:], mac)

		res, err := pqsphinx.Process(params, keys[0], pkt, useAD)
		pc := peelCase{
			name: name, r: caseRI, c: c, version: params.Version,
			ss: h0.ss, ad: useAD, pktVersion: pktVersion,
			ct: ct, ri: ri, hmac: mac, verdict: errClass(err),
			ks: rhoStream(h0.ss, caseRI),
		}
		if err != nil {
			return pc
		}
		if !bytes.Equal(res.SharedSecret[:], h0.ss) {
			log.Fatalf("%s: accepted under another secret", name)
		}
		pc.payload = res.Payload
		pc.verdict = "final"
		if res.Next != nil {
			pc.verdict = "forward"
			pc.nextCt = res.Next.Ciphertext
			pc.nextRi = res.Next.RoutingInfo
			pc.nextH = res.Next.HMAC[:]

			// A forwarding hop reads its stream past R for the
			// length of its frame.
			fe := bigSizeLen(len(res.Payload)) + len(res.Payload) +
				hmacSize + c
			pc.ks = rhoStream(h0.ss, caseRI+fe)
		}

		return pc
	}

	var cases []peelCase
	add := func(pc peelCase) { cases = append(cases, pc) }

	// The honest packet, and the honest packet altered in transit.
	add(run("honest packet", 1, h0.ct, h0.ri, h0.hmac, ad))
	add(run("version byte flipped", 0, h0.ct, h0.ri, h0.hmac, ad))
	for _, i := range []int{0, c / 2, c - 1} {
		add(run(fmt.Sprintf("ciphertext byte %d flipped", i), 1,
			flip(h0.ct, i), h0.ri, h0.hmac, ad))
	}
	for _, i := range []int{0, 1, caseRI / 2, caseRI - 1} {
		add(run(fmt.Sprintf("routing info byte %d flipped", i), 1,
			h0.ct, flip(h0.ri, i), h0.hmac, ad))
	}
	for _, i := range []int{0, hmacSize - 1} {
		add(run(fmt.Sprintf("HMAC byte %d flipped", i), 1, h0.ct,
			h0.ri, flip(h0.hmac, i), ad))
	}
	add(run("associated data byte 0 flipped", 1, h0.ct, h0.ri, h0.hmac,
		flip(ad, 0)))
	add(run("associated data empty", 1, h0.ct, h0.ri, h0.hmac, nil))
	add(run("HMAC all zero", 1, h0.ct, h0.ri, make([]byte, hmacSize),
		ad))
	add(run("routing info truncated by one byte", 1, h0.ct,
		h0.ri[:caseRI-1], h0.hmac, ad))
	add(run("routing info one byte long", 1, h0.ct,
		append(append([]byte(nil), h0.ri...), 0), h0.hmac, ad))
	add(run("ciphertext truncated by one byte", 1, h0.ct[:c-1], h0.ri,
		h0.hmac, ad))
	add(run("ciphertext empty", 1, nil, h0.ri, h0.hmac, ad))

	// A faulty sender's frames. The plaintext is the given prefix
	// followed by bytes drawn from a fixed stream, so nothing after the
	// prefix is zero by accident.
	filler := readN(seeded("pq-sphinx lean negative case filler"), caseRI)
	craft := func(name string, prefix ...[]byte) {
		plain := append([]byte(nil), filler...)
		at := 0
		for _, p := range prefix {
			at += copy(plain[at:], p)
		}
		if at > caseRI {
			log.Fatalf("%s: prefix of %d bytes", name, at)
		}
		ri := append([]byte(nil), plain...)
		for i, k := range rhoStream(h0.ss, caseRI) {
			ri[i] ^= k
		}
		mac := packetHMAC(h0.ss, 1, h0.ct, ri, ad)
		add(run(name, 1, h0.ct, ri, mac, ad))
	}

	zeroMAC := make([]byte, hmacSize)
	someMAC := bytes.Repeat([]byte{0x5a}, hmacSize)
	nextCt := bytes.Repeat([]byte{0xc7}, c)
	payload := func(n int) []byte {
		return bytes.Repeat([]byte{0x70}, n)
	}

	// The first bound: the payload must leave room for the next HMAC.
	// With R = 400 and a three-byte prefix that is 365 bytes.
	limit := caseRI - 3 - hmacSize
	craft("final frame, payload exactly at the bound",
		bigSize(0xfd, uint64(limit)), payload(limit), zeroMAC)
	craft("payload one byte over the bound",
		bigSize(0xfd, uint64(limit+1)), payload(limit+1), zeroMAC)
	craft("payload length 65535, three-byte form",
		bigSize(0xfd, 0xffff))

	// The second bound: a forwarding frame must leave room for the next
	// ciphertext.
	fwd := caseRI - 3 - hmacSize - c
	craft("forwarding frame ending exactly at R",
		bigSize(0xfd, uint64(fwd)), payload(fwd), someMAC, nextCt)
	craft("forwarding frame ending one byte past R",
		bigSize(0xfd, uint64(fwd+1)), payload(fwd+1), someMAC, nextCt)

	// Each side of the one-byte to three-byte boundary, minimal.
	craft("one-byte prefix, 252-byte payload, final",
		bigSize(0, 252), payload(252), zeroMAC)
	craft("three-byte prefix, 253-byte payload, final",
		bigSize(0xfd, 253), payload(253), zeroMAC)

	// Non-minimal BigSize encodings, which Process must refuse.
	craft("non-minimal three-byte prefix for 252",
		bigSize(0xfd, 252), payload(252), zeroMAC)
	craft("non-minimal three-byte prefix for 0", bigSize(0xfd, 0),
		zeroMAC)
	craft("non-minimal five-byte prefix for 65535",
		bigSize(0xfe, 0xffff))
	craft("non-minimal five-byte prefix for 10", bigSize(0xfe, 10),
		payload(10), zeroMAC)
	craft("non-minimal nine-byte prefix for 2^32-1",
		bigSize(0xff, 0xffffffff))
	craft("non-minimal nine-byte prefix for 10", bigSize(0xff, 10),
		payload(10), zeroMAC)

	// Minimal five-byte and nine-byte prefixes. Their values cannot fit
	// in any routing info a valid packet has, so each overruns.
	craft("minimal five-byte prefix, 65536", bigSize(0xfe, 0x10000))
	craft("minimal five-byte prefix, 2^32-1", bigSize(0xfe, 0xffffffff))
	craft("minimal nine-byte prefix, 2^32", bigSize(0xff, 1<<32))
	craft("minimal nine-byte prefix, 2^64-1",
		bigSize(0xff, ^uint64(0)))

	// The zero next HMAC is the end-of-route marker wherever it appears:
	// a frame that carries a next ciphertext after a zero HMAC is final.
	craft("zero next HMAC with a next ciphertext after it",
		bigSize(0, 10), payload(10), zeroMAC, nextCt)

	// A next HMAC with a single nonzero byte is not the marker.
	for _, i := range []int{0, hmacSize - 1} {
		mac := make([]byte, hmacSize)
		mac[i] = 1
		craft(fmt.Sprintf("next HMAC zero but for byte %d", i),
			bigSize(0, 10), payload(10), mac, nextCt)
	}

	// An empty payload at a forwarding hop.
	craft("empty payload, forwarding", bigSize(0, 0), someMAC, nextCt)

	return cases
}

// writeCase writes one peel case as a Lean definition.
func writeCase(b *strings.Builder, ident string, pc peelCase) {
	fmt.Fprintf(b, "/-- %s -/\n", pc.name)
	fmt.Fprintf(b, "def %s : PeelCase :=\n", ident)
	fmt.Fprintf(b, "  { name := %q, R := %d, C := %d, version := %d,\n",
		pc.name, pc.r, pc.c, pc.version)
	fmt.Fprintf(b, "    ss := %s,\n    ks := %s,\n    ad := %s,\n",
		lean(pc.ss), lean(pc.ks), lean(pc.ad))
	fmt.Fprintf(b, "    pktVersion := %d,\n    ct := %s,\n    ri := %s,\n"+
		"    hmac := %s,\n", pc.pktVersion, lean(pc.ct), lean(pc.ri),
		lean(pc.hmac))
	fmt.Fprintf(b, "    verdict := %q,\n    payload := %s,\n", pc.verdict,
		lean(pc.payload))
	fmt.Fprintf(b, "    nextCt := %s,\n    nextRi := %s,\n"+
		"    nextHmac := %s }\n\n", lean(pc.nextCt), lean(pc.nextRi),
		lean(pc.nextH))
}

// writeRefused writes one refused route as a Lean definition.
func writeRefused(b *strings.Builder, ident string, rr refusedRoute) {
	lens := make([]string, len(rr.lens))
	for i, l := range rr.lens {
		lens[i] = fmt.Sprint(l)
	}
	fmt.Fprintf(b, "/-- %s -/\n", rr.name)
	fmt.Fprintf(b, "def %s : RefusedRoute :=\n", ident)
	fmt.Fprintf(b, "  { name := %q, R := %d, C := %d, lens := [%s],\n"+
		"    verdict := %q }\n\n", rr.name, rr.r, rr.c,
		strings.Join(lens, ", "), rr.verdict)
}
