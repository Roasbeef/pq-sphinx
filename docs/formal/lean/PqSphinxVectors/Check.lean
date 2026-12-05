import PqSphinxVectors.Data

/-!
# The model against the Go test vectors

Each route in `testdata/vectors.json` is run through the model with the real
keystreams and the real BigSize codec. The checks are `#guard`s, so `lake build`
fails if any of them does not hold.

Two inputs are not computed from first principles, and the checks are only as
strong as that allows:

* The MAC. The model treats it as opaque, so each hop's MAC is instantiated as
  the constant HMAC recorded in that hop's packet. The checks therefore say
  nothing about what the HMAC covers; they say the bytes around it line up.
* The padding. The Go code draws it from a seeded SHAKE-256 stream that the
  model does not reproduce. It is recovered from the final hop's packet: the
  bytes after the final frame, decrypted under the final hop's stream. That
  makes the padding region of the final hop's routing info agree by
  construction. Everything else is computed: the final frame, the filler, and
  every byte of every earlier hop's routing info.

Two more limits follow from the data. Each built packet's own `ct` and `hmac`
fields come from the recorded hop, so in `wrapMatches` and `everyHopMatches`
they agree by construction; what is tested there is each routing info, with
the next ciphertext and next HMAC inside its frames. And every payload in the
vectors is under 253 bytes, so only the one-byte BigSize form is exercised
against the Go; the longer forms are covered by `bigSize_lawful` alone. The
single-hop route has an empty filler, so `fillerMatches` is trivial for it.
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
so a model that read further than the Go code would fail the checks. -/
def streamOf (b : Bytes) : Keystream :=
  let a := b.toArray
  fun j => a.getD j 0

/-- The geometry of a route: its sizes, a 32-byte HMAC, and BigSize. -/
def geom (v : Route) : Geometry := ⟨v.R, v.C, 32, bigSize⟩

/-- The model's view of a recorded hop. -/
def hopOf (h : HopData) : Hop :=
  { payload := unhex h.payload, ct := unhex h.ct, ks := streamOf (unhex h.ks),
    mac := fun _ _ => unhex h.hmac }

/-- The packet a recorded hop receives. -/
def packetOf (h : HopData) : Packet := ⟨unhex h.ct, unhex h.ri, unhex h.hmac⟩

/-- The padding, recovered from the final hop's routing info. -/
def padOf (v : Route) : Bytes :=
  match v.hops.getLast? with
  | none => []
  | some last =>
    let h := hopOf last
    let f := frameLen (geom v) h true
    let ri := unhex last.ri
    (List.range v.R).map fun j =>
      if f + j < v.R then ri.getD (f + j) 0 ^^^ h.ks (f + j) else 0

/-- The packet the wrap builds for each hop of a route. -/
def packetsFrom (g : Geometry) (φ pad : Bytes) : List Hop → List Packet
  | [] => []
  | h :: rest => wrapAux g φ pad h rest :: packetsFrom g φ pad rest

/-- The model's wrap reproduces the first hop's packet. -/
def wrapMatches (v : Route) : Bool :=
  wrap (geom v) (padOf v) (v.hops.map hopOf) = (v.hops.head?.map packetOf)

/-- The wrap reproduces the packet every hop receives. -/
def everyHopMatches (v : Route) : Bool :=
  let hs := v.hops.map hopOf
  packetsFrom (geom v) (filler (geom v) hs.dropLast) (padOf v) hs =
    v.hops.map packetOf

/-- The model's filler is the tail of the final hop's recorded routing info. -/
def fillerMatches (v : Route) : Bool :=
  let φ := filler (geom v) (v.hops.map hopOf).dropLast
  match v.hops.getLast? with
  | none => false
  | some last => (unhex last.ri).drop (v.R - φ.length) = φ

/-- Peeling each recorded packet gives the recorded payload and the next
recorded packet, or the payload alone at the final hop. -/
def peelMatches (v : Route) : Bool :=
  let rec go : List HopData → Bool
    | [] => true
    | [h] => peel (geom v) (hopOf h).ks (hopOf h).mac (packetOf h) =
        some (.final (unhex h.payload))
    | h :: h' :: rest =>
      peel (geom v) (hopOf h).ks (hopOf h).mac (packetOf h) =
          some (.forward (unhex h.payload) (packetOf h')) && go (h' :: rest)
  go v.hops

/-- Delivering the recorded first packet along the route yields every
payload. -/
def deliverMatches (v : Route) : Bool :=
  match v.hops.head? with
  | none => false
  | some h0 =>
    deliver (geom v) (packetOf h0) (v.hops.map hopOf) =
      some (v.hops.map fun h => unhex h.payload)

#guard all.length = 3
#guard all.all wrapMatches
#guard all.all everyHopMatches
#guard all.all fillerMatches
#guard all.all peelMatches
#guard all.all deliverMatches

end PqSphinx.Vectors
