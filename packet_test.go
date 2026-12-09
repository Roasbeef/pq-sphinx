package pqsphinx

import (
	"bytes"
	"fmt"
	"io"
	"math"
	"testing"

	"github.com/roasbeef/pq-sphinx/kem"
	"github.com/stretchr/testify/require"
	"golang.org/x/crypto/sha3"
	"pgregory.net/rapid"
)

// testVersion is the packet version the tests use.
const testVersion = 1

// seeded returns a deterministic byte stream for the given label.
func seeded(label string) io.Reader {
	h := sha3.NewShake256()
	h.Write([]byte(label))

	return h
}

// testRoute is a route together with the private keys of its hops.
type testRoute struct {
	hops []Hop
	keys []kem.PrivateKey
}

// newTestRoute generates one key pair per payload and pairs them up.
func newTestRoute(t require.TestingT, scheme kem.Scheme, rng io.Reader,
	payloads [][]byte) testRoute {

	var r testRoute
	for _, payload := range payloads {
		sk, err := kem.GenerateKey(scheme, rng)
		require.NoError(t, err)

		r.keys = append(r.keys, sk)
		r.hops = append(r.hops, Hop{
			PublicKey: sk.Public(), Payload: payload,
		})
	}

	return r
}

// payloadsOf returns n distinct payloads of the given length.
func payloadsOf(n, size int) [][]byte {
	payloads := make([][]byte, n)
	for i := range payloads {
		payloads[i] = bytes.Repeat([]byte{byte(i + 1)}, size)
	}

	return payloads
}

// walk sends pkt down the route, serializing it between hops as the wire
// would, and checks that every hop sees its own payload and that only the
// last hop is told it is final. It returns the per-hop results.
func walk(t require.TestingT, params Params, route testRoute, pkt *Packet,
	assocData []byte) []*Processed {

	var results []*Processed
	for i, sk := range route.keys {
		require.NotNil(t, pkt, "route ended before hop %d", i)

		wire := pkt.Encode()
		require.Len(t, wire, params.PacketSize())
		decoded, err := DecodePacket(params, wire)
		require.NoError(t, err)

		result, err := Process(params, sk, decoded, assocData)
		require.NoError(t, err, "hop %d", i)
		require.True(
			t, bytes.Equal(route.hops[i].Payload, result.Payload),
			"hop %d payload", i,
		)

		results = append(results, result)
		pkt = result.Next
	}
	require.Nil(t, pkt, "final hop was told to forward")

	return results
}

// TestPacketSizesMatchPost checks the packet geometry against the size table
// in "Post Quantum Lightning: Layer by Layer": with 132 bytes per hop, an
// N-hop packet is N*(C+132)+33 bytes for a ciphertext of C bytes.
func TestPacketSizesMatchPost(t *testing.T) {
	t.Parallel()

	table := map[int][3]int{
		4:  {3633, 4913, 6833},
		6:  {5433, 7353, 10233},
		8:  {7233, 9793, 13633},
		10: {9033, 12233, 17033},
		15: {13533, 18333, 25533},
		20: {18033, 24433, 34033},
	}
	schemes := []kem.Scheme{kem.MLKEM512, kem.MLKEM768, kem.MLKEM1024}

	for maxHops, sizes := range table {
		for i, scheme := range schemes {
			params, err := NewParams(testVersion, scheme, maxHops)
			require.NoError(t, err)
			require.Equal(
				t, sizes[i], params.PacketSize(),
				"%s, %d hops", scheme.Name(), maxHops,
			)
		}
	}
}

// TestEndToEnd builds a packet under every scheme for several route lengths,
// including the longest the parameters allow, and walks it hop by hop.
func TestEndToEnd(t *testing.T) {
	t.Parallel()

	assocData := []byte("payment hash")

	for _, scheme := range kem.All() {
		// Twenty hops, or as many as fit in one message for a scheme
		// whose ciphertexts are too large for twenty.
		maxHops := min(20, MaxHops(
			scheme.CiphertextSize(), DefaultFrameSize, MaxPacketSize,
		))
		require.GreaterOrEqual(t, maxHops, 5, scheme.Name())

		params, err := NewParams(testVersion, scheme, maxHops)
		require.NoError(t, err)

		for _, numHops := range []int{1, 2, 5, maxHops} {
			name := fmt.Sprintf("%s/%d", scheme.Name(), numHops)
			t.Run(name, func(t *testing.T) {
				t.Parallel()

				// A 99-byte payload makes each frame exactly
				// DefaultFrameSize, so the longest route fills
				// the routing info to the byte.
				rng := seeded(name)
				route := newTestRoute(
					t, scheme, rng,
					payloadsOf(numHops, 99),
				)

				pkt, secrets, err := NewPacket(
					params, rng, route.hops, assocData,
				)
				require.NoError(t, err)
				require.Len(t, secrets, numHops)

				results := walk(
					t, params, route, pkt, assocData,
				)
				for i, result := range results {
					require.Equal(
						t, secrets[i],
						result.SharedSecret,
					)
				}
			})
		}
	}
}

// TestRouteMustFit checks the boundary of the routing-info budget: a route
// that fills it exactly is accepted, and one byte more is refused.
func TestRouteMustFit(t *testing.T) {
	t.Parallel()

	params, err := NewParams(testVersion, kem.MLKEM768, 4)
	require.NoError(t, err)

	rng := seeded("fit")
	route := newTestRoute(t, kem.MLKEM768, rng, payloadsOf(4, 99))

	pkt, _, err := NewPacket(params, rng, route.hops, nil)
	require.NoError(t, err)
	walk(t, params, route, pkt, nil)

	route.hops[2].Payload = append(route.hops[2].Payload, 0)
	_, _, err = NewPacket(params, rng, route.hops, nil)
	require.ErrorIs(t, err, ErrRoute)

	_, _, err = NewPacket(params, rng, nil, nil)
	require.ErrorIs(t, err, ErrRoute)
}

// TestParamsValidate checks that unusable parameter sets are refused,
// including one whose packet would not fit in a Lightning message.
func TestParamsValidate(t *testing.T) {
	t.Parallel()

	_, err := NewParams(testVersion, kem.MLKEM1024, 39)
	require.ErrorIs(t, err, ErrParams)

	require.ErrorIs(t, Params{}.Validate(), ErrParams)
	require.ErrorIs(
		t, Params{KEM: kem.MLKEM768, RoutingInfoSize: 40}.Validate(),
		ErrParams,
	)
	require.NoError(
		t, Params{KEM: kem.MLKEM768, RoutingInfoSize: 41}.Validate(),
	)

	// A routing info size this large makes the packet size sum wrap
	// negative in int arithmetic, so the comparison with MaxPacketSize
	// cannot be the only bound on it.
	for _, size := range []int{
		MaxPacketSize + 1, math.MaxInt64 - 40, math.MaxInt64,
	} {
		require.ErrorIs(
			t, Params{
				KEM: kem.MLKEM768, RoutingInfoSize: size,
			}.Validate(), ErrParams,
		)
	}
}

// TestTamperingIsDetected flips single bits across a packet, both as the
// first hop receives it and as a later hop does, and checks that every
// modification is rejected before any routing data is released.
func TestTamperingIsDetected(t *testing.T) {
	t.Parallel()

	for _, scheme := range []kem.Scheme{
		kem.MLKEM768, kem.Secp384k1MLKEM768, kem.P521MLKEM768,
	} {
		params, err := NewParams(testVersion, scheme, 4)
		require.NoError(t, err)

		rng := seeded("tamper/" + scheme.Name())
		route := newTestRoute(t, scheme, rng, payloadsOf(3, 40))
		assocData := []byte("assoc")

		pkt, _, err := NewPacket(params, rng, route.hops, assocData)
		require.NoError(t, err)
		second := walk(t, params, route, pkt, assocData)[0].Next

		for hop, pkt := range []*Packet{pkt, second} {
			wire := pkt.Encode()

			// A stride of 13 lands in the version byte, both
			// halves of a hybrid ciphertext, the routing info and
			// the HMAC. The last byte is added by hand.
			offsets := []int{len(wire) - 1}
			for i := 0; i < len(wire); i += 13 {
				offsets = append(offsets, i)
			}
			for _, i := range offsets {
				mauled := bytes.Clone(wire)
				mauled[i] ^= 0x40

				decoded, err := DecodePacket(params, mauled)
				if i == 0 {
					require.ErrorIs(t, err, ErrVersion)
					continue
				}
				require.NoError(t, err)

				_, err = Process(
					params, route.keys[hop], decoded,
					assocData,
				)
				require.ErrorIs(t, err, ErrHMAC, "byte %d", i)
			}

			// The right packet with the wrong context.
			_, err = Process(
				params, route.keys[hop], pkt, []byte("other"),
			)
			require.ErrorIs(t, err, ErrHMAC)

			// The right packet at the wrong hop.
			_, err = Process(
				params, route.keys[2], pkt, assocData,
			)
			require.ErrorIs(t, err, ErrHMAC)

			// The right packet relabelled as another version, at a
			// hop that speaks that version with the same key.
			other := params
			other.Version++
			relabelled := *pkt
			relabelled.Version = other.Version
			_, err = Process(
				other, route.keys[hop], &relabelled, assocData,
			)
			require.ErrorIs(t, err, ErrHMAC)

			// A private key from another scheme is a caller error,
			// not a forgery.
			wrongKey, err := kem.GenerateKey(kem.MLKEM512, rng)
			require.NoError(t, err)
			_, err = Process(params, wrongKey, pkt, assocData)
			require.ErrorIs(t, err, kem.ErrKeyType)
		}

		_, err = DecodePacket(params, pkt.Encode()[1:])
		require.ErrorIs(t, err, ErrPacketSize)

		// Process is exported and takes a Packet a caller may have
		// built by hand, so it repeats the checks DecodePacket makes.
		wrongVersion := *pkt
		wrongVersion.Version++
		_, err = Process(params, route.keys[0], &wrongVersion, assocData)
		require.ErrorIs(t, err, ErrVersion)

		short := *pkt
		short.RoutingInfo = pkt.RoutingInfo[:len(pkt.RoutingInfo)-1]
		_, err = Process(params, route.keys[0], &short, assocData)
		require.ErrorIs(t, err, ErrPacketSize)

		long := *pkt
		long.Ciphertext = append(bytes.Clone(pkt.Ciphertext), 0)
		_, err = Process(params, route.keys[0], &long, assocData)
		require.ErrorIs(t, err, ErrPacketSize)
	}
}

// TestForwardedPacketsShareNothing checks that the packet a hop forwards has
// no field in common with the one it received. A passive observer on both
// links then has nothing to match them by.
func TestForwardedPacketsShareNothing(t *testing.T) {
	t.Parallel()

	params, err := NewParams(testVersion, kem.MLKEM768, 6)
	require.NoError(t, err)

	rng := seeded("unlinkable")
	route := newTestRoute(t, kem.MLKEM768, rng, payloadsOf(6, 60))
	pkt, _, err := NewPacket(params, rng, route.hops, nil)
	require.NoError(t, err)

	for _, result := range walk(t, params, route, pkt, nil) {
		if result.Next == nil {
			break
		}

		require.NotEqual(t, pkt.Ciphertext, result.Next.Ciphertext)
		require.NotEqual(t, pkt.HMAC, result.Next.HMAC)

		// No 16-byte window of the old routing info survives at the
		// same offset or at the shifted one.
		shift := frameSize(60, params.KEM.CiphertextSize(), false)
		old, next := pkt.RoutingInfo, result.Next.RoutingInfo
		for i := 0; i+16 <= len(old); i += 16 {
			require.NotEqual(t, old[i:i+16], next[i:i+16])
			if i >= shift {
				require.NotEqual(
					t, old[i:i+16],
					next[i-shift:i-shift+16],
				)
			}
		}

		pkt = result.Next
	}
}

// TestRouterRejectsReplay checks that a Router processes a packet once.
func TestRouterRejectsReplay(t *testing.T) {
	t.Parallel()

	params, err := NewParams(testVersion, kem.MLKEM768, 4)
	require.NoError(t, err)

	rng := seeded("replay")
	route := newTestRoute(t, kem.MLKEM768, rng, payloadsOf(2, 10))
	router := NewRouter(params, route.keys[0], NewMemoryReplayLog())

	first, _, err := NewPacket(params, rng, route.hops, nil)
	require.NoError(t, err)
	second, _, err := NewPacket(params, rng, route.hops, nil)
	require.NoError(t, err)

	_, err = router.Process(first, nil)
	require.NoError(t, err)
	_, err = router.Process(first, nil)
	require.ErrorIs(t, err, ErrReplay)

	// A different packet over the same route is not a replay.
	_, err = router.Process(second, nil)
	require.NoError(t, err)

	// A packet that fails authentication leaves no trace in the log.
	third, _, err := NewPacket(params, rng, route.hops, nil)
	require.NoError(t, err)
	_, err = router.Process(third, []byte("wrong"))
	require.ErrorIs(t, err, ErrHMAC)
	_, err = router.Process(third, nil)
	require.NoError(t, err)

	// Nor does a packet that authenticates and then fails to parse.
	counting := &countingLog{}
	router = NewRouter(params, route.keys[0], counting)
	malformed := forge(t, params, route.keys[0], []byte{0xff})
	_, err = router.Process(malformed, nil)
	require.ErrorIs(t, err, ErrFrame)
	require.Zero(t, counting.records)
}

// countingLog is a ReplayLog that accepts everything and counts the calls.
type countingLog struct {
	records int
}

// Record counts the call and reports the tag as new.
func (c *countingLog) Record(ReplayTag) bool {
	c.records++

	return true
}

// forge builds a packet for sk whose decrypted routing info starts with the
// given bytes. It stands in for a sender that authenticates garbage.
func forge(t *testing.T, params Params, sk kem.PrivateKey,
	plaintext []byte) *Packet {

	ct, ss, err := kem.Encapsulate(
		params.KEM, seeded("forge"), sk.Public(),
	)
	require.NoError(t, err)

	info := make([]byte, params.RoutingInfoSize)
	copy(info, plaintext)
	xorBytes(info, keystream(deriveKey(labelRho, &ss), len(info)))

	return &Packet{
		Version:     params.Version,
		Ciphertext:  ct,
		RoutingInfo: info,
		HMAC:        packetHMAC(&ss, params.Version, ct, info, nil),
	}
}

// TestMalformedFrames checks that a frame which authenticates but does not
// parse is rejected without reading out of bounds.
func TestMalformedFrames(t *testing.T) {
	t.Parallel()

	// Four hops make the routing info large enough that every length used
	// below takes the three-byte BigSize form.
	params, err := NewParams(testVersion, kem.MLKEM768, 4)
	require.NoError(t, err)
	sk, err := kem.GenerateKey(kem.MLKEM768, seeded("frames"))
	require.NoError(t, err)

	riSize := params.RoutingInfoSize
	nonFinal := func(payloadLen int) []byte {
		// A frame whose HMAC field is nonzero claims a next hop.
		frame := appendBigSize(nil, uint64(payloadLen))
		frame = append(frame, make([]byte, payloadLen)...)

		return append(frame, bytes.Repeat([]byte{1}, HMACSize)...)
	}

	cases := map[string][]byte{
		"non-canonical length":   {0xfd, 0x00, 0x01},
		"length past the end":    appendBigSize(nil, uint64(riSize)),
		"length of 2^64-1":       bytes.Repeat([]byte{0xff}, 9),
		"payload leaves no hmac": appendBigSize(nil, uint64(riSize-34)),
		"ciphertext past the end": nonFinal(
			riSize - 3 - HMACSize - params.KEM.CiphertextSize() + 1,
		),
	}
	for name, plaintext := range cases {
		_, err := Process(params, sk, forge(t, params, sk, plaintext), nil)
		require.ErrorIs(t, err, ErrFrame, name)
	}

	// The largest frames that do fit are accepted: a final frame that
	// fills the routing info, and a forwarding frame that leaves nothing
	// behind it.
	final := appendBigSize(nil, uint64(riSize-3-HMACSize))
	result, err := Process(params, sk, forge(t, params, sk, final), nil)
	require.NoError(t, err)
	require.Nil(t, result.Next)
	require.Len(t, result.Payload, riSize-3-HMACSize)

	forward := nonFinal(riSize - 3 - HMACSize - params.KEM.CiphertextSize())
	result, err = Process(params, sk, forge(t, params, sk, forward), nil)
	require.NoError(t, err)
	require.NotNil(t, result.Next)
}

// TestRandomRoutes is a property test: any route whose frames fit is
// delivered intact, whatever the hop count and payload lengths, including
// empty payloads and payloads long enough to need a three-byte length.
func TestRandomRoutes(t *testing.T) {
	t.Parallel()

	schemes := []kem.Scheme{
		kem.MLKEM512, kem.DHKEMSecp256k1, kem.Secp256k1MLKEM768,
	}

	rapid.Check(t, func(t *rapid.T) {
		scheme := rapid.SampledFrom(schemes).Draw(t, "scheme")
		maxHops := rapid.IntRange(1, 12).Draw(t, "maxHops")
		params, err := NewParams(testVersion, scheme, maxHops)
		require.NoError(t, err)

		// Draw payloads until the next frame would not fit.
		var (
			payloads [][]byte
			used     int
			ctSize   = scheme.CiphertextSize()
		)
		numHops := rapid.IntRange(1, maxHops).Draw(t, "numHops")
		for i := 0; i < numHops; i++ {
			size := rapid.IntRange(0, 400).Draw(t, "payloadLen")

			// Every hop but the last one drawn carries a
			// ciphertext, and so does this one if another follows.
			need := used + frameSize(size, ctSize, true)
			if len(payloads) > 0 {
				need += ctSize
			}
			if need > params.RoutingInfoSize {
				break
			}
			used = need

			payloads = append(payloads, rapid.SliceOfN(
				rapid.Byte(), size, size,
			).Draw(t, "payload"))
		}
		if len(payloads) == 0 {
			t.Skip("no payload fits")
		}

		seed := rapid.String().Draw(t, "seed")
		assocData := rapid.SliceOfN(rapid.Byte(), 0, 64).Draw(
			t, "assocData",
		)

		rng := seeded(seed)
		route := newTestRoute(t, scheme, rng, payloads)
		pkt, _, err := NewPacket(params, rng, route.hops, assocData)
		require.NoError(t, err)

		walk(t, params, route, pkt, assocData)
	})
}

// FuzzProcess feeds arbitrary bytes to the decoder and processor. Nothing an
// unauthenticated peer sends may cause a panic or be accepted.
func FuzzProcess(f *testing.F) {
	params, err := NewParams(testVersion, kem.Secp256k1MLKEM768, 3)
	require.NoError(f, err)

	rng := seeded("fuzz")
	route := newTestRoute(f, params.KEM, rng, payloadsOf(2, 20))
	pkt, _, err := NewPacket(params, rng, route.hops, nil)
	require.NoError(f, err)
	valid := pkt.Encode()

	f.Add(valid)
	f.Add(make([]byte, params.PacketSize()))
	f.Add([]byte{testVersion})

	f.Fuzz(func(t *testing.T, data []byte) {
		decoded, err := DecodePacket(params, data)
		if err != nil {
			return
		}

		_, err = Process(params, route.keys[0], decoded, nil)
		if bytes.Equal(data, valid) {
			require.NoError(t, err)
			return
		}
		require.ErrorIs(t, err, ErrHMAC)
	})
}

// FuzzFrame feeds arbitrary bytes to the frame parser as the plaintext of a
// packet that authenticates, which is what a malicious sender can do. The
// parser must either accept the frame or report ErrFrame, never panic. The
// routing info is the smallest Validate allows, where an arithmetic slip in
// the bounds checks would show.
func FuzzFrame(f *testing.F) {
	scheme := kem.DHKEMSecp256k1
	sk, err := kem.GenerateKey(scheme, seeded("fuzz frame"))
	require.NoError(f, err)

	f.Add([]byte{0x00}, uint8(0))
	f.Add([]byte{0xfd, 0x01, 0x00}, uint8(0))
	f.Add(bytes.Repeat([]byte{0xff}, 9), uint8(3))
	f.Add([]byte{0xc8, 1, 2, 3}, uint8(40))

	f.Fuzz(func(t *testing.T, plaintext []byte, extra uint8) {
		params := Params{
			Version:         testVersion,
			KEM:             scheme,
			RoutingInfoSize: 9 + HMACSize + int(extra),
		}
		if len(plaintext) > params.RoutingInfoSize {
			plaintext = plaintext[:params.RoutingInfoSize]
		}

		ct, ss, err := kem.Encapsulate(
			scheme, seeded("fuzz frame ct"), sk.Public(),
		)
		require.NoError(t, err)
		info := make([]byte, params.RoutingInfoSize)
		copy(info, plaintext)
		xorBytes(info, keystream(deriveKey(labelRho, &ss), len(info)))

		result, err := Process(params, sk, &Packet{
			Version:     params.Version,
			Ciphertext:  ct,
			RoutingInfo: info,
			HMAC: packetHMAC(
				&ss, params.Version, ct, info, nil,
			),
		}, nil)
		if err != nil {
			require.ErrorIs(t, err, ErrFrame)
			return
		}
		require.LessOrEqual(
			t, len(result.Payload), params.RoutingInfoSize,
		)
	})
}

// TestSmallRoutingInfo checks the frame bounds at the smallest routing info
// Validate allows, with a length prefix of every size, and that Process
// refuses parameters below that floor.
func TestSmallRoutingInfo(t *testing.T) {
	t.Parallel()

	sk, err := kem.GenerateKey(kem.MLKEM768, seeded("small"))
	require.NoError(t, err)
	params := Params{
		Version: testVersion, KEM: kem.MLKEM768,
		RoutingInfoSize: 9 + HMACSize,
	}

	for name, plaintext := range map[string][]byte{
		"one-byte length too long": {0xc8},
		"three-byte length":        {0xfd, 0x01, 0x00},
		"nine-byte length":         {0xff, 0x80, 0, 0, 0, 0, 0, 0, 0},
	} {
		_, err := Process(
			params, sk, forge(t, params, sk, plaintext), nil,
		)
		require.ErrorIs(t, err, ErrFrame, name)
	}

	params.RoutingInfoSize--
	_, err = Process(params, sk, &Packet{}, nil)
	require.ErrorIs(t, err, ErrParams)
}

// TestPaddingIsRandom checks that the routing info a short route leaves
// unused reaches the final hop as bytes drawn from the sender's random
// source, not as a constant. A constant would tell the final hop how much of
// the routing info the route used, and so bound its length.
func TestPaddingIsRandom(t *testing.T) {
	t.Parallel()

	params, err := NewParams(testVersion, kem.MLKEM768, 4)
	require.NoError(t, err)
	sk, err := kem.GenerateKey(kem.MLKEM768, seeded("padding key"))
	require.NoError(t, err)
	hops := []Hop{{PublicKey: sk.Public(), Payload: []byte("final")}}

	// What the final hop sees after decrypting: its frame, then padding.
	decrypted := func(seed string) []byte {
		pkt, secrets, err := NewPacket(params, seeded(seed), hops, nil)
		require.NoError(t, err)

		info := bytes.Clone(pkt.RoutingInfo)
		xorBytes(info, keystream(
			deriveKey(labelRho, &secrets[0]), len(info),
		))

		return info[frameSize(len(hops[0].Payload), 0, true):]
	}

	a, b := decrypted("padding a"), decrypted("padding b")
	require.NotEqual(t, a, b)
	require.NotEqual(t, make([]byte, len(a)), a)
	require.NotEqual(t, make([]byte, len(b)), b)
}
