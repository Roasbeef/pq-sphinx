import PqSphinxVectors.Data
import PqSphinxHarness.Run

/-!
# The model against the Go code

Runs the comparisons of `PqSphinxHarness/Run.lean` on the data `gen/main.go`
wrote into `Data.lean`. Every check is a `#guard`, so `lake build` fails if the
model and the Go code disagree on any route or packet. The counts are stated
here rather than read from the data, so a route or case that goes missing from
the generator's output fails the build too.

The harness is precompiled (see `lakefile.toml`), so the model's functions run
as native code; the whole file checks in a few seconds.
-/

namespace PqSphinx.Vectors

/-! ## The routes -/

#guard vectors.length = 4
#guard corpus.length = 38
#guard (vectors ++ corpus).foldl (fun n v => n + v.hops.length) 0 = 327

#guard vectors.all routeMatches
#guard corpus.all routeMatches

/-! What the corpus covers, stated so that a change to the generator that
drops a kind of route fails here. -/

-- Every hop count from 1 to 20 on the 20-hop DHKEM-secp256k1 parameter set,
-- and the 50 empty payloads that are the most hops its routing info holds.
#guard (List.range 20).all fun n => corpus.any fun v =>
  v.kem = "DHKEM-secp256k1" && v.R = 3267 && v.hops.length = n + 1
#guard corpus.any fun v => v.R = 3267 && v.hops.length = 50 && used v = v.R

-- Routes that fill the routing info exactly, and routes one byte short.
#guard (corpus.filter fun v => used v = v.R).length ≥ 5
#guard (corpus.filter fun v => used v + 1 = v.R).length ≥ 2

-- Payload lengths on each side of the one-byte to three-byte BigSize
-- boundary, at a final hop and at a forwarding hop.
#guard [0, 1, 252, 253, 254].all fun l => corpus.any fun v =>
  (v.hops.getLast?.map fun h => (unhex h.payload).length) = some l
#guard [0, 1, 252, 253, 254].all fun l => corpus.any fun v =>
  v.hops.dropLast.any fun h => (unhex h.payload).length = l

-- The largest payload any route carries, the largest a packet can hold.
#guard corpus.any fun v => v.hops.any fun h => (unhex h.payload).length = 65432

-- Every KEM family: ML-KEM, Kaiburr, a Diffie-Hellman KEM, and a hybrid.
#guard ["ML-KEM-512", "ML-KEM-768", "ML-KEM-1024", "Kaiburr-1792", "DHKEM-secp256k1",
  "DHKEM-secp384k1", "DHKEM-P521", "DHKEM-secp256k1+ML-KEM-768",
  "DHKEM-secp384k1+ML-KEM-1024", "DHKEM-P521+ML-KEM-1024"].all fun k =>
    (vectors ++ corpus).any fun v => v.kem = k

/-! ## Single packets

Each case is one packet at one hop. The model's `peel` runs with the hop's
keystream and with a MAC keyed from the hop's true shared secret over the
packet's own version byte and the associated data the hop was given. Where the
case alters the ciphertext, `Process` decapsulates to some other secret and
fails the HMAC; the model, which has no decapsulation, fails the HMAC because
the ciphertext it covers changed. Both reject; the reasons differ in that one
respect. -/

#guard peelCases.length = 39
#guard (peelCases.filter accepted).length = 9
#guard peelCases.all caseMatches

-- Every rejection class `Process` has for a single packet appears.
#guard ["ErrVersion", "ErrPacketSize", "ErrHMAC", "ErrFrame", "final", "forward"].all
  fun k => peelCases.any fun c => c.verdict = k

/-! ## Routes the builder refuses

`NewPacket` checks that the frames fit before any public-key work, and the
model's `wrap` makes the same check. Only the payload lengths matter to it, so
the hops are given zero payloads of those lengths and no ciphertext. -/

#guard refused.length = 5
#guard refused.all fun r => r.verdict = "ErrRoute" && (refusedWrap r).isNone

end PqSphinx.Vectors
