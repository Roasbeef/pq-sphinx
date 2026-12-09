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
