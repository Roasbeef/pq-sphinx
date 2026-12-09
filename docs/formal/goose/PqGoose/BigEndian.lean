import Perennial.Proof.encoding.binary.Results
import PqSphinx.LenCodec

/-!
# `binary.BigEndian` in the model's terms

`readBigSize` and `appendBigSize` call `binary.BigEndian`'s `Uint16`,
`Uint32` and `Uint64` and its `AppendUint16/32/64`. Perennial proves the
32- and 64-bit reads (`encoding.binary.wp_BigEndian_Uint32`, `..._Uint64`)
and states their results as `leToU32 bs.reverse`; this file restates those
results as the model's `beNat` and proves the 16-bit read from its
translated body, which Perennial does not cover, in the same two steps
Perennial uses: the value method first, then the call through the package
variable `BigEndian`.
-/

set_option linter.unusedSectionVars false
set_option linter.unnecessarySeqFocus false

noncomputable section

namespace Perennial

open Iris Iris.BI Iris.ProgramLogic Iris.Std OFE Iris.ProofMode

namespace encoding.binary

theorem combine_eq_beNat (r : List w8) :
    LittleEndian.combine r = PqSphinx.beNat (r.reverse.map UInt8.ofBitVec) := by
  induction r with
  | nil => rfl
  | cons x t ih =>
    simp only [LittleEndian.combine, ih, List.reverse_cons, List.map_append, List.map_cons,
      List.map_nil, PqSphinx.beNat, List.foldl_append, List.foldl_cons, List.foldl_nil,
      UInt8.toNat_ofBitVec]
    omega

/-- Little-endian decoding of a reversed list is the model's big-endian
`beNat`. -/
theorem combine_reverse (bs : List w8) :
    LittleEndian.combine bs.reverse = PqSphinx.beNat (bs.map UInt8.ofBitVec) := by
  rw [combine_eq_beNat, List.reverse_reverse]

theorem beNat_2 (w0 w1 : w8) :
    W16 (uint.Z w1) ||| W16 (uint.Z w0) <<< W64 8 =
      BitVec.ofNat 16 (PqSphinx.beNat ([w0, w1].map UInt8.ofBitVec)) := by
  simp only [W16, uint.Z, BitVec.ofInt_natCast, BitVec.ofNat_toNat, BitVec.shiftLeft_eq',
    BitVec.toNat_ofInt, Nat.reducePow, Int.cast_ofNat_Int, Int.reduceMod, Int.reduceToNat]
  apply BitVec.eq_of_toNat_eq
  have := w0.isLt; have := w1.isLt
  have h1 : (w1.setWidth 16).toNat = w1.toNat := by simp; omega
  rw [toNat_or_shl (w1.setWidth 16) w0 8 (by omega) (by omega), h1]
  simp only [PqSphinx.beNat, List.map_cons, List.map_nil, List.foldl_cons, List.foldl_nil,
    UInt8.toNat_ofBitVec, BitVec.toNat_ofNat]
  omega

theorem leToU32_reverse (bs : List w8) :
    leToU32 bs.reverse = BitVec.ofNat 32 (PqSphinx.beNat (bs.map UInt8.ofBitVec)) := by
  simp only [leToU32, leToU32Def, combine_reverse]

theorem leToU64_reverse (bs : List w8) :
    leToU64 bs.reverse = BitVec.ofNat 64 (PqSphinx.beNat (bs.map UInt8.ofBitVec)) := by
  simp only [leToU64, leToU64Def, combine_reverse]

theorem appendBytes16 (v : w16) :
    ([W8 (uint.Z (v >>> W64 8)), Perennial.zero_val w8]).set (sint.nat (W64 (0 + 1))) (W8 (uint.Z v)) = (PqSphinx.beBytes 2 v.toNat).map UInt8.toBitVec := by
  have hv := v.isLt
  have h1 : sint.nat (W64 (0 + 1)) = 1 := by decide
  rw [h1]
  simp only [List.set_cons_succ, List.set_cons_zero, PqSphinx.beBytes, List.nil_append,
    List.cons_append, List.map_cons, List.map_nil, List.cons.injEq, and_true]
  refine ⟨?_, ?_⟩ <;> apply BitVec.eq_of_toNat_eq <;>
    simp [W8, uint.Z, BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow] <;> omega

theorem appendBytes32 (v : w32) :
    ((([W8 (uint.Z (v >>> W64 24)), Perennial.zero_val w8, Perennial.zero_val w8, Perennial.zero_val w8]).set (sint.nat (W64 (0 + 1))) (W8 (uint.Z (v >>> W64 16)))).set (sint.nat (W64 (0 + 1 + 1))) (W8 (uint.Z (v >>> W64 8)))).set (sint.nat (W64 (0 + 1 + 1 + 1))) (W8 (uint.Z v)) = (PqSphinx.beBytes 4 v.toNat).map UInt8.toBitVec := by
  have hv := v.isLt
  have h1 : sint.nat (W64 (0 + 1)) = 1 := by decide
  have h2 : sint.nat (W64 (0 + 1 + 1)) = 2 := by decide
  have h3 : sint.nat (W64 (0 + 1 + 1 + 1)) = 3 := by decide
  rw [h1, h2, h3]
  simp only [List.set_cons_succ, List.set_cons_zero, PqSphinx.beBytes, List.nil_append,
    List.cons_append, List.map_cons, List.map_nil, List.cons.injEq, and_true]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> apply BitVec.eq_of_toNat_eq <;>
    simp [W8, uint.Z, BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow] <;> omega

theorem appendBytes64 (v : w64) :
    ((((((([W8 (uint.Z (v >>> W64 56)), Perennial.zero_val w8, Perennial.zero_val w8, Perennial.zero_val w8, Perennial.zero_val w8, Perennial.zero_val w8, Perennial.zero_val w8, Perennial.zero_val w8]).set (sint.nat (W64 (0 + 1))) (W8 (uint.Z (v >>> W64 48)))).set (sint.nat (W64 (0 + 1 + 1))) (W8 (uint.Z (v >>> W64 40)))).set (sint.nat (W64 (0 + 1 + 1 + 1))) (W8 (uint.Z (v >>> W64 32)))).set (sint.nat (W64 (0 + 1 + 1 + 1 + 1))) (W8 (uint.Z (v >>> W64 24)))).set (sint.nat (W64 (0 + 1 + 1 + 1 + 1 + 1))) (W8 (uint.Z (v >>> W64 16)))).set (sint.nat (W64 (0 + 1 + 1 + 1 + 1 + 1 + 1))) (W8 (uint.Z (v >>> W64 8)))).set (sint.nat (W64 (0 + 1 + 1 + 1 + 1 + 1 + 1 + 1))) (W8 (uint.Z v)) = (PqSphinx.beBytes 8 v.toNat).map UInt8.toBitVec := by
  have hv := v.isLt
  have h1 : sint.nat (W64 (0 + 1)) = 1 := by decide
  have h2 : sint.nat (W64 (0 + 1 + 1)) = 2 := by decide
  have h3 : sint.nat (W64 (0 + 1 + 1 + 1)) = 3 := by decide
  have h4 : sint.nat (W64 (0 + 1 + 1 + 1 + 1)) = 4 := by decide
  have h5 : sint.nat (W64 (0 + 1 + 1 + 1 + 1 + 1)) = 5 := by decide
  have h6 : sint.nat (W64 (0 + 1 + 1 + 1 + 1 + 1 + 1)) = 6 := by decide
  have h7 : sint.nat (W64 (0 + 1 + 1 + 1 + 1 + 1 + 1 + 1)) = 7 := by decide
  rw [h1, h2, h3, h4, h5, h6, h7]
  simp only [List.set_cons_succ, List.set_cons_zero, PqSphinx.beBytes, List.nil_append,
    List.cons_append, List.map_cons, List.map_nil, List.cons.injEq, and_true]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> apply BitVec.eq_of_toNat_eq <;>
    simp [W8, uint.Z, BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow] <;> omega

section wps
variable [GooseExts] [GooseSemantics] [GooseInterp]
variable [go_gctx : GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [sem : go.Semantics]
variable [package_sem : encoding.binary.Assumptions]

/-- `bigEndian.Uint16`, the value method, from its translated body. -/
theorem bigEndian.wp_Uint16 (be : bigEndian) (b : GoSlice) (bs rem : List w8) (dq : DFrac)
    (Hlen_bs : bs.length = 2) :
    {{ (b ↦*{dq} (bs ++ rem) : IProp GF) }}
      (App (Val (be @!! bigEndian.ty @!! go!"Uint16")) (Val #b))
    {{ RET #(BitVec.ofNat 16 (PqSphinx.beNat (bs.map UInt8.ofBitVec))); b ↦*{dq} (bs ++ rem) }} := by
  obtain ⟨w0, w1, rfl⟩ : ∃ w0 w1, bs = [w0, w1] := by
    match bs, Hlen_bs with
    | [w0, w1], _ => exact ⟨w0, w1, rfl⟩
  wp_start as Hb
  ihave %Hlen := ownSlice_len _ _ _ $$ Hb
  wp_auto
  (try wp_auto)
  idx_if
  wp_apply wp_load_slice_index b _ _ dq w1 (by decide) $$ [Hb] with Hb
  · iframe Hb; ipureintro; rfl
  (try wp_auto)
  idx_if
  wp_apply wp_load_slice_index b _ _ dq w1 (by decide) $$ [Hb] with Hb
  · iframe Hb; ipureintro; rfl
  (try wp_auto)
  idx_if
  wp_apply wp_load_slice_index b _ _ dq w0 (by decide) $$ [Hb] with Hb
  · iframe Hb; ipureintro; rfl
  rw [beNat_2]
  iapply HΦ $$ Hb

/-- `(*bigEndian).Uint16` on the package variable `BigEndian`: load it, call
the value method. The proof is Perennial's `wp_BigEndian_Uint32_of` for the
16-bit width. -/
theorem wp_BigEndian_Uint16 (b : GoSlice) (bs rem : List w8) (dq : DFrac)
    (Hlen : bs.length = 2) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.encoding.binary ∗ b ↦*{dq} (bs ++ rem) }}
      (App (Val ((globalAddr BigEndian) @!! go.GoType.PointerType bigEndian.ty @!! go!"Uint16"))
        (Val #b))
    {{ RET #(BitVec.ofNat 16 (PqSphinx.beNat (bs.map UInt8.ofBitVec))); b ↦*{dq} (bs ++ rem) }} := by
  wp_start as Hb
  ihave #Hpkg : isPkgInit (PROP := IProp GF) pkg_id.encoding.binary $$ []
  · iPkgInit
  ihave #Hinit := isInit_access $$ Hpkg
  icases Hinit with ⟨-, #Hbe, -⟩
  ihave %Hnn := typedPointsto_not_null _ _ _ $$ Hbe
  wp_apply (wp_load_struct_nofields (V := bigEndian) _ Hnn) as -
  wp_apply bigEndian.wp_Uint16 _ b bs rem dq Hlen $$ [$Hb] as Hb
  iapply HΦ $$ Hb

/-- Perennial's `wp_BigEndian_Uint32`, with its result as the model's
`beNat`. -/
theorem wp_BigEndian_Uint32_beNat (b : GoSlice) (bs rem : List w8) (dq : DFrac)
    (Hlen : bs.length = 4) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.encoding.binary ∗ b ↦*{dq} (bs ++ rem) }}
      (App (Val ((globalAddr BigEndian) @!! go.GoType.PointerType bigEndian.ty @!! go!"Uint32"))
        (Val #b))
    {{ RET #(BitVec.ofNat 32 (PqSphinx.beNat (bs.map UInt8.ofBitVec))); b ↦*{dq} (bs ++ rem) }} := by
  rw [← leToU32_reverse]
  exact wp_BigEndian_Uint32 b bs dq rem Hlen

/-- Perennial's `wp_BigEndian_Uint64`, with its result as the model's
`beNat`. -/
theorem wp_BigEndian_Uint64_beNat (b : GoSlice) (bs rem : List w8) (dq : DFrac)
    (Hlen : bs.length = 8) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.encoding.binary ∗ b ↦*{dq} (bs ++ rem) }}
      (App (Val ((globalAddr BigEndian) @!! go.GoType.PointerType bigEndian.ty @!! go!"Uint64"))
        (Val #b))
    {{ RET #(BitVec.ofNat 64 (PqSphinx.beNat (bs.map UInt8.ofBitVec))); b ↦*{dq} (bs ++ rem) }} := by
  rw [← leToU64_reverse]
  exact wp_BigEndian_Uint64 b bs dq rem Hlen

/-- `bigEndian.AppendUint16`, the value method, from its translated body. -/
theorem bigEndian.wp_AppendUint16 (be : bigEndian) (b : GoSlice) (vs : List w8) (v : w16) :
    {{ (b ↦* vs ∗ ownSliceCap w8 b (DFrac.own 1) : IProp GF) }}
      (App (App (Val (be @!! bigEndian.ty @!! go!"AppendUint16")) (Val #b)) (Val #v))
    {{ (s' : GoSlice), RET #s';
        s' ↦* (vs ++ (PqSphinx.beBytes 2 v.toNat).map UInt8.toBitVec) ∗
        ownSliceCap w8 s' (DFrac.own 1) }} := by
  wp_start as ⟨Hb, Hcap⟩
  wp_auto
  wp_apply wp_slice_literal
  isplitr
  · ipureintro; rfl
  iintro %sl ⟨Hsl, -⟩
  wp_auto
  wp_apply wp_slice_append (V := w8) (t := go.byte) b vs _ _ _ $$ [$Hb $Hcap $Hsl]
    as %s' ⟨Hs', Hcap', -⟩
  iapply HΦ
  iframe Hcap'
  rw [appendBytes16]
  iexact Hs'

/-- `bigEndian.AppendUint32`, the value method, from its translated body. -/
theorem bigEndian.wp_AppendUint32 (be : bigEndian) (b : GoSlice) (vs : List w8) (v : w32) :
    {{ (b ↦* vs ∗ ownSliceCap w8 b (DFrac.own 1) : IProp GF) }}
      (App (App (Val (be @!! bigEndian.ty @!! go!"AppendUint32")) (Val #b)) (Val #v))
    {{ (s' : GoSlice), RET #s';
        s' ↦* (vs ++ (PqSphinx.beBytes 4 v.toNat).map UInt8.toBitVec) ∗
        ownSliceCap w8 s' (DFrac.own 1) }} := by
  wp_start as ⟨Hb, Hcap⟩
  wp_auto
  wp_apply wp_slice_literal
  isplitr
  · ipureintro; rfl
  iintro %sl ⟨Hsl, -⟩
  wp_auto
  wp_apply wp_slice_append (V := w8) (t := go.byte) b vs _ _ _ $$ [$Hb $Hcap $Hsl]
    as %s' ⟨Hs', Hcap', -⟩
  iapply HΦ
  iframe Hcap'
  rw [appendBytes32]
  iexact Hs'

/-- `bigEndian.AppendUint64`, the value method, from its translated body. -/
theorem bigEndian.wp_AppendUint64 (be : bigEndian) (b : GoSlice) (vs : List w8) (v : w64) :
    {{ (b ↦* vs ∗ ownSliceCap w8 b (DFrac.own 1) : IProp GF) }}
      (App (App (Val (be @!! bigEndian.ty @!! go!"AppendUint64")) (Val #b)) (Val #v))
    {{ (s' : GoSlice), RET #s';
        s' ↦* (vs ++ (PqSphinx.beBytes 8 v.toNat).map UInt8.toBitVec) ∗
        ownSliceCap w8 s' (DFrac.own 1) }} := by
  wp_start as ⟨Hb, Hcap⟩
  wp_auto
  wp_apply wp_slice_literal
  isplitr
  · ipureintro; rfl
  iintro %sl ⟨Hsl, -⟩
  wp_auto
  wp_apply wp_slice_append (V := w8) (t := go.byte) b vs _ _ _ $$ [$Hb $Hcap $Hsl]
    as %s' ⟨Hs', Hcap', -⟩
  iapply HΦ
  iframe Hcap'
  rw [appendBytes64]
  iexact Hs'

/-- `(*bigEndian).AppendUint16` on the package variable `BigEndian`. -/
theorem wp_BigEndian_AppendUint16 (b : GoSlice) (vs : List w8) (v : w16) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.encoding.binary ∗ b ↦* vs ∗
        ownSliceCap w8 b (DFrac.own 1) }}
      (App (App (Val ((globalAddr BigEndian) @!! go.GoType.PointerType bigEndian.ty @!!
        go!"AppendUint16")) (Val #b)) (Val #v))
    {{ (s' : GoSlice), RET #s';
        s' ↦* (vs ++ (PqSphinx.beBytes 2 v.toNat).map UInt8.toBitVec) ∗
        ownSliceCap w8 s' (DFrac.own 1) }} := by
  wp_start as ⟨Hb, Hcap⟩
  ihave #Hpkg : isPkgInit (PROP := IProp GF) pkg_id.encoding.binary $$ []
  · iPkgInit
  ihave #Hinit := isInit_access $$ Hpkg
  icases Hinit with ⟨-, #Hbe, -⟩
  ihave %Hnn := typedPointsto_not_null _ _ _ $$ Hbe
  wp_apply (wp_load_struct_nofields (V := bigEndian) _ Hnn) as -
  wp_apply bigEndian.wp_AppendUint16 _ b vs v $$ [$Hb $Hcap] as %s' ⟨Hs', Hcap'⟩
  iapply HΦ
  iframe

/-- `(*bigEndian).AppendUint32` on the package variable `BigEndian`. -/
theorem wp_BigEndian_AppendUint32 (b : GoSlice) (vs : List w8) (v : w32) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.encoding.binary ∗ b ↦* vs ∗
        ownSliceCap w8 b (DFrac.own 1) }}
      (App (App (Val ((globalAddr BigEndian) @!! go.GoType.PointerType bigEndian.ty @!!
        go!"AppendUint32")) (Val #b)) (Val #v))
    {{ (s' : GoSlice), RET #s';
        s' ↦* (vs ++ (PqSphinx.beBytes 4 v.toNat).map UInt8.toBitVec) ∗
        ownSliceCap w8 s' (DFrac.own 1) }} := by
  wp_start as ⟨Hb, Hcap⟩
  ihave #Hpkg : isPkgInit (PROP := IProp GF) pkg_id.encoding.binary $$ []
  · iPkgInit
  ihave #Hinit := isInit_access $$ Hpkg
  icases Hinit with ⟨-, #Hbe, -⟩
  ihave %Hnn := typedPointsto_not_null _ _ _ $$ Hbe
  wp_apply (wp_load_struct_nofields (V := bigEndian) _ Hnn) as -
  wp_apply bigEndian.wp_AppendUint32 _ b vs v $$ [$Hb $Hcap] as %s' ⟨Hs', Hcap'⟩
  iapply HΦ
  iframe

/-- `(*bigEndian).AppendUint64` on the package variable `BigEndian`. -/
theorem wp_BigEndian_AppendUint64 (b : GoSlice) (vs : List w8) (v : w64) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.encoding.binary ∗ b ↦* vs ∗
        ownSliceCap w8 b (DFrac.own 1) }}
      (App (App (Val ((globalAddr BigEndian) @!! go.GoType.PointerType bigEndian.ty @!!
        go!"AppendUint64")) (Val #b)) (Val #v))
    {{ (s' : GoSlice), RET #s';
        s' ↦* (vs ++ (PqSphinx.beBytes 8 v.toNat).map UInt8.toBitVec) ∗
        ownSliceCap w8 s' (DFrac.own 1) }} := by
  wp_start as ⟨Hb, Hcap⟩
  ihave #Hpkg : isPkgInit (PROP := IProp GF) pkg_id.encoding.binary $$ []
  · iPkgInit
  ihave #Hinit := isInit_access $$ Hpkg
  icases Hinit with ⟨-, #Hbe, -⟩
  ihave %Hnn := typedPointsto_not_null _ _ _ $$ Hbe
  wp_apply (wp_load_struct_nofields (V := bigEndian) _ Hnn) as -
  wp_apply bigEndian.wp_AppendUint64 _ b vs v $$ [$Hb $Hcap] as %s' ⟨Hs', Hcap'⟩
  iapply HΦ
  iframe

end wps

end encoding.binary

end Perennial
