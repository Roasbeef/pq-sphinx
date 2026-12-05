package pqsphinx

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/binary"
	"errors"
	"fmt"
)

// Failure messages travel back along the route using only the per-hop shared
// secrets, so BOLT 4's scheme applies unchanged: which primitive produced
// the secret makes no difference. The failing hop builds
//
//	hmac (32) | failure_len (2) | failuremsg | pad_len (2) | pad
//
// with the HMAC keyed by its "um" key, and encrypts it with its "ammag"
// stream. Every hop on the way back adds its own "ammag" layer. The sender
// strips the layers in route order until an HMAC verifies, which names the
// hop that failed. TestFailureMatchesBOLT4 checks this file against the
// vector in BOLT 4.

const (
	// FailureDataSize is the minimum length of failuremsg plus pad. BOLT 4
	// has the failing hop pad to at least 256 bytes so that the packet
	// length does not reveal the failure type.
	FailureDataSize = 256

	// maxFailureSize is the longest failuremsg the two-byte length field
	// can describe.
	maxFailureSize = 0xffff

	// minFailurePacketSize is the length of a failure packet with an
	// empty message and no padding.
	minFailurePacketSize = HMACSize + 2 + 2
)

var (
	// ErrFailureSize is returned when a failure message is too long, or
	// a failure packet's length fields do not describe its contents.
	ErrFailureSize = errors.New("pqsphinx: wrong failure message size")

	// ErrFailureOrigin is returned when no hop's HMAC verifies, so the
	// failure packet cannot be attributed.
	ErrFailureOrigin = errors.New("pqsphinx: failure message matches " +
		"no hop")
)

// EncryptError builds the failure packet at the hop that fails. ss is the
// secret that hop shares with the sender, from Processed.SharedSecret.
//
// A message longer than FailureDataSize gets no padding, so the packet's
// length then reveals the message's. The limit here is the length field's;
// a packet that has to fit in a Lightning message must be far shorter.
func EncryptError(ss *SharedSecret, failure []byte) ([]byte, error) {
	if len(failure) > maxFailureSize {
		return nil, fmt.Errorf("%w: %d bytes, limit %d",
			ErrFailureSize, len(failure), maxFailureSize)
	}

	return encryptError(ss, failure, max(0, FailureDataSize-len(failure))), nil
}

// encryptError builds a failure packet with an explicit pad length. BOLT 4
// lets the failing hop pad beyond the minimum, and its test vector does.
func encryptError(ss *SharedSecret, failure []byte, padLen int) []byte {
	body := make([]byte, 0, 2+len(failure)+2+padLen)
	body = binary.BigEndian.AppendUint16(body, uint16(len(failure)))
	body = append(body, failure...)
	body = binary.BigEndian.AppendUint16(body, uint16(padLen))
	body = append(body, make([]byte, padLen)...)

	key := deriveKey(labelUm, ss)
	mac := hmac.New(sha256.New, key[:])
	mac.Write(body)

	return WrapError(ss, append(mac.Sum(nil), body...))
}

// WrapError adds one hop's encryption layer to a failure packet travelling
// back toward the sender. It is its own inverse.
func WrapError(ss *SharedSecret, packet []byte) []byte {
	out := append([]byte(nil), packet...)
	xorBytes(out, keystream(deriveKey(labelAmmag, ss), len(out)))

	return out
}

// DecryptError recovers a failure message at the sender. secrets are the
// values NewPacket returned. It reports the index of the hop that produced
// the failure along with the message.
//
// A hop whose HMAC verifies but whose length fields are inconsistent is
// still reported, alongside ErrFailureSize: the sender has proof of which
// hop sent the malformed failure.
//
// Every layer is stripped and every HMAC is computed whichever hop matches,
// so the time taken does not reveal the failing hop's position. It does
// reveal the route's length; BOLT 4 recommends a fixed number of iterations
// to hide that, which this function does not do.
func DecryptError(secrets []SharedSecret, packet []byte) (int, []byte,
	error) {

	if len(packet) < minFailurePacketSize {
		return 0, nil, fmt.Errorf("%w: got %d bytes, want at least %d",
			ErrFailureSize, len(packet), minFailurePacketSize)
	}

	var (
		origin  = -1
		message []byte
		sizeErr error
	)
	for i := range secrets {
		packet = WrapError(&secrets[i], packet)
		body := packet[HMACSize:]

		key := deriveKey(labelUm, &secrets[i])
		mac := hmac.New(sha256.New, key[:])
		mac.Write(body)
		// The first hop whose HMAC verifies is the origin. The loop goes
		// on so that every layer is stripped whichever hop that is; a
		// second match would need an HMAC collision.
		if !hmac.Equal(mac.Sum(nil), packet[:HMACSize]) || origin >= 0 {
			continue
		}
		origin = i

		// The message must leave room for the two-byte pad length
		// after it.
		msgLen := int(binary.BigEndian.Uint16(body))
		if msgLen > len(body)-4 {
			sizeErr = ErrFailureSize
			continue
		}
		message = append([]byte(nil), body[2:2+msgLen]...)
	}

	switch {
	case origin < 0:
		return 0, nil, ErrFailureOrigin

	case sizeErr != nil:
		return origin, nil, sizeErr
	}

	return origin, message, nil
}
