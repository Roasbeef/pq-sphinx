import PqSphinx.KemPacket

/-!
# The KEM laws are satisfiable

A structure with proof fields is only useful if something has that type.
`padKEM n` is a one-time-pad toy: the key pair is the seed twice, the
ciphertext is the encapsulation seed XORed with the key, and the secret is
the seed. It has no security at all. It is here to show that `CorrectKEM` is
inhabited, that `hybridCorrect` produces values that compute, and that the
round trip holds on a concrete nested hybrid by evaluation as well as by
theorem.

The file also prints the axioms the main theorems depend on.
-/

namespace PqSphinx

/-- XORing with the same string twice returns the original, when the string
is at least as long. -/
theorem xorBytes_cancel (a k : Bytes) (h : a.length ≤ k.length) :
    xorBytes (xorBytes a k) k = a := by
  apply List.ext_getElem
  · simp [xorBytes]; omega
  · intro i h₁ h₂
    simp [xorBytes]

/-- A toy KEM over `n`-byte strings with no security: a one-time pad whose
public key is its secret key. -/
def padKEM (n : Nat) : CorrectKEM where
  PublicKey := Bytes
  SecretKey := Bytes
  ctSize := n
  keySeedSize := n
  encSeedSize := n
  keygen seed := if seed.length = n then some (seed, seed) else none
  encaps pk seed :=
    if seed.length = n ∧ pk.length = n then some (xorBytes seed pk, seed) else none
  decaps sk ct := if ct.length = n then some (xorBytes ct sk) else none
  encaps_ct := by
    intro pk seed ct ss h
    split at h
    · rename_i hl
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rw [← h.1]; simp [xorBytes, hl.1, hl.2]
    · contradiction
  correct := by
    intro keySeed pk sk hk seed ct ss h
    split at hk
    · simp only [Option.some.injEq, Prod.mk.injEq] at hk
      obtain ⟨rfl, rfl⟩ := hk
      dsimp only at h ⊢
      split at h
      · rename_i hl
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        obtain ⟨rfl, rfl⟩ := h
        have hlen : (xorBytes seed keySeed).length = n := by
          simp [xorBytes, hl.1, hl.2]
        simp only [hlen, ↓reduceIte, Option.some.injEq]
        exact xorBytes_cancel seed keySeed (by omega)
      · contradiction
    · contradiction

/-- A stand-in PRF for the example: the key XORed into the message. -/
private def toyPrf (key msg : Bytes) : Bytes := xorBytes msg (key ++ key ++ key)

/-- A three-way hybrid by nesting, with the split-key combiner at each
level. -/
private def nested : CorrectKEM :=
  hybridCorrect (hybridCorrect (padKEM 2) (padKEM 3) (splitKey toyPrf [0xAA]))
    (padKEM 1) (splitKey toyPrf [0xBB])

#guard nested.ctSize = 6

-- The nested hybrid round trips on a concrete key and seed, by evaluation.
#guard
  match nested.keygen [1, 2, 3, 4, 5, 6] with
  | some (pk, sk) =>
    match nested.encaps pk [7, 8, 9, 10, 11, 12] with
    | some (ct, ss) => ct.length = 6 ∧ nested.decaps sk ct = some ss
    | none => false
  | none => false

-- A ciphertext altered in either half decapsulates to a different secret.
#guard
  match nested.keygen [1, 2, 3, 4, 5, 6] with
  | some (pk, sk) =>
    match nested.encaps pk [7, 8, 9, 10, 11, 12] with
    | some (ct, ss) =>
      nested.decaps sk (ct.set 0 0xFF) ≠ some ss ∧
        nested.decaps sk (ct.set 5 0xFF) ≠ some ss
    | none => false
  | none => false

-- A ciphertext of the wrong length is rejected.
#guard
  match nested.keygen [1, 2, 3, 4, 5, 6] with
  | some (_, sk) => nested.decaps sk [1, 2, 3, 4, 5] = none
  | none => false

/-- A toy key schedule for the packet example. -/
private def toySchedule : KeySchedule where
  ks := fun ss i => (ss.foldl (· + ·) 7) * 31 + i.toUInt8
  mac := fun ss c r => [1 + (ss ++ c ++ r).foldl (· + ·) 0, 5, 9]

private def toyK : CorrectKEM :=
  hybridCorrect (padKEM 2) (padKEM 3) (splitKey toyPrf [0xAA])

private def toyGeometry : Geometry := ⟨40, 5, 3, bigSize⟩

private def toyKeys : List (toyK.PublicKey × toyK.SecretKey) :=
  [[1, 2, 3, 4, 5], [6, 7, 8, 9, 10], [11, 12, 13, 14, 15]].filterMap toyK.keygen

private def toyRoute : List (Target toyK.toKEM) :=
  ((toyKeys.zip [[1, 1, 1, 1, 1], [2, 2, 2, 2, 2], [3, 3, 3, 3, 3]]).zip
    [[0xA], [0xB, 0xC], [0xD]]).map fun ((kp, seed), pl) => ⟨kp.1, seed, pl⟩

-- A three-hop packet over the hybrid is built and delivers its payloads.
#guard
  (match newPacket toyGeometry toyK.toKEM toySchedule (List.replicate 40 0x55) toyRoute with
    | some p => deliverKEM toyGeometry toyK.toKEM toySchedule p (toyKeys.map Prod.snd)
    | none => none) = some [[0xA], [0xB, 0xC], [0xD]]

-- With a MAC that is always zero the tag hypothesis fails, and so does
-- delivery: a forwarding hop takes itself for the last.
#guard
  (match newPacket toyGeometry toyK.toKEM { toySchedule with mac := fun _ _ _ => [0, 0, 0] }
      (List.replicate 40 0x55) toyRoute with
    | some p =>
      deliverKEM toyGeometry toyK.toKEM { toySchedule with mac := fun _ _ _ => [0, 0, 0] } p
        (toyKeys.map Prod.snd)
    | none => none) = none

#print axioms hybrid_roundTrips
#print axioms hybridCorrect
#print axioms deliverKEM_newPacket
#print axioms deliverKEM_newPacket_correct
#print axioms padKEM

end PqSphinx
