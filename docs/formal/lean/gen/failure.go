package main

import (
	"bytes"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"os"
	"strings"

	pqsphinx "github.com/roasbeef/pq-sphinx"
	"golang.org/x/crypto/chacha20"
)

// The failure cases check the model of failure.go, PqSphinx/Failure.lean,
// against the Go code. Each case is a route of shared secrets and a packet
// that reaches the origin, with the verdict DecryptError gave on it. Where
// the packet was built honestly, by EncryptError at one hop and WrapError at
// each hop before it, the case also records the message, the pad length and
// the packet after every hop's layer, so the Lean side can rebuild it.
//
// As for the packet routes, the stream is supplied and the HMAC is not: this
// file writes each hop's ammag keystream, and the Lean side derives the um key
// from the shared secret and computes every HMAC itself. The secrets are not
// the output of any KEM; the failure path uses only the secret, so any 32
// bytes serve.

// failureCase is one failure packet at the origin.
type failureCase struct {
	name     string
	secrets  [][]byte
	streams  [][]byte
	built    bool
	origin   int
	msg      []byte
	pad      int
	layers   [][]byte
	packet   []byte
	verdict  string
	gotIndex int
	gotMsg   []byte
}

// ammagStream returns the first n bytes of a hop's failure keystream:
// ChaCha20 with a zero nonce under the ammag key of the secret.
func ammagStream(secret []byte, n int) []byte {
	var nonce [chacha20.NonceSize]byte
	c, err := chacha20.NewUnauthenticatedCipher(
		deriveKey("ammag", secret), nonce[:],
	)
	if err != nil {
		log.Fatal(err)
	}
	out := make([]byte, n)
	c.XORKeyStream(out, out)

	return out
}

// umTag is the failure HMAC under the um key of the secret, computed here
// rather than by the package, so that the malformed cases can authenticate
// bodies EncryptError would never write.
func umTag(secret, body []byte) []byte {
	mac := hmac.New(sha256.New, deriveKey("um", secret))
	mac.Write(body)

	return mac.Sum(nil)
}

// decryptVerdict runs DecryptError and records what it returned.
func decryptVerdict(fc *failureCase) {
	secrets := make([]pqsphinx.SharedSecret, len(fc.secrets))
	for i, s := range fc.secrets {
		copy(secrets[i][:], s)
	}
	idx, msg, err := pqsphinx.DecryptError(secrets, fc.packet)
	switch {
	case err == nil:
		fc.verdict = "ok"

	case errors.Is(err, pqsphinx.ErrFailureOrigin):
		fc.verdict = "noOrigin"

	case errors.Is(err, pqsphinx.ErrFailureSize) &&
		len(fc.packet) < pqsphinx.HMACSize+4:

		fc.verdict = "short"

	case errors.Is(err, pqsphinx.ErrFailureSize):
		fc.verdict = "malformed"

	default:
		log.Fatalf("%s: unexpected error: %v", fc.name, err)
	}
	fc.gotIndex, fc.gotMsg = idx, msg

	for _, s := range fc.secrets {
		fc.streams = append(fc.streams, ammagStream(s, len(fc.packet)))
	}
}

// wrapBack carries a packet built at hop origin back to the origin node,
// recording it after each hop's layer, the failing hop's first.
func wrapBack(secrets [][]byte, origin int, packet []byte) [][]byte {
	layers := make([][]byte, origin+1)
	layers[origin] = packet
	for i := origin - 1; i >= 0; i-- {
		var ss pqsphinx.SharedSecret
		copy(ss[:], secrets[i])
		layers[i] = pqsphinx.WrapError(&ss, layers[i+1])
	}

	return layers
}

// authenticated builds a packet whose body is given and whose HMAC is the
// failing hop's, under that hop's layer, and carries it back.
func authenticated(secrets [][]byte, origin int, body []byte) []byte {
	var ss pqsphinx.SharedSecret
	copy(ss[:], secrets[origin])
	plain := append(umTag(secrets[origin], body), body...)

	return wrapBack(secrets, origin, pqsphinx.WrapError(&ss, plain))[0]
}

// failureCases builds the failure cases.
func failureCases() []failureCase {
	const hops = 5
	secrets := make([][]byte, hops)
	rng := seeded("pq-sphinx lean failure secrets")
	for i := range secrets {
		secrets[i] = readN(rng, 32)
	}

	var cases []failureCase
	add := func(fc failureCase) {
		decryptVerdict(&fc)
		cases = append(cases, fc)
	}

	// Every failing position, with messages that need padding, fill it
	// exactly, and need none.
	msgs := []struct {
		name string
		msg  []byte
	}{
		{"empty message", nil},
		{"short message", []byte("temporary_channel_failure")},
		{"256-byte message", bytes.Repeat([]byte{0xaa}, 256)},
		{"1000-byte message", bytes.Repeat([]byte{0xbb}, 1000)},
	}
	for origin := range hops {
		var ss pqsphinx.SharedSecret
		copy(ss[:], secrets[origin])
		for _, m := range msgs {
			pkt, err := pqsphinx.EncryptError(&ss, m.msg)
			if err != nil {
				log.Fatal(err)
			}
			layers := wrapBack(secrets, origin, pkt)
			add(failureCase{
				name: fmt.Sprintf("hop %d fails, %s", origin,
					m.name),
				secrets: secrets, built: true, origin: origin,
				msg: m.msg, pad: max(0, 256-len(m.msg)),
				layers: layers, packet: layers[0],
			})
		}

		// The same failure with one bit flipped in transit.
		layers := wrapBack(secrets, origin, mustEncrypt(&ss))
		flipped := flip(layers[0], len(layers[0])/2)
		add(failureCase{
			name: fmt.Sprintf("hop %d fails, one bit flipped",
				origin),
			secrets: secrets, packet: flipped,
		})
	}

	// Bodies authenticated by hop 2 that EncryptError would never write:
	// a length field that overruns the body, the longest one that does
	// not, one byte past it, and a pad length field that does not match
	// the padding.
	body := func(msgLen int, data []byte, padLen int) []byte {
		b := binary.BigEndian.AppendUint16(nil, uint16(msgLen))
		b = append(b, data...)

		return binary.BigEndian.AppendUint16(b, uint16(padLen))
	}
	data := []byte("some failure data")
	for _, c := range []struct {
		name string
		body []byte
	}{
		{"length field 0xffff", body(0xffff, data, 0)},
		{"length field at the bound", body(len(data), data, 0)},
		{"length field one past the bound", body(len(data)+1, data, 0)},
		{"pad length field wrong", body(3, data, 900)},
	} {
		add(failureCase{
			name:    "hop 2 authenticates a " + c.name,
			secrets: secrets,
			packet:  authenticated(secrets, 2, c.body),
		})
	}

	// Packets on each side of the length floor.
	floor := pqsphinx.HMACSize + 4
	filler := readN(seeded("pq-sphinx lean failure filler"), floor)
	add(failureCase{
		name: "one byte under the floor", secrets: secrets,
		packet: filler[:floor-1],
	})
	add(failureCase{
		name: "random bytes at the floor", secrets: secrets,
		packet: filler,
	})

	add(bolt4Case())

	return cases
}

// mustEncrypt is EncryptError on a fixed short message.
func mustEncrypt(ss *pqsphinx.SharedSecret) []byte {
	pkt, err := pqsphinx.EncryptError(ss, []byte("temporary_channel_failure"))
	if err != nil {
		log.Fatal(err)
	}

	return pkt
}

// bolt4Case reads the BOLT 4 "Returning Errors" vector, which lists the
// packet after each node's layer from the failing node back. The failing node
// pads beyond the minimum, which EncryptError does not do, so the Lean side
// rebuilds it with the recorded pad length.
func bolt4Case() failureCase {
	raw, err := os.ReadFile("testdata/bolt4-failure.json")
	if err != nil {
		log.Fatal(err)
	}
	var v struct {
		FailureMessage string `json:"failure_message"`
		PadLen         int    `json:"pad_len"`
		Hops           []struct {
			Node         int    `json:"node"`
			SharedSecret string `json:"shared_secret"`
			Packet       string `json:"packet"`
		} `json:"hops"`
	}
	if err := json.Unmarshal(raw, &v); err != nil {
		log.Fatal(err)
	}

	n := len(v.Hops)
	fc := failureCase{
		name:    "BOLT 4 Returning Errors vector",
		secrets: make([][]byte, n), layers: make([][]byte, n),
		built: true, origin: n - 1, msg: mustHex(v.FailureMessage),
		pad: v.PadLen,
	}
	for _, h := range v.Hops {
		fc.secrets[h.Node] = mustHex(h.SharedSecret)
		fc.layers[h.Node] = mustHex(h.Packet)
	}
	fc.packet = fc.layers[0]

	return fc
}

// writeFailure writes one failure case as a Lean definition.
func writeFailure(b *strings.Builder, ident string, fc failureCase) {
	list := func(bs [][]byte) string {
		parts := make([]string, len(bs))
		for i, x := range bs {
			parts[i] = lean(x)
		}

		return "[" + strings.Join(parts, ",\n      ") + "]"
	}
	fmt.Fprintf(b, "/-- %s -/\n", fc.name)
	fmt.Fprintf(b, "def %s : FailureCase :=\n", ident)
	fmt.Fprintf(b, "  { name := %q, built := %v, origin := %d, pad := %d,\n",
		fc.name, fc.built, fc.origin, fc.pad)
	fmt.Fprintf(b, "    msg := %s,\n", lean(fc.msg))
	fmt.Fprintf(b, "    secrets := %s,\n", list(fc.secrets))
	fmt.Fprintf(b, "    streams := %s,\n", list(fc.streams))
	fmt.Fprintf(b, "    layers := %s,\n", list(fc.layers))
	fmt.Fprintf(b, "    packet := %s,\n", lean(fc.packet))
	fmt.Fprintf(b, "    verdict := %q, gotIndex := %d, gotMsg := %s }\n\n",
		fc.verdict, fc.gotIndex, lean(fc.gotMsg))
}
