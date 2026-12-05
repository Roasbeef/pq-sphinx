package pqsphinx

import (
	"bytes"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"os"
	"testing"

	"github.com/roasbeef/pq-sphinx/kem"
	"github.com/stretchr/testify/require"
)

// TestFailureRoundTrip has each hop of a route fail in turn, carries the
// failure back through the earlier hops, and checks that the sender recovers
// the message and names the right hop.
func TestFailureRoundTrip(t *testing.T) {
	t.Parallel()

	params, err := NewParams(testVersion, kem.MLKEM768, 6)
	require.NoError(t, err)

	rng := seeded("failure")
	route := newTestRoute(t, kem.MLKEM768, rng, payloadsOf(5, 30))
	pkt, secrets, err := NewPacket(params, rng, route.hops, nil)
	require.NoError(t, err)
	results := walk(t, params, route, pkt, nil)

	for failing := range results {
		for _, msg := range [][]byte{
			nil,
			[]byte("temporary_channel_failure"),
			bytes.Repeat([]byte{0xaa}, FailureDataSize),
			bytes.Repeat([]byte{0xbb}, 1000),
		} {
			packet, err := EncryptError(
				&results[failing].SharedSecret, msg,
			)
			require.NoError(t, err)

			// Short messages are padded to one common length.
			require.Len(t, packet, HMACSize+2+2+max(
				FailureDataSize, len(msg),
			))

			for i := failing - 1; i >= 0; i-- {
				packet = WrapError(
					&results[i].SharedSecret, packet,
				)
			}

			origin, got, err := DecryptError(secrets, packet)
			require.NoError(t, err)
			require.Equal(t, failing, origin)
			require.True(t, bytes.Equal(msg, got))

			// A corrupted failure cannot be attributed.
			packet[len(packet)/2] ^= 1
			_, _, err = DecryptError(secrets, packet)
			require.ErrorIs(t, err, ErrFailureOrigin)
		}
	}
}

// TestFailureSizes checks the length limits on both ends of the failure
// path.
func TestFailureSizes(t *testing.T) {
	t.Parallel()

	var ss SharedSecret
	_, err := EncryptError(&ss, make([]byte, maxFailureSize+1))
	require.ErrorIs(t, err, ErrFailureSize)

	_, _, err = DecryptError([]SharedSecret{ss}, make([]byte, 35))
	require.ErrorIs(t, err, ErrFailureSize)
}

// TestMalformedFailureIsAttributed checks that a hop which authenticates a
// failure whose length field overruns the packet is still named. The sender
// has proof of who sent it, and needs the index to penalize that hop.
func TestMalformedFailureIsAttributed(t *testing.T) {
	t.Parallel()

	secrets := []SharedSecret{{1}, {2}, {3}}
	const failing = 1

	packet, err := EncryptError(&secrets[failing], []byte("msg"))
	require.NoError(t, err)

	// Rebuild the plaintext with a length that runs past the end, and
	// authenticate it as the failing hop would.
	plain := WrapError(&secrets[failing], packet)
	binary.BigEndian.PutUint16(plain[HMACSize:], 0xffff)
	key := deriveKey(labelUm, &secrets[failing])
	mac := hmac.New(sha256.New, key[:])
	mac.Write(plain[HMACSize:])
	copy(plain, mac.Sum(nil))

	packet = WrapError(&secrets[failing], plain)
	packet = WrapError(&secrets[0], packet)

	origin, msg, err := DecryptError(secrets, packet)
	require.ErrorIs(t, err, ErrFailureSize)
	require.Equal(t, failing, origin)
	require.Nil(t, msg)
}

// TestFailureMatchesBOLT4 checks the failure path against the test vector in
// BOLT 4, which is independent of this code. The vector gives five hops'
// shared secrets, the failure message the last one sends, and the packet
// after each hop's layer. Matching it pins the key derivation, the ChaCha20
// stream, the packet layout and the layering order to what Lightning nodes
// already implement.
func TestFailureMatchesBOLT4(t *testing.T) {
	t.Parallel()

	data, err := os.ReadFile("testdata/bolt4-failure.json")
	require.NoError(t, err)

	var vector struct {
		FailureMessage string `json:"failure_message"`
		PadLen         int    `json:"pad_len"`
		Hops           []struct {
			Node         int    `json:"node"`
			SharedSecret string `json:"shared_secret"`
			Packet       string `json:"packet"`
		} `json:"hops"`
	}
	require.NoError(t, json.Unmarshal(data, &vector))
	require.Len(t, vector.Hops, 5)

	unhex := func(s string) []byte {
		b, err := hex.DecodeString(s)
		require.NoError(t, err)

		return b
	}
	message := unhex(vector.FailureMessage)

	// The vector lists hops from the failing node back to the first.
	secrets := make([]SharedSecret, len(vector.Hops))
	var packet []byte
	for i, hop := range vector.Hops {
		var ss SharedSecret
		copy(ss[:], unhex(hop.SharedSecret))
		secrets[hop.Node] = ss

		if i == 0 {
			packet = encryptError(&ss, message, vector.PadLen)
		} else {
			packet = WrapError(&ss, packet)
		}
		require.Equal(
			t, hop.Packet, hex.EncodeToString(packet),
			"node %d", hop.Node,
		)
	}

	origin, got, err := DecryptError(secrets, packet)
	require.NoError(t, err)
	require.Equal(t, len(secrets)-1, origin)
	require.Equal(t, message, got)
}
