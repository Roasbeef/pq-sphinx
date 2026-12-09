import PqSphinx.Failure

/-!
# The failure model on a toy route

`#guard` commands run `Failure.lean` on a four-hop route with toy keystreams
and a toy three-byte MAC. They show that the definitions compute what the
theorems say, and that the hypotheses are real conditions: with a hop that
can produce an earlier hop's tag, the origin names that earlier hop, so
`NoTag` cannot be dropped from `decryptError_corrupt_origin`. They also
record a property of the Go code that no theorem states: the pad length
field is never read, so a body whose pad length is wrong is still accepted.
-/

namespace PqSphinx.FailureExample

/-- A toy MAC with three bytes of output, keyed by `k`. No security. -/
def toyMac (k : UInt8) (b : Bytes) : Bytes :=
  [b.foldl (· + ·) k, b.length.toUInt8, b.foldl (fun a x => a * 3 + x) (k + 7)]

/-- A toy hop: a keystream and a MAC that depend on `k`. -/
def toyHop (k : UInt8) : FHop :=
  { ks := fun j => k * 17 + j.toUInt8 * 5 + 1, um := toyMac k }

theorem toyHop_sized (k : UInt8) : MacSized 3 (toyHop k) := fun _ => rfl

/-- Four hops, the origin's neighbour first. -/
def hops : List FHop := [toyHop 1, toyHop 2, toyHop 3, toyHop 4]

/-- What reaches the origin when hop `i` fails with `msg` and padding `pad`. -/
def returned (i : Nat) (msg : Bytes) (pad : Nat) : Bytes :=
  wrapAll (hops.take i) (encryptError (hops.getD i (toyHop 0)) msg pad)

-- Every position, several messages and pad lengths: the origin names the
-- failing hop and recovers the message.
#guard [0, 1, 2, 3].all fun i =>
  [([], 0), ([0x10, 0x07], 3), (List.replicate 40 0xAA, 0), ([1, 2, 3], 20)].all
    fun (m, pad) => decryptError 3 hops (returned i m pad) == .ok i m

-- One bit flipped anywhere in transit: with this MAC no hop's tag verifies.
#guard [0, 1, 2, 3].all fun i =>
  let p := returned i [0x10, 0x07] 3
  (List.range p.length).all fun k =>
    decryptError 3 hops (p.set k (p[k]! ^^^ 1)) == .noOrigin

-- `EncryptError` pads a short message to 256 bytes and refuses one longer
-- than the length field.
#guard (EncryptError (toyHop 1) [1, 2]).map List.length = some (3 + 2 + 2 + 2 + 254)
#guard EncryptError (toyHop 1) (List.replicate 65536 0) = none

-- A packet shorter than the HMAC and the two length fields is refused first.
#guard decryptError 3 hops [1, 2, 3, 4, 5, 6] = .short

/-- Hop `i` authenticates a body whose length field overruns it. -/
def malformed (i : Nat) : Bytes :=
  let h := hops.getD i (toyHop 0)
  let body := u16 0xffff ++ [1, 2, 3] ++ u16 0
  wrapAll (hops.take i) (wrapErr h (h.um body ++ body))

-- It is still attributed, as `TestMalformedFailureIsAttributed` checks.
#guard [0, 1, 2, 3].all fun i => decryptError 3 hops (malformed i) == .malformed i

/-- Hop 2 authenticates a body whose pad length field says 200 but which
carries no padding. -/
def wrongPad : Bytes :=
  let h := toyHop 3
  let body := u16 2 ++ [0xAB, 0xCD] ++ u16 200
  wrapAll (hops.take 2) (wrapErr h (h.um body ++ body))

-- The pad length is not read, so this is accepted.
#guard decryptError 3 hops wrongPad = .ok 2 [0xAB, 0xCD]

/-- Hop 2 corrupts the return path: it authenticates a body under hop 0's
`um` key and adds hop 1's layer, so that what reaches the origin is exactly
the packet hop 0 would have sent had it failed. In the toy every key is
known; in the real scheme this needs hop 0's `um` key. -/
def framed : Bytes :=
  let body := failureBody [0x66] 0
  let forged := wrapErr (toyHop 2) ((toyHop 1).um body ++ body)
  wrapAll (hops.take 2) forged

-- The origin then names hop 0, closer than the corrupter. `NoTag` fails for
-- hop 2's output, which is why `decryptError_corrupt_origin` needs it.
#guard decryptError 3 hops framed = .ok 0 [0x66]

-- Without such a forgery the verdict depends only on what hop 2 emitted:
-- a packet of random-looking bytes gives no origin.
#guard decryptError 3 hops (wrapAll (hops.take 2) ((List.range 40).map (·.toUInt8 * 37))) =
  .noOrigin

#print axioms decryptError_roundTrip
#print axioms EncryptError_roundTrip
#print axioms decryptError_corrupt
#print axioms decryptError_corrupt_origin
#print axioms decryptError_origin_verifies

end PqSphinx.FailureExample
