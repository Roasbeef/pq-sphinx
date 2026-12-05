package pqsphinx

import (
	"errors"
	"fmt"
	"io"

	"github.com/roasbeef/pq-sphinx/kem"
)

var (
	// ErrRoute is returned when a route cannot be encoded: it is empty,
	// or its frames do not fit in the routing info.
	ErrRoute = errors.New("pqsphinx: invalid route")

	// ErrPacketSize is returned when a serialized packet has the wrong
	// length for the parameters in use.
	ErrPacketSize = errors.New("pqsphinx: wrong packet size")

	// ErrVersion is returned when a packet's version byte is not the one
	// the parameters name.
	ErrVersion = errors.New("pqsphinx: unknown packet version")
)

// Hop is one node on a route and the data to deliver to it.
type Hop struct {
	// PublicKey is the node's KEM encapsulation key.
	PublicKey kem.PublicKey

	// Payload is the opaque per-hop data, a TLV stream in Lightning.
	Payload []byte
}

// Packet is one onion packet. Its serialized form is
//
//	version (1) | ciphertext (C) | routing_info (R) | hmac (32)
//
// where C is the KEM ciphertext size and R is Params.RoutingInfoSize.
type Packet struct {
	// Version is the packet format version.
	Version byte

	// Ciphertext is the KEM ciphertext addressed to the hop that will
	// process this packet.
	Ciphertext []byte

	// RoutingInfo is the layered, encrypted sequence of hop frames.
	RoutingInfo []byte

	// HMAC authenticates Version, Ciphertext, RoutingInfo and the
	// associated data
	// under a key only the processing hop can derive.
	HMAC [HMACSize]byte
}

// Encode returns the serialized packet.
func (p *Packet) Encode() []byte {
	b := make([]byte, 0, 1+len(p.Ciphertext)+len(p.RoutingInfo)+HMACSize)
	b = append(b, p.Version)
	b = append(b, p.Ciphertext...)
	b = append(b, p.RoutingInfo...)
	b = append(b, p.HMAC[:]...)

	return b
}

// DecodePacket parses a serialized packet under params. It checks only the
// length and the version; authentication happens in Process.
func DecodePacket(params Params, b []byte) (*Packet, error) {
	if len(b) != params.PacketSize() {
		return nil, fmt.Errorf("%w: got %d bytes, want %d",
			ErrPacketSize, len(b), params.PacketSize())
	}
	if b[0] != params.Version {
		return nil, fmt.Errorf("%w: %d", ErrVersion, b[0])
	}

	ctEnd := 1 + params.KEM.CiphertextSize()
	riEnd := ctEnd + params.RoutingInfoSize

	p := &Packet{
		Version:     b[0],
		Ciphertext:  append([]byte(nil), b[1:ctEnd]...),
		RoutingInfo: append([]byte(nil), b[ctEnd:riEnd]...),
	}
	copy(p.HMAC[:], b[riEnd:])

	return p, nil
}

// frameSize returns the number of routing-info bytes a hop's frame occupies.
// A frame is
//
//	length (BigSize) | payload | next_hmac (32) | next_ciphertext (C)
//
// and the final hop's frame omits next_ciphertext, since nothing follows it.
func frameSize(payloadLen, ciphertextSize int, final bool) int {
	n := bigSizeLen(uint64(payloadLen)) + payloadLen + HMACSize
	if !final {
		n += ciphertextSize
	}

	return n
}

// generateFiller computes the bytes that will sit at the tail of the routing
// info when the final hop receives it.
//
// Each hop strips its frame from the front of the routing info and extends
// the tail with keystream to keep the length constant. Those tail bytes are
// not under the sender's control, but they are predictable, and the final
// hop's HMAC must cover them. This replays the tail's history: at every hop
// before the last, the existing filler is re-encrypted along with the rest of
// the routing info, and the hop's own frame length of fresh keystream is
// appended.
func generateFiller(routingInfoSize int, frameSizes []int,
	secrets []SharedSecret) []byte {

	var filler []byte
	for i := 0; i < len(frameSizes)-1; i++ {
		// Hop i sees the current filler at the tail of the routing
		// info, at offset routingInfoSize-len(filler), and its
		// keystream continues past the end for frameSizes[i] bytes.
		start := routingInfoSize - len(filler)
		filler = append(filler, make([]byte, frameSizes[i])...)

		stream := keystream(
			deriveKey(labelRho, &secrets[i]),
			routingInfoSize+frameSizes[i],
		)
		xorBytes(filler, stream[start:])
	}

	return filler
}

// NewPacket builds the onion packet for a route.
//
// rand supplies the encapsulation seeds and the routing-info padding; pass
// crypto/rand.Reader. assocData is bound into every hop's HMAC and never
// transmitted, so each hop must already know it (in Lightning it is the
// payment hash).
//
// It returns the packet for the first hop and the secret shared with each
// hop, in route order. The sender needs the secrets to decrypt a failure
// message, and must otherwise keep them private.
func NewPacket(params Params, rand io.Reader, hops []Hop,
	assocData []byte) (*Packet, []SharedSecret, error) {

	if err := params.Validate(); err != nil {
		return nil, nil, err
	}

	var (
		numHops = len(hops)
		ctSize  = params.KEM.CiphertextSize()
		riSize  = params.RoutingInfoSize
	)
	if numHops == 0 {
		return nil, nil, fmt.Errorf("%w: no hops", ErrRoute)
	}

	// Check the route fits before doing any public-key work.
	var (
		frameSizes = make([]int, numHops)
		total      int
	)
	for i, hop := range hops {
		frameSizes[i] = frameSize(
			len(hop.Payload), ctSize, i == numHops-1,
		)
		total += frameSizes[i]
	}
	if total > riSize {
		return nil, nil, fmt.Errorf("%w: frames need %d bytes, "+
			"routing info holds %d", ErrRoute, total, riSize)
	}

	// Encapsulate to every hop. Unlike classical Sphinx, the hops' secrets
	// are independent of one another.
	var (
		ciphertexts = make([][]byte, numHops)
		secrets     = make([]SharedSecret, numHops)
	)
	for i, hop := range hops {
		ct, ss, err := kem.Encapsulate(params.KEM, rand, hop.PublicKey)
		if err != nil {
			return nil, nil, fmt.Errorf("pqsphinx: hop %d: %w", i,
				err)
		}
		ciphertexts[i], secrets[i] = ct, ss
	}

	filler := generateFiller(riSize, frameSizes, secrets)

	// Start from random bytes, so that the space the route does not use
	// is indistinguishable from encrypted frames to the final hop.
	routingInfo := make([]byte, riSize)
	if _, err := io.ReadFull(rand, routingInfo); err != nil {
		return nil, nil, fmt.Errorf("pqsphinx: reading padding: %w",
			err)
	}

	// Wrap the layers from the final hop outward. The zero HMAC tells the
	// final hop that nothing follows.
	var nextHMAC [HMACSize]byte
	for i := numHops - 1; i >= 0; i-- {
		frame := make([]byte, 0, frameSizes[i])
		frame = appendBigSize(frame, uint64(len(hops[i].Payload)))
		frame = append(frame, hops[i].Payload...)
		frame = append(frame, nextHMAC[:]...)
		if i < numHops-1 {
			frame = append(frame, ciphertexts[i+1]...)
		}

		// Shift right to make room, dropping the bytes that fall off
		// the end, then put this hop's frame at the front.
		copy(routingInfo[len(frame):], routingInfo)
		copy(routingInfo, frame)

		stream := keystream(deriveKey(labelRho, &secrets[i]), riSize)
		xorBytes(routingInfo, stream)

		// The final hop's view ends in the filler, not in whatever the
		// shift left there.
		if i == numHops-1 {
			copy(routingInfo[riSize-len(filler):], filler)
		}

		nextHMAC = packetHMAC(
			&secrets[i], params.Version, ciphertexts[i],
			routingInfo, assocData,
		)
	}

	return &Packet{
		Version:     params.Version,
		Ciphertext:  ciphertexts[0],
		RoutingInfo: routingInfo,
		HMAC:        nextHMAC,
	}, secrets, nil
}
