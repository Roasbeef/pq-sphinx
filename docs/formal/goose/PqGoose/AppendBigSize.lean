import PqGoose.ReadBigSize

/-!
# The translated `appendBigSize` writes the model's `bigSizeEnc`

`wpAppendBigSize` states that a call of `appendBigSize(b, v)` returns a slice
holding `b`'s bytes followed by the model's `bigSizeEnc v`. With
`wpReadBigSize` and the model's `bigSize_lawful`, `wpBigSizeRoundTrip` then
says that `readBigSize(appendBigSize(b, v))` on an empty `b` returns `v`, the
encoded length `bigSizeLen v`, and a nil error: the Go encoder and the Go
decoder round trip, for every `uint64`.
-/

set_option linter.unusedSectionVars false

namespace PqSphinx

/-- `beBytes w` depends only on its argument modulo `256 ^ w`. -/
theorem beBytes_mod (w n : Nat) : beBytes w (n % 256 ^ w) = beBytes w n := by
  induction w generalizing n with
  | zero => rfl
  | succ w ih =>
    simp only [beBytes]
    rw [Nat.pow_succ', Nat.mod_mul_right_div_self, ih, Nat.mod_mul_right_mod]

end PqSphinx

namespace Perennial
open Iris Iris.BI Iris.ProgramLogic Iris.Std Iris.ProofMode
open github_com.roasbeef.pq_sphinx

theorem bigSizeEnc_3 (v : w64) (h1 : ¬ v.toNat < 253) (h2 : v.toNat ≤ 65535) :
    (PqSphinx.bigSizeEnc v.toNat).map UInt8.toBitVec =
      [W8 253] ++ (PqSphinx.beBytes 2 (W16 (uint.Z v)).toNat).map UInt8.toBitVec := by
  have hw : (W16 (uint.Z v)).toNat = v.toNat % 256 ^ 2 := by simp [W16, uint.Z]
  rw [hw, PqSphinx.beBytes_mod]
  simp [PqSphinx.bigSizeEnc, h1, h2]

theorem bigSizeEnc_5 (v : w64) (h1 : ¬ v.toNat < 253) (h2 : ¬ v.toNat ≤ 65535)
    (h3 : v.toNat ≤ 4294967295) :
    (PqSphinx.bigSizeEnc v.toNat).map UInt8.toBitVec =
      [W8 254] ++ (PqSphinx.beBytes 4 (W32 (uint.Z v)).toNat).map UInt8.toBitVec := by
  have hw : (W32 (uint.Z v)).toNat = v.toNat % 256 ^ 4 := by simp [W32, uint.Z]
  rw [hw, PqSphinx.beBytes_mod]
  simp [PqSphinx.bigSizeEnc, h1, h2, h3]

theorem bigSizeEnc_9 (v : w64) (h1 : ¬ v.toNat < 253) (h2 : ¬ v.toNat ≤ 65535)
    (h3 : ¬ v.toNat ≤ 4294967295) :
    (PqSphinx.bigSizeEnc v.toNat).map UInt8.toBitVec =
      [W8 255] ++ (PqSphinx.beBytes 8 v.toNat).map UInt8.toBitVec := by
  simp [PqSphinx.bigSizeEnc, h1, h2, h3]

section
variable [GooseExts] [GooseSemantics] [GooseInterp] [GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [go.Semantics]

/-- The translated `appendBigSize` appends the model's `bigSizeEnc`. -/
theorem wpAppendBigSize [github_com.roasbeef.pq_sphinx.Assumptions]
    (b : GoSlice) (vs : List w8) (v : w64) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ∗ b ↦* vs ∗
        ownSliceCap w8 b (DFrac.own 1) }}
      (App (App (Val (@! appendBigSize)) (Val #b)) (Val #v))
    {{ (s' : GoSlice), RET #s';
        s' ↦* (vs ++ (PqSphinx.bigSizeEnc v.toNat).map UInt8.toBitVec) ∗
        ownSliceCap w8 s' (DFrac.own 1) }} := by
  wp_start as ⟨Hb, Hcap⟩
  ihave #Hbin : isPkgInit (PROP := IProp GF) pkg_id.encoding.binary $$ []
  · iPkgInit
  wp_auto
  wp_if_destruct
  · wp_apply wp_slice_literal
    isplitr
    · ipureintro; rfl
    iintro %sl ⟨Hsl, -⟩
    wp_auto
    wp_apply wp_slice_append (V := w8) (t := go.byte) b vs _ _ _ $$ [$Hb $Hcap $Hsl]
      as %s' ⟨Hs', Hcap', -⟩
    have Hlt : v.toNat < 253 := by simp [uint.Z] at Hif; omega
    have Henc : (PqSphinx.bigSizeEnc v.toNat).map UInt8.toBitVec = [W8 (uint.Z v)] := by
      simp only [PqSphinx.bigSizeEnc, Hlt, ↓reduceIte, List.map_cons, List.map_nil,
        List.cons.injEq, and_true]
      apply BitVec.eq_of_toNat_eq
      simp [W8, uint.Z]
    rw [Henc]
    iapply HΦ
    iframe Hcap'
    iexact Hs'
  · wp_if_destruct
    · wp_apply wp_slice_literal
      isplitr
      · ipureintro; rfl
      iintro %sl ⟨Hsl, -⟩
      wp_auto
      wp_apply wp_slice_append (V := w8) (t := go.byte) b vs _ _ _ $$ [$Hb $Hcap $Hsl]
        as %s1 ⟨Hs1, Hcap1, -⟩
      wp_apply encoding.binary.wp_BigEndian_AppendUint16 $$ [$Hs1 $Hcap1] as %s' ⟨Hs', Hcap'⟩
      rw [bigSizeEnc_3 v (by simp [uint.Z] at *; omega) (by simp [uint.Z] at *; omega),
        ← List.append_assoc]
      iapply HΦ
      iframe Hcap'
      iexact Hs'
    · wp_if_destruct
      · wp_apply wp_slice_literal
        isplitr
        · ipureintro; rfl
        iintro %sl ⟨Hsl, -⟩
        wp_auto
        wp_apply wp_slice_append (V := w8) (t := go.byte) b vs _ _ _ $$ [$Hb $Hcap $Hsl]
          as %s1 ⟨Hs1, Hcap1, -⟩
        wp_apply encoding.binary.wp_BigEndian_AppendUint32 $$ [$Hs1 $Hcap1] as %s' ⟨Hs', Hcap'⟩
        rw [bigSizeEnc_5 v (by simp [uint.Z] at *; omega) (by simp [uint.Z] at *; omega)
          (by simp [uint.Z] at *; omega), ← List.append_assoc]
        iapply HΦ
        iframe Hcap'
        iexact Hs'
      · wp_apply wp_slice_literal
        isplitr
        · ipureintro; rfl
        iintro %sl ⟨Hsl, -⟩
        wp_auto
        wp_apply wp_slice_append (V := w8) (t := go.byte) b vs _ _ _ $$ [$Hb $Hcap $Hsl]
          as %s1 ⟨Hs1, Hcap1, -⟩
        wp_apply encoding.binary.wp_BigEndian_AppendUint64 $$ [$Hs1 $Hcap1] as %s' ⟨Hs', Hcap'⟩
        rw [bigSizeEnc_9 v (by simp [uint.Z] at *; omega) (by simp [uint.Z] at *; omega)
          (by simp [uint.Z] at *; omega), ← List.append_assoc]
        iapply HΦ
        iframe Hcap'
        iexact Hs'


/-- What `readBigSize` returns on a slice that starts with the model's
encoding of `v`, by the model's `bigSize_lawful`. -/
theorem readBigSizeRet_enc (v : w64) (rest : List w8) (e : GoInterface) :
    readBigSizeRet ((PqSphinx.bigSizeEnc v.toNat).map UInt8.toBitVec ++ rest) e =
      PairV (PairV #v #(W64 (PqSphinx.bigSizeLen v.toNat))) #interface.nil := by
  have hl := PqSphinx.bigSize_lawful v.toNat v.isLt (rest.map UInt8.ofBitVec)
  simp only [PqSphinx.bigSize] at hl
  have hid : ((PqSphinx.bigSizeEnc v.toNat).map UInt8.toBitVec).map UInt8.ofBitVec =
      PqSphinx.bigSizeEnc v.toNat := by
    simp [List.map_map, Function.comp_def]
  unfold readBigSizeRet
  rw [List.map_append, hid, hl, PqSphinx.length_bigSizeEnc]
  simp [W64]

/-- The Go encoder and decoder round trip: `readBigSize(appendBigSize(b, v))`
on an empty `b` returns `v`, the length of its minimal encoding, and a nil
error. This Go expression is not in the code; it composes the two triples. -/
theorem wpBigSizeRoundTrip [github_com.roasbeef.pq_sphinx.Assumptions]
    (b : GoSlice) (v : w64) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ∗
        b ↦* ([] : List w8) ∗ ownSliceCap w8 b (DFrac.own 1) }}
      (Let "s" (App (App (Val (@! appendBigSize)) (Val #b)) (Val #v))
        (App (Val (@! readBigSize)) (Var "s")))
    {{ RET (PairV (PairV #v #(W64 (PqSphinx.bigSizeLen v.toNat))) #interface.nil); True }} := by
  iintro %Φ ⟨#Hpkg, Hb, Hcap⟩ HΦ
  wp_apply wpAppendBigSize b [] v $$ [$Hb $Hcap] as %s' ⟨Hs, -⟩
  wp_apply wpReadBigSize s' _ _ $$ [$Hs] as %e ⟨-, -⟩
  rw [List.nil_append, ← List.append_nil ((PqSphinx.bigSizeEnc v.toNat).map UInt8.toBitVec),
    readBigSizeRet_enc]
  iapply HΦ
  itrivial

end

end Perennial
