package pqsphinx

import (
	"crypto/hmac"
	"errors"
	"fmt"
	"sync"

	"github.com/roasbeef/pq-sphinx/kem"
)

var (
	// ErrHMAC is returned when a packet fails authentication. It covers
	// every way a packet can be wrong for this hop: built for another
	// key, modified in transit, or bound to different associated data.
	ErrHMAC = errors.New("pqsphinx: packet HMAC mismatch")

	// ErrFrame is returned when an authenticated packet carries a frame
	// that does not parse. Only a faulty sender can cause this.
	ErrFrame = errors.New("pqsphinx: malformed hop frame")

	// ErrReplay is returned by Router when a packet has been seen before.
	ErrReplay = errors.New("pqsphinx: replayed packet")
)

// ReplayTag identifies a packet to the hop that processed it. Two packets
// yield the same tag at a hop exactly when they carry the same shared secret,
// which for an honest sender means they are the same packet.
type ReplayTag [32]byte

// Processed is the result of peeling one layer from a packet.
type Processed struct {
	// Payload is the data the sender addressed to this hop.
	Payload []byte

	// Next is the packet to forward, or nil if this hop is the final one.
	Next *Packet

	// SharedSecret is the secret this hop shares with the sender. The hop
	// needs it to encrypt or wrap a failure message.
	SharedSecret SharedSecret

	// ReplayTag must be checked against, and recorded in, a log of
	// packets already processed with this private key. A hop that
	// forwards a replayed packet lets an observer trace the route.
	ReplayTag ReplayTag
}

// Process peels one layer from pkt using the hop's private key. assocData
// must be the value the sender bound the packet to.
//
// Process does not detect replays. Callers either use Router, or check
// Processed.ReplayTag themselves before acting on the result.
func Process(params Params, sk kem.PrivateKey, pkt *Packet,
	assocData []byte) (*Processed, error) {

	if err := params.Validate(); err != nil {
		return nil, err
	}

	var (
		ctSize = params.KEM.CiphertextSize()
		riSize = params.RoutingInfoSize
	)
	switch {
	case pkt.Version != params.Version:
		return nil, fmt.Errorf("%w: %d", ErrVersion, pkt.Version)

	case len(pkt.Ciphertext) != ctSize, len(pkt.RoutingInfo) != riSize:
		return nil, ErrPacketSize
	}

	// A lattice KEM never fails here: a ciphertext that was not built for
	// this key decapsulates to an unrelated secret, and the HMAC check
	// below rejects it. A Diffie-Hellman KEM can fail outright on an
	// invalid point. Both cases are reported the same way. Any other
	// error, such as a private key from the wrong scheme, is the caller's
	// mistake and is passed through.
	ss, err := params.KEM.Decapsulate(sk, pkt.Ciphertext)
	switch {
	case errors.Is(err, kem.ErrCiphertext):
		return nil, ErrHMAC

	case err != nil:
		return nil, err
	}

	want := packetHMAC(
		&ss, pkt.Version, pkt.Ciphertext, pkt.RoutingInfo, assocData,
	)
	if !hmac.Equal(want[:], pkt.HMAC[:]) {
		return nil, ErrHMAC
	}

	// Decrypt the routing info. The stream is kept, because forwarding
	// extends the routing info with the keystream bytes that follow.
	stream := newStream(deriveKey(labelRho, &ss))
	info := make([]byte, riSize)
	stream.XORKeyStream(info, pkt.RoutingInfo)

	payloadLen, lenSize, err := readBigSize(info)
	if err != nil {
		return nil, ErrFrame
	}

	// The length is attacker chosen once a sender has authenticated the
	// packet, so it is bounded as an unsigned value before any conversion.
	// Validate guarantees the subtraction cannot go negative.
	if payloadLen > uint64(riSize-lenSize-HMACSize) {
		return nil, ErrFrame
	}
	payloadEnd := lenSize + int(payloadLen)

	result := &Processed{
		Payload:      append([]byte(nil), info[lenSize:payloadEnd]...),
		SharedSecret: ss,
		ReplayTag:    ReplayTag(deriveKey(labelReplay, &ss)),
	}

	var nextHMAC [HMACSize]byte
	copy(nextHMAC[:], info[payloadEnd:])

	// A zero HMAC marks the final hop. Its frame has no next ciphertext.
	if nextHMAC == [HMACSize]byte{} {
		return result, nil
	}

	frameEnd := payloadEnd + HMACSize + ctSize
	if frameEnd > riSize {
		return nil, ErrFrame
	}

	// Drop this hop's frame from the front and extend the tail with
	// keystream, which is what encrypting zero bytes produces. The sender
	// predicted these tail bytes when it computed the filler.
	next := &Packet{
		Version:     pkt.Version,
		Ciphertext:  append([]byte(nil), info[frameEnd-ctSize:frameEnd]...),
		RoutingInfo: make([]byte, riSize),
		HMAC:        nextHMAC,
	}
	kept := copy(next.RoutingInfo, info[frameEnd:])
	stream.XORKeyStream(next.RoutingInfo[kept:], next.RoutingInfo[kept:])
	result.Next = next

	return result, nil
}

// ReplayLog records the packets a hop has processed.
type ReplayLog interface {
	// Record stores tag and reports whether it was absent before. It must
	// be atomic: of two concurrent calls with the same tag, exactly one
	// returns true.
	Record(tag ReplayTag) bool
}

// MemoryReplayLog is a ReplayLog held in memory. It never forgets a tag, so
// it suits tests and short-lived processes. A real node needs a persistent
// log that it can prune, for instance by HTLC expiry.
type MemoryReplayLog struct {
	mu   sync.Mutex
	seen map[ReplayTag]struct{}
}

// NewMemoryReplayLog returns an empty in-memory replay log.
func NewMemoryReplayLog() *MemoryReplayLog {
	return &MemoryReplayLog{seen: make(map[ReplayTag]struct{})}
}

// Record stores tag and reports whether it was absent before.
func (m *MemoryReplayLog) Record(tag ReplayTag) bool {
	m.mu.Lock()
	defer m.mu.Unlock()

	if _, ok := m.seen[tag]; ok {
		return false
	}
	m.seen[tag] = struct{}{}

	return true
}

// Router is one hop's packet processor: a private key, the parameters it
// speaks, and the replay log that goes with that key.
type Router struct {
	params Params
	sk     kem.PrivateKey
	log    ReplayLog
}

// NewRouter returns a Router for the given key. The log must be dedicated to
// that key, and must outlive the Router if the key does.
func NewRouter(params Params, sk kem.PrivateKey, log ReplayLog) *Router {
	return &Router{params: params, sk: sk, log: log}
}

// Process peels one layer from pkt and rejects it if it was seen before.
func (r *Router) Process(pkt *Packet, assocData []byte) (*Processed, error) {
	result, err := Process(r.params, r.sk, pkt, assocData)
	if err != nil {
		return nil, err
	}
	if !r.log.Record(result.ReplayTag) {
		return nil, ErrReplay
	}

	return result, nil
}
