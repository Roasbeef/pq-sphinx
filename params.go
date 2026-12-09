// Package pqsphinx implements KEM Sphinx for Lightning: the onion packet
// format of BOLT 4 with its secp256k1 key blinding replaced by one KEM
// ciphertext per hop.
//
// Classical Sphinx carries a single group element and has every hop blind it
// for the next. No standardized post-quantum KEM offers that operation, so
// this format follows David Stainton's "Post Quantum Sphinx" (eprint
// 2023/1960) instead. The sender encapsulates to every hop up front. The
// ciphertext for the first hop sits in the packet header, and the ciphertext
// for each later hop rides inside the encrypted frame of the hop before it.
//
// Everything else is BOLT 4 as deployed: variable-length hop payloads behind
// a BigSize length, ChaCha20 for the routing-info stream, HMAC-SHA256 for
// integrity, the same key labels, and a zero HMAC to mark the final hop.
// There is no separate payload section; a hop's data lives in its frame.
//
// A packet travels through the code in three steps. NewPacket builds it from
// a list of hops. Process peels one layer with a hop's private key and
// returns that hop's payload along with the packet to forward. The failure
// path runs in reverse: EncryptError and WrapError obfuscate a failure
// message hop by hop, and DecryptError lets the sender attribute it.
//
// The KEM is a parameter. Nothing in this package depends on which scheme is
// in use beyond its ciphertext size, which fixes the packet geometry. See the
// kem package for the interface and the implemented schemes.
package pqsphinx

import (
	"errors"
	"fmt"

	"github.com/roasbeef/pq-sphinx/kem"
)

const (
	// HMACSize is the length of the per-hop HMAC-SHA256 tag.
	HMACSize = 32

	// DefaultFrameSize is the per-hop budget, excluding the KEM
	// ciphertext, used to size a packet: the BigSize length prefix, the
	// payload and the HMAC. It is the figure the Delving Bitcoin sizing
	// tables use for a TLV payload.
	DefaultFrameSize = 132

	// MaxPacketSize is the largest packet a Lightning message can carry.
	// BOLT 1 caps a message at 65535 bytes including its two-byte type.
	MaxPacketSize = 65533
)

// ErrParams is returned when a parameter set is internally inconsistent.
var ErrParams = errors.New("pqsphinx: invalid parameters")

// Params fixes the wire format of a packet. All nodes on a route must agree
// on it, since a hop cannot parse a packet built under different parameters.
type Params struct {
	// Version is the first byte of every packet. A hop rejects a packet
	// whose version it does not implement.
	Version byte

	// KEM is the scheme hops are addressed with.
	KEM kem.Scheme

	// RoutingInfoSize is the fixed length in bytes of the encrypted
	// routing information. It bounds the total size of all hop frames on
	// a route, and so the number of hops.
	RoutingInfoSize int
}

// RoutingInfoSize returns the routing-info length that holds maxHops hops
// when each hop spends frameSize bytes on its length prefix, payload and
// HMAC. Every hop but the last also carries the next hop's ciphertext.
func RoutingInfoSize(ciphertextSize, maxHops, frameSize int) int {
	return maxHops*frameSize + (maxHops-1)*ciphertextSize
}

// PacketSize returns the serialized packet length for a given KEM ciphertext
// size and routing-info size: version, header ciphertext, routing info, HMAC.
func PacketSize(ciphertextSize, routingInfoSize int) int {
	return 1 + ciphertextSize + routingInfoSize + HMACSize
}

// MaxHops returns the largest hop count whose packet, sized as RoutingInfoSize
// and PacketSize describe, fits in limit bytes. It returns zero if not even
// one hop fits.
func MaxHops(ciphertextSize, frameSize, limit int) int {
	// An n-hop packet is n*(ciphertextSize+frameSize) bytes plus the
	// version byte and the HMAC.
	return max(0, (limit-1-HMACSize)/(ciphertextSize+frameSize))
}

// NewParams returns parameters for scheme with room for maxHops hops of
// DefaultFrameSize bytes each.
func NewParams(version byte, scheme kem.Scheme, maxHops int) (Params, error) {
	p := Params{
		Version: version,
		KEM:     scheme,
		RoutingInfoSize: RoutingInfoSize(
			scheme.CiphertextSize(), maxHops, DefaultFrameSize,
		),
	}

	return p, p.Validate()
}

// PacketSize returns the serialized length of every packet under p.
func (p Params) PacketSize() int {
	return PacketSize(p.KEM.CiphertextSize(), p.RoutingInfoSize)
}

// Validate checks that p describes a packet that can hold at least one hop
// and that fits in a Lightning message.
func (p Params) Validate() error {
	switch {
	case p.KEM == nil:
		return fmt.Errorf("%w: no KEM", ErrParams)

	// Nine bytes is the longest BigSize. Requiring room for it, and not
	// just for the one-byte form, is what lets the frame parser subtract
	// the prefix length from the routing-info size without a sign check.
	case p.RoutingInfoSize < 9+HMACSize:
		return fmt.Errorf("%w: routing info of %d bytes cannot hold "+
			"a frame", ErrParams, p.RoutingInfoSize)

	// This case comes before the sum below so that the sum cannot wrap:
	// a routing info size near the largest int would make the packet
	// size negative, and the next comparison would then pass.
	case p.RoutingInfoSize > MaxPacketSize:
		return fmt.Errorf("%w: routing info of %d bytes exceeds the "+
			"%d byte message limit", ErrParams, p.RoutingInfoSize,
			MaxPacketSize)

	case p.PacketSize() > MaxPacketSize:
		return fmt.Errorf("%w: packet of %d bytes exceeds the %d "+
			"byte message limit", ErrParams, p.PacketSize(),
			MaxPacketSize)
	}

	return nil
}
