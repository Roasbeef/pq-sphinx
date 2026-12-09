// Command gen writes the Lean data file that checks the packet model against
// the Go implementation.
//
// The file holds four kinds of data. The routes of testdata/vectors.json,
// rebuilt here and compared byte for byte with the file. A corpus of further
// routes, built by NewPacket and walked by Process from fixed seeds, chosen to
// reach the edges of the format: every hop count up to a parameter set's
// maximum, payload lengths on each side of a BigSize boundary, routes that
// fill the routing info exactly or fall one byte short, and every KEM family.
// And negative cases: packets Process rejects, or accepts in an unusual way,
// with the verdict Process gave, and routes NewPacket refuses. Last, failure
// packets with the verdict DecryptError gave; failure.go describes them.
//
// The model treats each hop's keystream as an arbitrary function, so to run it
// on a real route the stream has to be supplied. This command derives each
// hop's rho key from the shared secret Process returned, exactly as deriveKey
// in crypto.go does, and writes the ChaCha20 keystream bytes the model reads.
// The HMAC is not written as a key: the Lean side derives the mu key from the
// shared secret and computes every HMAC itself. The routing-info padding
// NewPacket drew is captured from its random source and written, so the model
// computes the final hop's routing info in full.
//
// It lives apart from the root package so that the root package keeps no
// knowledge of the formal model. It calls only exported API for the packet
// itself, and re-derives the stream and the HMAC independently rather than
// calling the unexported helpers.
//
// Run it from the repository root:
//
//	go run ./docs/formal/lean/gen > docs/formal/lean/PqSphinxVectors/Data.lean
//
// A summary of what it wrote goes to standard error.
package main

import (
	"bytes"
	"crypto/hmac"
	"crypto/sha256"
	"crypto/sha3"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"os"
	"strings"

	pqsphinx "github.com/roasbeef/pq-sphinx"
	"github.com/roasbeef/pq-sphinx/kem"
	"golang.org/x/crypto/chacha20"
)

// hmacSize is the packet HMAC length in bytes.
const hmacSize = pqsphinx.HMACSize

// vectorHop is the part of a vector hop the generator reads.
type vectorHop struct {
	// KeySeed is the seed of the hop's key pair, in hex.
	KeySeed string `json:"key_seed"`

	// Payload is the hop's payload in hex.
	Payload string `json:"payload"`

	// SharedSecret is the hop's shared secret in hex.
	SharedSecret string `json:"shared_secret"`

	// Packet is the serialized packet the hop receives, in hex.
	Packet string `json:"packet"`
}

// vector is the part of a test vector the generator reads.
type vector struct {
	// Name describes the route.
	Name string `json:"name"`

	// KEM is the scheme name.
	KEM string `json:"kem"`

	// Version is the packet version byte.
	Version byte `json:"version"`

	// MaxHops sizes the routing info.
	MaxHops int `json:"max_hops"`

	// RoutingInfoSize is R.
	RoutingInfoSize int `json:"routing_info_size"`

	// RandomSeed seeds the SHAKE-256 stream all randomness comes from.
	RandomSeed string `json:"random_seed"`

	// AssocData is the associated data in hex.
	AssocData string `json:"assoc_data"`

	// Hops are the hops in route order.
	Hops []vectorHop `json:"hops"`
}

// bigSizeLen mirrors bigSizeLen in crypto.go.
func bigSizeLen(v int) int {
	switch {
	case v < 0xfd:
		return 1
	case v <= 0xffff:
		return 3
	case v <= 0xffffffff:
		return 5
	default:
		return 9
	}
}

// frameSize mirrors frameSize in packet.go.
func frameSize(payloadLen, ctSize int, final bool) int {
	n := bigSizeLen(payloadLen) + payloadLen + hmacSize
	if !final {
		n += ctSize
	}

	return n
}

// routeSize is the routing info a route of the given payload lengths uses.
func routeSize(lens []int, ctSize int) int {
	total := 0
	for i, l := range lens {
		total += frameSize(l, ctSize, i == len(lens)-1)
	}

	return total
}

// deriveKey mirrors deriveKey in crypto.go: HMAC-SHA256 keyed by the label
// over the secret.
func deriveKey(label string, secret []byte) []byte {
	mac := hmac.New(sha256.New, []byte(label))
	mac.Write(secret)

	return mac.Sum(nil)
}

// rhoStream returns the first n bytes of a hop's routing-info keystream:
// ChaCha20 with a zero nonce under the rho key of the secret.
func rhoStream(secret []byte, n int) []byte {
	var nonce [chacha20.NonceSize]byte
	c, err := chacha20.NewUnauthenticatedCipher(
		deriveKey("rho", secret), nonce[:],
	)
	if err != nil {
		log.Fatal(err)
	}
	out := make([]byte, n)
	c.XORKeyStream(out, out)

	return out
}

// packetHMAC mirrors packetHMAC in crypto.go. The generator needs it only to
// build the faulty-sender cases, whose frames NewPacket would never write.
func packetHMAC(secret []byte, version byte, ct, ri, ad []byte) []byte {
	mac := hmac.New(sha256.New, deriveKey("mu", secret))
	mac.Write([]byte{version})
	mac.Write(ct)
	mac.Write(ri)
	mac.Write(ad)

	return mac.Sum(nil)
}

// mustHex decodes a hex string or exits.
func mustHex(s string) []byte {
	b, err := hex.DecodeString(s)
	if err != nil {
		log.Fatal(err)
	}

	return b
}

// seeded returns a SHAKE-256 stream absorbed from label, the same construction
// the package tests use.
func seeded(label string) io.Reader {
	h := sha3.NewSHAKE256()
	h.Write([]byte(label))

	return h
}

// recorder passes reads through and keeps every byte it handed out, so the
// padding NewPacket drew can be recovered afterwards.
type recorder struct {
	r   io.Reader
	got []byte
}

// Read implements io.Reader.
func (r *recorder) Read(p []byte) (int, error) {
	n, err := r.r.Read(p)
	r.got = append(r.got, p[:n]...)

	return n, err
}

// hopData is one hop of a built route, as the Lean side reads it.
type hopData struct {
	payload, ss, ct, ri, hmac, ks []byte
}

// routeData is one built route.
type routeData struct {
	name    string
	kemName string
	r, c    int
	version byte
	ad, pad []byte
	hops    []hopData
}

// buildRoute runs NewPacket on the route and walks the packet through Process
// at every hop, recording what each hop receives. rng must be positioned where
// the encapsulation seeds start; everything NewPacket reads from it is
// captured, and the last R bytes of that are the padding.
func buildRoute(name string, params pqsphinx.Params, keys []kem.PrivateKey,
	payloads [][]byte, ad []byte, rng io.Reader) routeData {

	hops := make([]pqsphinx.Hop, len(keys))
	for i, sk := range keys {
		hops[i] = pqsphinx.Hop{PublicKey: sk.Public(), Payload: payloads[i]}
	}

	rec := &recorder{r: rng}
	pkt, secrets, err := pqsphinx.NewPacket(params, rec, hops, ad)
	if err != nil {
		log.Fatalf("%s: NewPacket: %v", name, err)
	}

	// NewPacket reads one encapsulation seed per hop and then the padding.
	// Anything else would mean the padding is not where this assumes.
	r, c := params.RoutingInfoSize, params.KEM.CiphertextSize()
	want := len(keys)*params.KEM.EncapSeedSize() + r
	if len(rec.got) != want {
		log.Fatalf("%s: NewPacket read %d random bytes, want %d", name,
			len(rec.got), want)
	}

	rd := routeData{
		name: name, kemName: params.KEM.Name(), r: r, c: c,
		version: params.Version, ad: ad,
		pad: append([]byte(nil), rec.got[len(rec.got)-r:]...),
	}
	for i, sk := range keys {
		if pkt == nil {
			log.Fatalf("%s: route ended before hop %d", name, i)
		}
		wire := pkt.Encode()
		decoded, err := pqsphinx.DecodePacket(params, wire)
		if err != nil {
			log.Fatalf("%s: hop %d: DecodePacket: %v", name, i, err)
		}
		res, err := pqsphinx.Process(params, sk, decoded, ad)
		if err != nil {
			log.Fatalf("%s: hop %d: Process: %v", name, i, err)
		}
		if !bytes.Equal(res.Payload, payloads[i]) {
			log.Fatalf("%s: hop %d: wrong payload", name, i)
		}
		if res.SharedSecret != secrets[i] {
			log.Fatalf("%s: hop %d: wrong shared secret", name, i)
		}
		final := i == len(keys)-1
		if final != (res.Next == nil) {
			log.Fatalf("%s: hop %d: final is %v", name, i, final)
		}

		// The model reads the stream up to R plus the hop's frame.
		ss := res.SharedSecret[:]
		frame := frameSize(len(payloads[i]), c, final)
		rd.hops = append(rd.hops, hopData{
			payload: payloads[i],
			ss:      append([]byte(nil), ss...),
			ct:      wire[1 : 1+c],
			ri:      wire[1+c : 1+c+r],
			hmac:    wire[1+c+r:],
			ks:      rhoStream(ss, r+frame),
		})
		pkt = res.Next
	}

	return rd
}

// vectorRoutes rebuilds every route of testdata/vectors.json from its seed,
// the way vectors_test.go builds it, and checks the result against the file.
func vectorRoutes() []routeData {
	raw, err := os.ReadFile("testdata/vectors.json")
	if err != nil {
		log.Fatal(err)
	}
	var vectors []vector
	if err := json.Unmarshal(raw, &vectors); err != nil {
		log.Fatal(err)
	}

	var out []routeData
	for _, v := range vectors {
		scheme, ok := kem.ByName(v.KEM)
		if !ok {
			log.Fatalf("%s: unknown KEM %q", v.Name, v.KEM)
		}
		params, err := pqsphinx.NewParams(v.Version, scheme, v.MaxHops)
		if err != nil {
			log.Fatal(err)
		}
		if params.RoutingInfoSize != v.RoutingInfoSize {
			log.Fatalf("%s: routing info size", v.Name)
		}

		// The key seeds come first in the stream, then NewPacket's
		// reads.
		rng := seeded(v.RandomSeed)
		var (
			keys     []kem.PrivateKey
			payloads [][]byte
		)
		for i, h := range v.Hops {
			seed := make([]byte, scheme.KeySeedSize())
			if _, err := io.ReadFull(rng, seed); err != nil {
				log.Fatal(err)
			}
			if hex.EncodeToString(seed) != h.KeySeed {
				log.Fatalf("%s: hop %d: key seed", v.Name, i)
			}
			sk, err := scheme.DeriveKeyPair(seed)
			if err != nil {
				log.Fatal(err)
			}
			keys = append(keys, sk)
			payloads = append(payloads, mustHex(h.Payload))
		}

		rd := buildRoute(
			v.Name, params, keys, payloads, mustHex(v.AssocData), rng,
		)
		for i, h := range v.Hops {
			pkt := []byte{v.Version}
			pkt = append(pkt, rd.hops[i].ct...)
			pkt = append(pkt, rd.hops[i].ri...)
			pkt = append(pkt, rd.hops[i].hmac...)
			if hex.EncodeToString(pkt) != h.Packet ||
				hex.EncodeToString(rd.hops[i].ss) != h.SharedSecret {

				log.Fatalf("%s: hop %d differs from "+
					"testdata/vectors.json", v.Name, i)
			}
		}
		out = append(out, rd)
	}

	return out
}

// errClass names the error class of a Process or NewPacket result, as the
// Lean data records it.
func errClass(err error) string {
	switch {
	case err == nil:
		return "accept"
	case errors.Is(err, pqsphinx.ErrVersion):
		return "ErrVersion"
	case errors.Is(err, pqsphinx.ErrPacketSize):
		return "ErrPacketSize"
	case errors.Is(err, pqsphinx.ErrHMAC):
		return "ErrHMAC"
	case errors.Is(err, pqsphinx.ErrFrame):
		return "ErrFrame"
	case errors.Is(err, pqsphinx.ErrRoute):
		return "ErrRoute"
	default:
		log.Fatalf("unexpected error: %v", err)
		return ""
	}
}

// lean writes the hex of b as a Lean string literal.
func lean(b []byte) string {
	return `"` + hex.EncodeToString(b) + `"`
}

// writeRoute writes one route as a Lean definition.
func writeRoute(b *strings.Builder, ident string, rd routeData) {
	fmt.Fprintf(b, "/-- %s -/\n", rd.name)
	fmt.Fprintf(b, "def %s : Route :=\n", ident)
	fmt.Fprintf(b, "  { name := %q, kem := %q, R := %d, C := %d, "+
		"version := %d,\n", rd.name, rd.kemName, rd.r, rd.c, rd.version)
	fmt.Fprintf(b, "    ad := %s,\n    pad := %s,\n    hops := [\n",
		lean(rd.ad), lean(rd.pad))
	for i, h := range rd.hops {
		fmt.Fprintf(b, "    { payload := %s,\n", lean(h.payload))
		fmt.Fprintf(b, "      ss := %s,\n", lean(h.ss))
		fmt.Fprintf(b, "      ct := %s,\n", lean(h.ct))
		fmt.Fprintf(b, "      ri := %s,\n", lean(h.ri))
		fmt.Fprintf(b, "      hmac := %s,\n", lean(h.hmac))
		fmt.Fprintf(b, "      ks := %s }", lean(h.ks))
		if i < len(rd.hops)-1 {
			b.WriteString(",")
		}
		b.WriteString("\n")
	}
	b.WriteString("  ] }\n\n")
}

// writeList writes a Lean list definition over the given identifiers.
func writeList(b *strings.Builder, doc, name, typ string, idents []string) {
	fmt.Fprintf(b, "/-- %s -/\ndef %s : List %s := [\n", doc, name, typ)
	for i, id := range idents {
		fmt.Fprintf(b, "  %s", id)
		if i < len(idents)-1 {
			b.WriteString(",")
		}
		b.WriteString("\n")
	}
	b.WriteString("]\n\n")
}

func main() {
	vectors := vectorRoutes()
	corpus := corpusRoutes()
	cases := peelCases()
	refused := refusedRoutes()
	failures := failureCases()

	var b strings.Builder
	b.WriteString("import PqSphinxHarness.Types\n")
	b.WriteString("import PqSphinxVectors.FailureTypes\n\n")
	b.WriteString("/-! Generated by `go run ./docs/formal/lean/gen` from " +
		"`testdata/vectors.json` and the Go code. Do not edit. -/\n\n")
	b.WriteString("namespace PqSphinx.Vectors\n\n")

	var vecIDs, corpusIDs, caseIDs, refusedIDs, failureIDs []string
	for i, rd := range vectors {
		id := fmt.Sprintf("vector%d", i)
		writeRoute(&b, id, rd)
		vecIDs = append(vecIDs, id)
	}
	for i, rd := range corpus {
		id := fmt.Sprintf("corpus%d", i)
		writeRoute(&b, id, rd)
		corpusIDs = append(corpusIDs, id)
	}
	for i, pc := range cases {
		id := fmt.Sprintf("case%d", i)
		writeCase(&b, id, pc)
		caseIDs = append(caseIDs, id)
	}
	for i, rr := range refused {
		id := fmt.Sprintf("refused%d", i)
		writeRefused(&b, id, rr)
		refusedIDs = append(refusedIDs, id)
	}
	for i, fc := range failures {
		id := fmt.Sprintf("failure%d", i)
		writeFailure(&b, id, fc)
		failureIDs = append(failureIDs, id)
	}

	writeList(&b, "Every route in `testdata/vectors.json`.", "vectors",
		"Route", vecIDs)
	writeList(&b, "The generated corpus of routes.", "corpus", "Route",
		corpusIDs)
	writeList(&b, "Single packets with the verdict `Process` gave.",
		"peelCases", "PeelCase", caseIDs)
	writeList(&b, "Routes `NewPacket` refused.", "refused",
		"RefusedRoute", refusedIDs)
	writeList(&b, "Failure packets with the verdict `DecryptError` gave.",
		"failures", "FailureCase", failureIDs)

	// The counts go to standard error; Check.lean states them, so a
	// route or case that goes missing fails the build.
	hops := 0
	for _, rd := range vectors {
		hops += len(rd.hops)
	}
	for _, rd := range corpus {
		hops += len(rd.hops)
	}
	accepted := 0
	for _, pc := range cases {
		if pc.verdict == "final" || pc.verdict == "forward" {
			accepted++
		}
	}
	failuresOK := 0
	for _, fc := range failures {
		if fc.verdict == "ok" {
			failuresOK++
		}
	}
	b.WriteString("end PqSphinx.Vectors\n")

	fmt.Print(b.String())

	fmt.Fprintf(os.Stderr, "vectors: %d routes; corpus: %d routes; "+
		"hops over both: %d; peel cases: %d (%d accepted, %d "+
		"rejected); refused routes: %d; failure cases: %d (%d "+
		"attributed)\n", len(vectors), len(corpus), hops, len(cases),
		accepted, len(cases)-accepted, len(refused), len(failures),
		failuresOK)
}
