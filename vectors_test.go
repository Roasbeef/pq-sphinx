package pqsphinx

import (
	"encoding/hex"
	"encoding/json"
	"flag"
	"os"
	"testing"

	"github.com/roasbeef/pq-sphinx/kem"
	"github.com/stretchr/testify/require"
)

// update rewrites the test vector file from the current implementation.
var update = flag.Bool("update", false, "rewrite testdata/vectors.json")

// vectorsPath is where the test vectors live.
const vectorsPath = "testdata/vectors.json"

// vectorHop is one hop of a test vector.
type vectorHop struct {
	// KeySeed is the seed the hop's key pair is derived from.
	KeySeed string `json:"key_seed"`

	// PublicKey is the hop's encoded KEM public key.
	PublicKey string `json:"public_key"`

	// Payload is the data the sender addresses to the hop.
	Payload string `json:"payload"`

	// SharedSecret is the secret the hop shares with the sender.
	SharedSecret string `json:"shared_secret"`

	// ReplayTag is the tag the hop records for the packet.
	ReplayTag string `json:"replay_tag"`

	// Packet is the serialized packet as this hop receives it.
	Packet string `json:"packet"`
}

// vector is one complete route: its parameters, its randomness, and the
// packet at every hop.
type vector struct {
	// Name describes the vector.
	Name string `json:"name"`

	// KEM is the scheme name, as kem.ByName accepts it.
	KEM string `json:"kem"`

	// Version is the packet version byte.
	Version byte `json:"version"`

	// MaxHops sizes the routing info at 132 bytes per hop.
	MaxHops int `json:"max_hops"`

	// RoutingInfoSize is the resulting routing-info length.
	RoutingInfoSize int `json:"routing_info_size"`

	// RandomSeed is absorbed by SHAKE-256 to produce all randomness: the
	// key seed of each hop in route order, then the encapsulation seed
	// for each hop in route order, then the routing-info padding.
	RandomSeed string `json:"random_seed"`

	// AssocData is the associated data bound into every HMAC.
	AssocData string `json:"assoc_data"`

	// Hops are the hops in route order.
	Hops []vectorHop `json:"hops"`
}

// vectorSpecs are the inputs the vectors are generated from.
var vectorSpecs = []struct {
	name     string
	scheme   kem.Scheme
	maxHops  int
	payloads [][]byte
}{
	{
		name:    "ML-KEM-768, three of four hops",
		scheme:  kem.MLKEM768,
		maxHops: 4,
		payloads: [][]byte{
			[]byte("first hop"), {}, []byte("final hop payload"),
		},
	},
	{
		name:     "secp384k1 hybrid, single hop",
		scheme:   kem.Secp384k1MLKEM768,
		maxHops:  2,
		payloads: [][]byte{[]byte("only hop")},
	},
	{
		name:     "secp256k1 hybrid, full route",
		scheme:   kem.Secp256k1MLKEM768,
		maxHops:  2,
		payloads: payloadsOf(2, 99),
	},
	{
		name:    "P-521 hybrid, two of three hops",
		scheme:  kem.P521MLKEM768,
		maxHops: 3,
		payloads: [][]byte{
			[]byte("first hop"), []byte("final hop payload"),
		},
	},
}

// buildVector runs one spec through the implementation.
func buildVector(t *testing.T, i int) vector {
	spec := vectorSpecs[i]
	params, err := NewParams(testVersion, spec.scheme, spec.maxHops)
	require.NoError(t, err)

	v := vector{
		Name:            spec.name,
		KEM:             spec.scheme.Name(),
		Version:         params.Version,
		MaxHops:         spec.maxHops,
		RoutingInfoSize: params.RoutingInfoSize,
		RandomSeed:      "pq-sphinx test vector " + spec.name,
		AssocData: hex.EncodeToString(
			[]byte("associated data " + spec.name),
		),
	}
	assocData, _ := hex.DecodeString(v.AssocData)
	rng := seeded(v.RandomSeed)

	var route testRoute
	for _, payload := range spec.payloads {
		seed := make([]byte, spec.scheme.KeySeedSize())
		_, err := rng.Read(seed)
		require.NoError(t, err)
		sk, err := spec.scheme.DeriveKeyPair(seed)
		require.NoError(t, err)

		route.keys = append(route.keys, sk)
		route.hops = append(route.hops, Hop{
			PublicKey: sk.Public(), Payload: payload,
		})
		v.Hops = append(v.Hops, vectorHop{
			KeySeed:   hex.EncodeToString(seed),
			PublicKey: hex.EncodeToString(sk.Public().Bytes()),
			Payload:   hex.EncodeToString(payload),
		})
	}

	pkt, _, err := NewPacket(params, rng, route.hops, assocData)
	require.NoError(t, err)

	for i, result := range walk(t, params, route, pkt, assocData) {
		v.Hops[i].Packet = hex.EncodeToString(pkt.Encode())
		v.Hops[i].SharedSecret = hex.EncodeToString(
			result.SharedSecret[:],
		)
		v.Hops[i].ReplayTag = hex.EncodeToString(result.ReplayTag[:])
		pkt = result.Next
	}

	return v
}

// TestVectors checks the implementation against the committed test vectors,
// in both directions: building each route reproduces the file byte for byte,
// and processing each recorded packet with only the recorded key seed yields
// the recorded payload, secret and next packet.
func TestVectors(t *testing.T) {
	var built []vector
	for i := range vectorSpecs {
		built = append(built, buildVector(t, i))
	}

	if *update {
		data, err := json.MarshalIndent(built, "", "  ")
		require.NoError(t, err)
		require.NoError(t, os.MkdirAll("testdata", 0o755))
		require.NoError(
			t, os.WriteFile(vectorsPath, append(data, '\n'), 0o644),
		)
	}

	data, err := os.ReadFile(vectorsPath)
	require.NoError(t, err)
	var stored []vector
	require.NoError(t, json.Unmarshal(data, &stored))
	require.Equal(t, built, stored, "run go test -run TestVectors -update")

	unhex := func(s string) []byte {
		b, err := hex.DecodeString(s)
		require.NoError(t, err)

		return b
	}

	for _, v := range stored {
		scheme, ok := kem.ByName(v.KEM)
		require.True(t, ok, v.KEM)
		params, err := NewParams(v.Version, scheme, v.MaxHops)
		require.NoError(t, err)
		require.Equal(t, v.RoutingInfoSize, params.RoutingInfoSize)

		for i, hop := range v.Hops {
			sk, err := scheme.DeriveKeyPair(unhex(hop.KeySeed))
			require.NoError(t, err)

			pkt, err := DecodePacket(params, unhex(hop.Packet))
			require.NoError(t, err)
			result, err := Process(
				params, sk, pkt, unhex(v.AssocData),
			)
			require.NoError(t, err)

			require.Equal(
				t, hop.Payload,
				hex.EncodeToString(result.Payload),
			)
			require.Equal(
				t, hop.SharedSecret,
				hex.EncodeToString(result.SharedSecret[:]),
			)
			require.Equal(
				t, hop.ReplayTag,
				hex.EncodeToString(result.ReplayTag[:]),
			)

			if i == len(v.Hops)-1 {
				require.Nil(t, result.Next)
				continue
			}
			require.Equal(
				t, v.Hops[i+1].Packet,
				hex.EncodeToString(result.Next.Encode()),
			)
		}
	}
}
