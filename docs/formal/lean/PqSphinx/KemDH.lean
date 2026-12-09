import PqSphinx.Kem

/-!
# A Diffie-Hellman KEM is perfectly correct

`dhkem` is the hashed-ElGamal KEM of `kem/dhkem.go` over an abstract group.
`DHGroup` asks of the group only what the round trip needs: points encode to
a fixed length and decode back, and Diffie-Hellman commutes. The key
derivation function is an arbitrary function of the shared value, the
recipient's encoded key and the ciphertext.

Unlike the lattice schemes, this KEM never fails to decapsulate what it
encapsulated, so `dhkem` is a `CorrectKEM` and the unconditional packet
theorem applies to it and to any hybrid of two such KEMs.

`DHGroup` is the assumption, and no Go group is proven to satisfy it. For
secp256k1, secp384k1 and P-521 the commutativity law is the group law of the
curve, which is not formalized here.
-/

namespace PqSphinx

/-- What the round trip of a Diffie-Hellman KEM needs from its group. This is
the Lean counterpart of the `dhGroup` interface in `kem/dhkem.go`. -/
structure DHGroup where
  /-- Private scalars. -/
  Scalar : Type
  /-- Group elements. -/
  Point : Type
  /-- The length of an encoded point. -/
  ptSize : Nat
  /-- The length of a seed. -/
  seedSize : Nat
  /-- A scalar from a seed, or `none` for a seed the group rejects. -/
  scalarOf : Bytes → Option Scalar
  /-- The public point of a scalar. -/
  pub : Scalar → Point
  /-- The shared value of a scalar and a point, or `none` where the Go code
  reports failure. -/
  dh : Scalar → Point → Option Bytes
  /-- The wire encoding of a point. -/
  enc : Point → Bytes
  /-- Decoding with validation. -/
  dec : Bytes → Option Point
  /-- Encoded points have the group's size. -/
  enc_len : ∀ p, (enc p).length = ptSize
  /-- Decoding an encoded point returns it. -/
  dec_enc : ∀ p, dec (enc p) = some p
  /-- Diffie-Hellman commutes. -/
  dh_comm : ∀ a b, dh a (pub b) = dh b (pub a)

/-- Hashed ElGamal over `G`: the ciphertext is the ephemeral public point and
the secret is `kdf` of the shared value, the recipient's encoded key and the
ciphertext. -/
def dhkem (G : DHGroup) (kdf : Bytes → Bytes → Bytes → Bytes) : CorrectKEM where
  PublicKey := G.Point
  SecretKey := G.Scalar
  ctSize := G.ptSize
  keySeedSize := G.seedSize
  encSeedSize := G.seedSize
  keygen seed :=
    match G.scalarOf seed with
    | some s => some (G.pub s, s)
    | none => none
  encaps pk seed :=
    match G.scalarOf seed with
    | some e =>
      match G.dh e pk with
      | some x => some (G.enc (G.pub e), kdf x (G.enc pk) (G.enc (G.pub e)))
      | none => none
    | none => none
  decaps sk ct :=
    match G.dec ct with
    | some E =>
      match G.dh sk E with
      | some x => some (kdf x (G.enc (G.pub sk)) ct)
      | none => none
    | none => none
  encaps_ct := by
    intro pk seed ct ss h
    split at h
    · split at h
      · simp only [Option.some.injEq, Prod.mk.injEq] at h
        rw [← h.1]; exact G.enc_len _
      · contradiction
    · contradiction
  correct := by
    intro keySeed pk sk hk seed ct ss h
    split at hk
    · rename_i s hs
      simp only [Option.some.injEq, Prod.mk.injEq] at hk
      obtain ⟨rfl, rfl⟩ := hk
      dsimp only at h ⊢
      split at h
      · rename_i e he
        split at h
        · rename_i x hx
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          obtain ⟨rfl, rfl⟩ := h
          simp only [G.dec_enc, G.dh_comm s e, hx]
        · contradiction
      · contradiction
    · contradiction

#print axioms dhkem

end PqSphinx
