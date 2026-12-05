import PqSphinx.Bytes
import PqSphinx.LenCodec

/-!
# The packet algebra

A transcription of the byte-level parts of `packet.go` and `process.go`:

* `filler` is `generateFiller`.
* `wrap` and `wrapAux` are the wrap loop of `NewPacket`, including the route
  length check and the final hop's filler splice.
* `peel` is `Process` after decapsulation: the HMAC comparison, the frame
  parse with its bounds checks, the final-hop test on a zero `next_hmac`, and
  the forwarding branch that shifts the routing info and extends it with
  keystream.

What is abstracted, and why the theorems survive it:

* Decapsulation and key derivation. Each hop is given its keystream (the `rho`
  stream) and its MAC directly. The theorems are about how bytes line up once a
  hop holds the right secret, which is what an honest run provides.
* The HMAC. `Hop.mac` is an arbitrary function of the ciphertext and routing
  info; the version byte and associated data are folded into it. The only facts
  used are its output length and, for the final-hop test, that a forwarding
  hop's tag is not all zero.
* The BigSize prefix, through `LenCodec`.
* The version byte, which `Process` checks against a constant before anything
  here runs.
-/

namespace PqSphinx

/-- The fixed sizes of a packet and the length-prefix codec. `R` is
`Params.RoutingInfoSize`, `C` the KEM ciphertext size, and `H` the HMAC size,
which is 32 in the Go code and arbitrary here. -/
structure Geometry where
  /-- Routing info size in bytes. -/
  R : Nat
  /-- KEM ciphertext size in bytes. -/
  C : Nat
  /-- HMAC size in bytes. -/
  H : Nat
  /-- The frame's length prefix. -/
  codec : LenCodec

/-- One hop as the origin node sees it: the payload addressed to it, the KEM
ciphertext that reaches it, and the two per-hop functions its shared secret
determines. -/
structure Hop where
  /-- The data delivered to this hop. -/
  payload : Bytes
  /-- The KEM ciphertext addressed to this hop. -/
  ct : Bytes
  /-- The hop's routing-info keystream. -/
  ks : Keystream
  /-- The hop's packet MAC over a ciphertext and a routing info. -/
  mac : Bytes → Bytes → Bytes

/-- A packet without its version byte. -/
structure Packet where
  /-- The KEM ciphertext for the processing hop. -/
  ct : Bytes
  /-- The encrypted routing info. -/
  ri : Bytes
  /-- The packet HMAC. -/
  hmac : Bytes
  deriving DecidableEq, Repr

/-- The result of peeling one layer: either the payload of the final hop, or a
payload and the packet to forward. -/
inductive Peeled where
  /-- The final hop's payload. -/
  | final (payload : Bytes)
  /-- A forwarding hop's payload and the next packet. -/
  | forward (payload : Bytes) (next : Packet)
  deriving DecidableEq, Repr

variable (g : Geometry)

/-- Bytes a hop's frame occupies: `len | payload | next_hmac | next_ct`, where
the final frame omits `next_ct`. This is `frameSize` in `packet.go`. -/
def frameLen (h : Hop) (final : Bool) : Nat :=
  (g.codec.enc h.payload.length).length + h.payload.length + g.H +
    if final then 0 else g.C

/-- A hop's frame with the given next HMAC and next ciphertext. -/
def frame (h : Hop) (nextMac nextCt : Bytes) : Bytes :=
  g.codec.enc h.payload.length ++ h.payload ++ nextMac ++ nextCt

/-- Total routing info a route uses: every frame forwarding except the last.
`NewPacket` rejects a route whose total exceeds `R`. -/
def routeLen : List Hop → Nat
  | [] => 0
  | [h] => frameLen g h true
  | h :: h' :: rest => frameLen g h false + routeLen (h' :: rest)

/-- One iteration of `generateFiller`: append the hop's frame length of zero
bytes and XOR the result with the hop's stream from `R - φ.length` onward. -/
def fillerStep (φ : Bytes) (h : Hop) : Bytes :=
  xorKs h.ks (g.R - φ.length) (φ ++ zeros (frameLen g h false))

/-- `generateFiller`, over the hops it is called with: every hop but the
last. -/
def filler (hs : List Hop) : Bytes :=
  hs.foldl (fillerStep g) []

/-- The wrap loop of `NewPacket`, from the end of the route back to `h`.
`wrapAux φ pad h rest` is the packet hop `h` receives when `rest` follows it,
`φ` is the route's filler and `pad` the random initial routing info. -/
def wrapAux (φ pad : Bytes) : Hop → List Hop → Packet
  | h, [] =>
    let shifted := (frame g h (zeros g.H) [] ++ pad).take g.R
    let ri := (xorKs h.ks 0 shifted).take (g.R - φ.length) ++ φ
    ⟨h.ct, ri, h.mac h.ct ri⟩
  | h, h' :: rest =>
    let p' := wrapAux φ pad h' rest
    let shifted := (frame g h p'.hmac h'.ct ++ p'.ri).take g.R
    let ri := xorKs h.ks 0 shifted
    ⟨h.ct, ri, h.mac h.ct ri⟩

/-- `NewPacket` after encapsulation: reject a route that does not fit or a
padding of the wrong length, compute the filler from every hop but the last,
and wrap. -/
def wrap (pad : Bytes) : List Hop → Option Packet
  | [] => none
  | h :: rest =>
    if g.R < routeLen g (h :: rest) ∨ pad.length ≠ g.R then none
    else some (wrapAux g (filler g (h :: rest).dropLast) pad h rest)

/-- `Process` after decapsulation, given the hop's keystream and MAC.

The bounds check `R < k + len + H` is the Go check
`payloadLen > riSize-lenSize-HMACSize` written without subtraction; the two
agree whenever `R ≥ k + H`, which `Params.Validate` guarantees in Go. The next
routing info is written as one XOR over the routing info extended with zeros;
`nextRi_eq_go` shows it equals the Go form, the kept bytes followed by fresh
keystream. -/
def peel (ks : Keystream) (mac : Bytes → Bytes → Bytes) (p : Packet) :
    Option Peeled :=
  if p.ct.length ≠ g.C ∨ p.ri.length ≠ g.R then none
  else if mac p.ct p.ri ≠ p.hmac then none
  else
    let info := xorKs ks 0 p.ri
    match g.codec.dec info with
    | none => none
    | some (len, k) =>
      if g.R < k + len + g.H then none
      else
        let pe := k + len
        let payload := (info.drop k).take len
        let nh := (info.drop pe).take g.H
        if nh = zeros g.H then some (.final payload)
        else
          let fe := pe + g.H + g.C
          if g.R < fe then none
          else some (.forward payload
            ⟨(info.drop (pe + g.H)).take g.C,
             (xorKs ks 0 (p.ri ++ zeros fe)).drop fe, nh⟩)

/-- Peel at each hop of a route in turn, collecting payloads. It succeeds only
if every hop but the last forwards and the last one is final. -/
def deliver : Packet → List Hop → Option (List Bytes)
  | _, [] => none
  | p, h :: rest =>
    match peel g h.ks h.mac p, rest with
    | some (.final pl), [] => some [pl]
    | some (.forward pl nx), _ :: _ => (deliver nx rest).map (pl :: ·)
    | _, _ => none

/-- Peel at each hop of a list, requiring each to forward, and return the
packet that comes out. -/
def forwardThrough : Packet → List Hop → Option Packet
  | p, [] => some p
  | p, h :: rest =>
    match peel g h.ks h.mac p with
    | some (.forward _ nx) => forwardThrough nx rest
    | _ => none

/-- The routing info transformation of a forwarding hop on its own, without
parsing: extend with the hop's frame length of zeros, decrypt, and drop the
frame. -/
def fwdRi (h : Hop) (ri : Bytes) : Bytes :=
  (xorKs h.ks 0 (ri ++ zeros (frameLen g h false))).drop (frameLen g h false)

/-- The next routing info in `peel` is the Go form: the decrypted bytes after
the frame, followed by `fe` fresh keystream bytes from position `R`. -/
theorem nextRi_eq_go (ks : Keystream) (ri : Bytes) (fe : Nat)
    (hfe : fe ≤ ri.length) :
    (xorKs ks 0 (ri ++ zeros fe)).drop fe =
      (xorKs ks 0 ri).drop fe ++ List.ofFn (fun j : Fin fe => ks (ri.length + j)) := by
  apply List.ext_getElem
  · simp; omega
  · intro i h₁ h₂
    simp only [List.getElem_drop, getElem_xorKs, List.getElem_append,
      List.length_drop, length_xorKs, List.getElem_ofFn, getElem_zeros]
    split <;> split <;> first | omega | rfl | (simp; congr 1; omega)

end PqSphinx
