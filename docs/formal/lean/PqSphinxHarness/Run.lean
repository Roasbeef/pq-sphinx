import PqSphinxHarness.Types
import PqSphinxHarness.Sha256

/-!
# Running the model on what the Go code did

`PqSphinxVectors/Data.lean`, written by `gen/main.go`, records what the Go code
did on four kinds of input: the routes of `testdata/vectors.json`, a corpus of
further routes built by `NewPacket` and walked by `Process`, single packets
handed to `Process` with the verdict it gave, and routes `NewPacket` refused.
This file defines the comparisons: it runs the model on the same inputs with
the real keystreams, the BigSize codec and HMAC-SHA256, and says whether the
outputs agree. `PqSphinxVectors/Check.lean` applies them in `#guard`s.

It is a library of its own, precompiled, so that the comparisons run as native
code; interpreted, the check took minutes rather than seconds.

Each hop's MAC is computed here, not read: `muKey` derives the `mu` key
from the hop's shared secret and `macUnder` takes HMAC-SHA256 over the version
byte, the ciphertext, the routing info and the associated data, as
`packetHMAC` in `crypto.go` does. So every comparison of a packet also compares its HMAC, and a
model that fed the MAC different bytes from the ones Go covers would fail.

The padding is the `R` bytes `NewPacket` drew from its random source, which the
generator captures. So the final hop's routing info is computed in full,
padding region included.

What is still supplied rather than computed: each hop's keystream (ChaCha20
bytes the generator derives from the shared secret), the shared secret itself
(the output of decapsulation, which the model does not include), each hop's
KEM ciphertext, and the version check, which `Process` makes before anything
the model covers and which `classify` below states directly.
-/

namespace PqSphinx.Vectors

/-- The value of one hex digit. -/
def hexVal (c : Char) : Nat :=
  if c.isDigit then c.toNat - '0'.toNat else c.toNat - 'a'.toNat + 10

/-- Decodes a lowercase hex string. -/
def unhex (s : String) : Bytes :=
  go s.toList
where
  /-- Decodes pairs of digits. -/
  go : List Char → Bytes
    | a :: b :: t => (hexVal a * 16 + hexVal b).toUInt8 :: go t
    | _ => []

/-- A keystream read from recorded bytes; positions past the end read as zero,
so a model that read further than the Go code would fail the checks.

Callers pass the array as an argument, `arrayStream (unhex s).toArray`, so it
is built once when the closure is made. A definition that returned the closure
from a byte list would be eta-expanded by the compiler, and the conversion
would then run again on every stream byte read. -/
def arrayStream (a : Array UInt8) : Keystream :=
  fun j => a.getD j 0

/-- A byte string as a `ByteArray`. -/
def toBA (l : Bytes) : ByteArray := ⟨l.toArray⟩

/-- `packetHMAC` in `crypto.go` under a given `mu` key: HMAC-SHA256 over the
version byte, the ciphertext, the routing info and the associated data. The
`mu` key is itself HMAC-SHA256 keyed by the label `mu` over the secret. -/
def macUnder (key : ByteArray) (version : Nat) (ad : Bytes) (ct ri : Bytes) : Bytes :=
  (Sha256.hmac key (toBA ([version.toUInt8] ++ ct ++ ri ++ ad))).toList

/-- The `mu` key of a shared secret: HMAC-SHA256 keyed by the label over the
secret, as `deriveKey` in `crypto.go` computes it. -/
def muKey (ss : Bytes) : ByteArray := Sha256.hmac "mu".toUTF8 (toBA ss)

/-- The geometry of a route: its sizes, a 32-byte HMAC, and BigSize. -/
def geom (v : Route) : Geometry := ⟨v.R, v.C, 32, bigSize⟩

/-- The model's view of a recorded hop. -/
def hopOf (v : Route) (h : HopData) : Hop :=
  { payload := unhex h.payload, ct := unhex h.ct, ks := arrayStream (unhex h.ks).toArray,
    mac := macUnder (muKey (unhex h.ss)) v.version (unhex v.ad) }

/-- The packet a recorded hop receives. -/
def packetOf (h : HopData) : Packet := ⟨unhex h.ct, unhex h.ri, unhex h.hmac⟩

/-- The packet the wrap builds for each hop of a route. -/
def packetsFrom (g : Geometry) (φ pad : Bytes) : List Hop → List Packet
  | [] => []
  | h :: rest => wrapAux g φ pad h rest :: packetsFrom g φ pad rest

/-- The model's wrap reproduces the first hop's packet. -/
def wrapMatches (v : Route) : Bool :=
  wrap (geom v) (unhex v.pad) (v.hops.map (hopOf v)) = (v.hops.head?.map packetOf)

/-- The wrap reproduces the packet every hop receives. -/
def everyHopMatches (v : Route) : Bool :=
  let hs := v.hops.map (hopOf v)
  packetsFrom (geom v) (filler (geom v) hs.dropLast) (unhex v.pad) hs =
    v.hops.map packetOf

/-- The model's filler is the tail of the final hop's recorded routing info. -/
def fillerMatches (v : Route) : Bool :=
  let φ := filler (geom v) (v.hops.map (hopOf v)).dropLast
  match v.hops.getLast? with
  | none => false
  | some last => (unhex last.ri).drop (v.R - φ.length) = φ

/-- Peeling each recorded packet gives the recorded payload and the next
recorded packet, or the payload alone at the final hop. -/
def peelMatches (v : Route) : Bool :=
  let rec go : List HopData → Bool
    | [] => true
    | [h] => peel (geom v) (hopOf v h).ks (hopOf v h).mac (packetOf h) =
        some (.final (unhex h.payload))
    | h :: h' :: rest =>
      peel (geom v) (hopOf v h).ks (hopOf v h).mac (packetOf h) =
          some (.forward (unhex h.payload) (packetOf h')) && go (h' :: rest)
  go v.hops

/-- Delivering the recorded first packet along the route yields every
payload. -/
def deliverMatches (v : Route) : Bool :=
  match v.hops.head? with
  | none => false
  | some h0 =>
    deliver (geom v) (packetOf h0) (v.hops.map (hopOf v)) =
      some (v.hops.map fun h => unhex h.payload)

/-- The routing info a route's frames use, by the model's `routeLen`. -/
def used (v : Route) : Nat := routeLen (geom v) (v.hops.map (hopOf v))

/-- Every check on a route. -/
def routeMatches (v : Route) : Bool :=
  wrapMatches v && everyHopMatches v && fillerMatches v && peelMatches v &&
    deliverMatches v

/-- The geometry of a case. -/
def caseGeom (c : PeelCase) : Geometry := ⟨c.R, c.C, 32, bigSize⟩

/-- The case's packet. -/
def casePacket (c : PeelCase) : Packet := ⟨unhex c.ct, unhex c.ri, unhex c.hmac⟩

/-- The case's MAC. -/
def caseMac (c : PeelCase) : Bytes → Bytes → Bytes :=
  macUnder (muKey (unhex c.ss)) c.pktVersion (unhex c.ad)

/-- The model's peel on the case. -/
def casePeel (c : PeelCase) : Option Peeled :=
  peel (caseGeom c) (arrayStream (unhex c.ks).toArray) (caseMac c) (casePacket c)

/-- The verdict the model gives, named as the Go error classes are. The
version check is `Process`'s first test and is not in `peel`, so it is stated
here. A rejection by `peel` is attributed to the first of its tests that
fails: the sizes, then the MAC, and otherwise the frame. -/
def classify (c : PeelCase) : String :=
  if c.pktVersion ≠ c.version then "ErrVersion" else
  match casePeel c with
  | some (.final _) => "final"
  | some (.forward _ _) => "forward"
  | none =>
    let p := casePacket c
    if p.ct.length ≠ c.C ∨ p.ri.length ≠ c.R then "ErrPacketSize"
    else if caseMac c p.ct p.ri ≠ p.hmac then "ErrHMAC"
    else "ErrFrame"

/-- Whether `Process` accepted the case. -/
def accepted (c : PeelCase) : Bool := c.verdict = "final" || c.verdict = "forward"

/-- The model agrees with `Process`: the same verdict, `peel` succeeds exactly
when `Process` did (so a packet with a wrong version byte is also rejected by
the MAC, which covers it), and on success the same payload and next packet. -/
def caseMatches (c : PeelCase) : Bool :=
  classify c = c.verdict && (casePeel c).isSome = accepted c &&
    match casePeel c with
    | some (.final pl) => pl = unhex c.payload
    | some (.forward pl nx) =>
      pl = unhex c.payload && nx = ⟨unhex c.nextCt, unhex c.nextRi, unhex c.nextHmac⟩
    | none => true

/-- The model's wrap on a refused route's lengths. -/
def refusedWrap (r : RefusedRoute) : Option Packet :=
  wrap ⟨r.R, r.C, 32, bigSize⟩ (zeros r.R)
    (r.lens.map fun l => { payload := zeros l, ct := [], ks := fun _ => 0,
                           mac := fun _ _ => [] })

end PqSphinx.Vectors
