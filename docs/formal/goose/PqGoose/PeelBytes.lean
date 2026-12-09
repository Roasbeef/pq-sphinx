import PqSphinx.Model
import PqSphinx.Safety
import Perennial.Golang.Theory

/-!
# The byte work of `Process`, in the form the Go code computes it

`peelGo` is the frame parse and the routing-info shift of `Process` written
the way `process.go` computes them: the bounds check as the unsigned
comparison after two subtractions, the payload and the next ciphertext as
subslices `info[a:b]`, and the next routing info as the kept bytes followed by
zero bytes XORed with the stream from position `R` on. `peelGo_eq_peel` proves
it is the model's `peel` for the geometry the Go code fixes (BigSize prefix,
32-byte HMAC) once the routing info holds the longest prefix and an HMAC,
which is what `Params.Validate` checks. The Go triple for `Process` is proved
against `peelGo` and restated against `peel` through this theorem.

Nothing here mentions the program logic; these are statements about lists.
-/

namespace PqSphinx

open Perennial (subslice)

/-- `Process` after decapsulation, as `process.go` computes it. -/
def peelGo (R C : Nat) (ks : Keystream) (mac : Bytes → Bytes → Bytes) (p : Packet) :
    Option Peeled :=
  if p.ct.length ≠ C ∨ p.ri.length ≠ R then none
  else if mac p.ct p.ri ≠ p.hmac then none
  else
    let info := xorKs ks 0 p.ri
    match bigSizeDec info with
    | none => none
    | some (len, k) =>
      if R - k - 32 < len then none
      else
        let pe := k + len
        let nh := (info.drop pe).take 32
        if nh = zeros 32 then some (.final (subslice k pe info))
        else
          let fe := pe + 32 + C
          if R < fe then none
          else some (.forward (subslice k pe info)
            ⟨subslice (fe - C) fe info, info.drop fe ++ xorKs ks R (zeros fe), nh⟩)

/-- Zero bytes XORed with a stream are the stream. -/
theorem xorKs_zeros (ks : Keystream) (off n : Nat) :
    xorKs ks off (zeros n) = List.ofFn (fun j : Fin n => ks (off + j)) := by
  apply List.ext_getElem
  · simp
  · intro i h₁ h₂
    simp

/-- A subslice that starts at `a` and has `n` bytes. -/
theorem subslice_eq_drop_take (l : Bytes) (a n : Nat) :
    subslice a (a + n) l = (l.drop a).take n := by
  simp [subslice, List.drop_take]

theorem beNat_lt (l : Bytes) : beNat l < 256 ^ l.length := by
  have gen : ∀ (l : Bytes) (a : Nat),
      l.foldl (fun acc b => acc * 256 + b.toNat) a < (a + 1) * 256 ^ l.length := by
    intro l
    induction l with
    | nil => intro a; simp
    | cons b t ih =>
      intro a
      have hb := b.toNat_lt
      have h := ih (a * 256 + b.toNat)
      have hle : (a * 256 + b.toNat + 1) * 256 ^ t.length ≤ (a + 1) * 256 * 256 ^ t.length :=
        Nat.mul_le_mul_right _ (by omega)
      simp only [List.foldl_cons, List.length_cons, Nat.pow_succ]
      calc _ < _ := h
        _ ≤ _ := hle
        _ = _ := by rw [Nat.mul_assoc, Nat.mul_comm 256]
  simpa [beNat] using gen l 0

/-- What `bigSizeDec` returns is in range: the value fits in 64 bits, and the
bytes consumed are at least one and at most the input. -/
theorem bigSizeDec_bounds (l : Bytes) (v k : Nat) (h : bigSizeDec l = some (v, k)) :
    v < 2 ^ 64 ∧ 1 ≤ k ∧ k ≤ l.length := by
  cases l with
  | nil => simp [bigSizeDec] at h
  | cons b t =>
    have h2 := beNat_lt (t.take 2)
    have h4 := beNat_lt (t.take 4)
    have h8 := beNat_lt (t.take 8)
    have e2 : (256 : Nat) ^ (t.take 2).length ≤ 256 ^ 8 :=
      Nat.pow_le_pow_right (by decide) (by simp; omega)
    have e4 : (256 : Nat) ^ (t.take 4).length ≤ 256 ^ 8 :=
      Nat.pow_le_pow_right (by decide) (by simp; omega)
    have e8 : (256 : Nat) ^ (t.take 8).length ≤ 256 ^ 8 :=
      Nat.pow_le_pow_right (by decide) (by simp; omega)
    have hb := b.toNat_lt
    simp only [bigSizeDec] at h
    split at h <;> (try split at h) <;> (try split at h) <;>
      (try split at h) <;> simp at h <;> simp only [List.length_cons] <;> omega

/-- `peelGo` is the model's `peel` under the geometry the Go code fixes. -/
theorem peelGo_eq_peel (g : Geometry) (hH : g.H = 32) (hcodec : g.codec = bigSize)
    (hR : 41 ≤ g.R) (ks : Keystream) (mac : Bytes → Bytes → Bytes) (p : Packet) :
    peel g ks mac p = peelGo g.R g.C ks mac p := by
  unfold peel peelGo
  simp only [hH, hcodec, bigSize]
  split
  · rfl
  rename_i hsz
  simp only [ne_eq, not_or, Decidable.not_not] at hsz
  split
  · rfl
  cases hdec : bigSizeDec (xorKs ks 0 p.ri) with
  | none => rfl
  | some lk =>
    obtain ⟨len, k⟩ := lk
    dsimp only
    have hb := boundsCheck_eq_go _ len k g.R 32 hdec (by omega)
    by_cases hlt : g.R < k + len + 32
    · simp only [hlt, hb.2.1 hlt, ↓reduceIte]
    · have hlt' : ¬ g.R - k - 32 < len := fun h => hlt (hb.2.2 h)
      simp only [hlt, hlt', ↓reduceIte]
      rw [subslice_eq_drop_take]
      split
      · rfl
      by_cases hfe : g.R < k + len + 32 + g.C
      · simp only [hfe, ↓reduceIte]
      · simp only [hfe, ↓reduceIte]
        have e1 : k + len + 32 + g.C - g.C = k + len + 32 := by omega
        have e2 := subslice_eq_drop_take (xorKs ks 0 p.ri) (k + len + 32) g.C
        rw [nextRi_eq_go ks p.ri _ (by omega), e1, e2, xorKs_zeros, hsz.2]

end PqSphinx
