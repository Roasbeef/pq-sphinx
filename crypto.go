package pqsphinx

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/binary"
	"errors"

	"golang.org/x/crypto/chacha20"
)

// SharedSecret is the 32-byte secret a sender shares with one hop.
type SharedSecret = [32]byte

// The key labels are those of BOLT 4, so the failure-message scheme carries
// over without change. BOLT 4's "pad" label has no counterpart here, because
// there is no session key to derive padding from; the sender draws padding
// from its random source instead.
const (
	// labelRho derives the key for the routing-info stream cipher.
	labelRho = "rho"

	// labelMu derives the key for the packet HMAC.
	labelMu = "mu"

	// labelUm derives the key for the failure-message HMAC.
	labelUm = "um"

	// labelAmmag derives the key for the failure-message stream cipher.
	labelAmmag = "ammag"

	// labelReplay derives the replay tag.
	labelReplay = "replay"
)

// deriveKey derives a single-purpose key from a shared secret, as in BOLT 4:
// HMAC-SHA256 with the label as the HMAC key and the secret as the message.
func deriveKey(label string, ss *SharedSecret) [32]byte {
	mac := hmac.New(sha256.New, []byte(label))
	mac.Write(ss[:])

	var key [32]byte
	mac.Sum(key[:0])

	return key
}

// newStream returns the ChaCha20 keystream for key with an all-zero nonce.
// A key is used for exactly one stream, so the fixed nonce is safe.
func newStream(key [32]byte) *chacha20.Cipher {
	var nonce [chacha20.NonceSize]byte

	// The key and nonce lengths are fixed and valid, so this cannot fail.
	c, err := chacha20.NewUnauthenticatedCipher(key[:], nonce[:])
	if err != nil {
		panic(err)
	}

	return c
}

// keystream returns the first n bytes of the ChaCha20 keystream for key.
func keystream(key [32]byte, n int) []byte {
	out := make([]byte, n)
	newStream(key).XORKeyStream(out, out)

	return out
}

// xorBytes sets dst[i] to dst[i] XOR src[i] over the length of src.
func xorBytes(dst, src []byte) {
	for i := range src {
		dst[i] ^= src[i]
	}
}

// packetHMAC authenticates one layer of a packet. It covers the version
// byte, the KEM ciphertext addressed to the hop, the routing info as that hop
// receives it, and the associated data the application binds the packet to.
// Covering the version means a packet built for one suite cannot be replayed
// to a hop under another suite that happens to share its key and geometry.
func packetHMAC(ss *SharedSecret, version byte, ciphertext, routingInfo,
	assocData []byte) [HMACSize]byte {

	key := deriveKey(labelMu, ss)
	mac := hmac.New(sha256.New, key[:])
	mac.Write([]byte{version})
	mac.Write(ciphertext)
	mac.Write(routingInfo)
	mac.Write(assocData)

	var tag [HMACSize]byte
	mac.Sum(tag[:0])

	return tag
}

// errBigSize is returned for a truncated or non-canonical BigSize.
var errBigSize = errors.New("pqsphinx: invalid BigSize")

// bigSizeLen returns the encoded length of v as a BOLT 1 BigSize.
func bigSizeLen(v uint64) int {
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

// appendBigSize appends the BOLT 1 BigSize encoding of v to b.
func appendBigSize(b []byte, v uint64) []byte {
	switch {
	case v < 0xfd:
		return append(b, byte(v))
	case v <= 0xffff:
		return binary.BigEndian.AppendUint16(append(b, 0xfd), uint16(v))
	case v <= 0xffffffff:
		return binary.BigEndian.AppendUint32(append(b, 0xfe), uint32(v))
	default:
		return binary.BigEndian.AppendUint64(append(b, 0xff), v)
	}
}

// readBigSize decodes a BigSize from the front of b, returning the value and
// the number of bytes it occupied. Non-minimal encodings are rejected.
func readBigSize(b []byte) (uint64, int, error) {
	if len(b) == 0 {
		return 0, 0, errBigSize
	}

	var (
		v uint64
		n int
	)
	switch b[0] {
	case 0xfd:
		if len(b) < 3 {
			return 0, 0, errBigSize
		}
		v, n = uint64(binary.BigEndian.Uint16(b[1:])), 3

	case 0xfe:
		if len(b) < 5 {
			return 0, 0, errBigSize
		}
		v, n = uint64(binary.BigEndian.Uint32(b[1:])), 5

	case 0xff:
		if len(b) < 9 {
			return 0, 0, errBigSize
		}
		v, n = binary.BigEndian.Uint64(b[1:]), 9

	default:
		v, n = uint64(b[0]), 1
	}

	if bigSizeLen(v) != n {
		return 0, 0, errBigSize
	}

	return v, n, nil
}
