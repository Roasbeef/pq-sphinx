import PqGoose.Init

/-!
# The translated `xorBytes`

`xorBytes(dst, src)` XORs `src` into the front of `dst`. `xorInto d s` is
that result as a list: byte `i` of `d` XORed with byte `i` of `s` where `s`
has one, and unchanged past the end of `s`.
-/

set_option linter.unusedSectionVars false

namespace Perennial
open Iris Iris.BI Iris.ProgramLogic Iris.Std Iris.ProofMode
open github_com.roasbeef.pq_sphinx

/-- `d` with `s` XORed into its front. -/
def xorInto (d s : List w8) : List w8 :=
  d.mapIdx fun i x => if h : i < s.length then x ^^^ s[i] else x

@[simp] theorem length_xorInto (d s : List w8) : (xorInto d s).length = d.length := by
  simp [xorInto]

theorem xorInto_nil (d : List w8) : xorInto d [] = d := by
  apply List.ext_getElem <;> simp [xorInto]

theorem getElem_xorInto_take (d s : List w8) (j : Nat) (hj : j < d.length) :
    (xorInto d (s.take j))[j]'(by simpa using hj) = d[j] := by
  simp only [xorInto, List.getElem_mapIdx, List.length_take]
  have : ¬ j < min j s.length := by omega
  simp [this]

theorem xorInto_take_succ (d s : List w8) (j : Nat) (hj : j < s.length)
    (hd : j < d.length) :
    xorInto d (s.take (j + 1)) = (xorInto d (s.take j)).set j (d[j] ^^^ s[j]) := by
  apply List.ext_getElem
  · simp
  · intro i h1 h2
    have hi1 : i < d.length := by simpa using h1
    rcases Nat.lt_trichotomy i j with hi | hi | hi
    · have h3 : i < min (j + 1) s.length := by omega
      have h4 : i < min j s.length := by omega
      simp [xorInto, Nat.ne_of_gt hi, h3, h4]
    · subst hi
      have h3 : i < min (i + 1) s.length := by omega
      have h4 : ¬ i < min i s.length := by omega
      simp [xorInto, h3]
    · have h3 : ¬ i < min (j + 1) s.length := by omega
      have h4 : ¬ i < min j s.length := by omega
      simp [xorInto, Nat.ne_of_lt hi, h3, h4]

section
variable [GooseExts] [GooseSemantics] [GooseInterp] [GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [go.Semantics]

/-- `xorBytes(dst, src)` XORs `src` into the front of `dst`. -/
theorem wpXorBytes [github_com.roasbeef.pq_sphinx.Assumptions]
    (dst src : GoSlice) (d s : List w8) (dq : DFrac) (hlen : s.length ≤ d.length) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ∗
        dst ↦* d ∗ src ↦*{dq} s }}
      (App (App (Val (@! xorBytes)) (Val #dst)) (Val #src))
    {{ RET #(); dst ↦* xorInto d s ∗ src ↦*{dq} s }} := by
  wp_start as ⟨Hd, Hs⟩
  ihave %Hdlen := ownSlice_len _ _ _ $$ Hd
  ihave %Hslen := ownSlice_len _ _ _ $$ Hs
  wp_auto
  rename_i gi_ptr
  irename : (gi_ptr ↦ zero_val w64 : IProp GF) => gi
  ihave HI : (∃ (j kv : w64),
      "i" ∷ i_ptr ↦ j ∗ "gi" ∷ gi_ptr ↦ kv ∗ "Hd" ∷ dst ↦* xorInto d (s.take (sint.nat j)) ∗
      "%Hj" ∷ ⌜0 ≤ sint.Z j ∧ sint.Z j ≤ sint.Z src.len⌝ : IProp GF) $$ [i gi Hd]
  · iexists W64 0, _
    iframe
    simp only [show sint.nat (W64 0) = 0 from rfl, List.take_zero, xorInto_nil]
    iframe
    ipureintro; word
  wp_for HI
  wp_if_destruct
  · have Hn : sint.nat j = (sint.Z j).toNat := rfl
    have Hdn : sint.nat dst.len = (sint.Z dst.len).toNat := rfl
    have Hsn : sint.nat src.len = (sint.Z src.len).toNat := rfl
    have Hjs : (sint.Z j).toNat < s.length := by omega
    have Hjd : (sint.Z j).toNat < d.length := by omega
    have Hdb : 0 ≤ sint.Z j ∧ sint.Z j < sint.Z dst.len := ⟨Hj.1, by omega⟩
    have Hsb : 0 ≤ sint.Z j ∧ sint.Z j < sint.Z src.len := ⟨Hj.1, by omega⟩
    simp only [Hsb, _root_.and_self, ↓reduceIte]
    wp_apply wp_load_slice_index src (sint.Z j) s dq s[(sint.Z j).toNat] Hj.1 $$ [Hs] as Hs
    · iframe; ipureintro
      exact List.getElem?_eq_getElem Hjs
    simp only [Hdb, _root_.and_self, ↓reduceIte]
    wp_auto
    simp only [Hdb, _root_.and_self, ↓reduceIte]
    wp_apply wp_load_slice_index dst (sint.Z j) _ (DFrac.own 1) d[(sint.Z j).toNat] Hj.1
      $$ [Hd] as Hd
    · iframe; ipureintro
      rw [Hn, List.getElem?_eq_getElem (by simpa using Hjd), getElem_xorInto_take _ _ _ Hjd]
    simp only [Hsb, _root_.and_self, ↓reduceIte]
    wp_apply wp_load_slice_index src (sint.Z j) s dq s[(sint.Z j).toNat] Hj.1 $$ [Hs] as Hs
    · iframe; ipureintro
      exact List.getElem?_eq_getElem Hjs
    wp_apply wp_store_slice_index dst (sint.Z j) _ _ $$ [Hd] as Hd
    · iframe; ipureintro
      simp; omega
    wp_for_post
    iframe
    iexists j + W64 1, j
    have Hj1z : sint.Z (j + W64 1) = sint.Z j + 1 := by word
    have Hj1 : sint.nat (j + W64 1) = (sint.Z j).toNat + 1 := by
      simp only [sint.nat, Hj1z]; omega
    rw [Hj1, xorInto_take_succ d s _ Hjs Hjd]
    simp only [Hn]
    iframe
    ipureintro
    omega
  · have Hall : sint.nat j = s.length := by
      have : sint.nat j = (sint.Z j).toNat := rfl
      have : sint.nat src.len = (sint.Z src.len).toNat := rfl
      omega
    rw [Hall, List.take_length]
    iapply HΦ
    iframe

end

end Perennial
