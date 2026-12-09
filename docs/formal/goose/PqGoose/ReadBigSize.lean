import PqGoose.BigSizeLen

/-!
# The translated `readBigSize` returns the model's `bigSizeDec`

`wpReadBigSize` states, for every byte slice, that the Goose translation of
`readBigSize` in `crypto.go` returns what the Lean model's `bigSizeDec`
returns: the value and the encoded length when the model accepts, and the
error held by `errBigSize` with two zeros when it rejects. It covers the empty
slice, the one-byte form, and the three wide forms with short input, minimal
and non-minimal encodings.

The facts about callees are hypotheses, in the style of btclean's
`LittleEndianUint16Spec`: the three `binary.BigEndian` widths
(`BigEndianUint16Spec` and its siblings), the instance saying a call of
`bigSizeLen` runs its body, and the package variable `errBigSize` holding some
error `e`. None of them is discharged here. The triple is partial correctness,
as every Perennial `wp` triple is.
-/

namespace PqSphinx

/-- The big-endian fold stays below the next power of 256. -/
theorem foldl_beNat_lt (l : List UInt8) (a : Nat) :
    l.foldl (fun acc b => acc * 256 + b.toNat) a < (a + 1) * 256 ^ l.length := by
  induction l generalizing a with
  | nil => simp
  | cons b t ih =>
    simp only [List.foldl_cons, List.length_cons]
    have hb := b.toNat_lt
    have h := ih (a * 256 + b.toNat)
    have : (a * 256 + b.toNat + 1) * 256 ^ t.length ≤ (a + 1) * 256 ^ (t.length + 1) := by
      rw [Nat.pow_succ, Nat.mul_comm (256 ^ t.length) 256, ← Nat.mul_assoc]
      exact Nat.mul_le_mul_right _ (by omega)
    omega

/-- A big-endian number of `n` bytes is below `256 ^ n`. -/
theorem beNat_lt (l : Bytes) : beNat l < 256 ^ l.length := by
  have := foldl_beNat_lt l 0
  simpa [beNat] using this

/-- `bigSizeLen` takes one of four values. -/
theorem bigSizeLen_cases (n : Nat) :
    bigSizeLen n = 1 ∨ bigSizeLen n = 3 ∨ bigSizeLen n = 5 ∨ bigSizeLen n = 9 := by
  unfold bigSizeLen
  split
  · simp
  · split
    · simp
    · split <;> simp

end PqSphinx

namespace Perennial
open Iris Iris.BI Iris.ProgramLogic Iris.Std Iris.ProofMode
open github_com.roasbeef.pq_sphinx

section
variable [GooseExts] [GooseSemantics] [GooseInterp] [GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [go.Semantics]

/-- Go-library assumption: `binary.BigEndian.Uint16(b)`, called through the
package variable as the translation calls it, on a slice whose first two
bytes are `bs`, returns their big-endian value. -/
def BigEndianUint16Spec : Prop :=
  ∀ (b : GoSlice) (bs rem : List w8) (dq : DFrac), bs.length = 2 →
    {{ (b ↦*{dq} (bs ++ rem) : IProp GF) }}
      (App (Val ((globalAddr encoding.binary.BigEndian) @!!
        go.GoType.PointerType encoding.binary.bigEndian.ty @!! go!"Uint16")) (Val #b))
    {{ RET #(BitVec.ofNat 16 (PqSphinx.beNat (bs.map UInt8.ofBitVec))); b ↦*{dq} (bs ++ rem) }}

/-- As `BigEndianUint16Spec`, for four bytes. -/
def BigEndianUint32Spec : Prop :=
  ∀ (b : GoSlice) (bs rem : List w8) (dq : DFrac), bs.length = 4 →
    {{ (b ↦*{dq} (bs ++ rem) : IProp GF) }}
      (App (Val ((globalAddr encoding.binary.BigEndian) @!!
        go.GoType.PointerType encoding.binary.bigEndian.ty @!! go!"Uint32")) (Val #b))
    {{ RET #(BitVec.ofNat 32 (PqSphinx.beNat (bs.map UInt8.ofBitVec))); b ↦*{dq} (bs ++ rem) }}

/-- As `BigEndianUint16Spec`, for eight bytes. -/
def BigEndianUint64Spec : Prop :=
  ∀ (b : GoSlice) (bs rem : List w8) (dq : DFrac), bs.length = 8 →
    {{ (b ↦*{dq} (bs ++ rem) : IProp GF) }}
      (App (Val ((globalAddr encoding.binary.BigEndian) @!!
        go.GoType.PointerType encoding.binary.bigEndian.ty @!! go!"Uint64")) (Val #b))
    {{ RET #(BitVec.ofNat 64 (PqSphinx.beNat (bs.map UInt8.ofBitVec))); b ↦*{dq} (bs ++ rem) }}

/-- The Go result of `readBigSize` that the model's decoder predicts. -/
def readBigSizeRet (bs : List w8) (e : GoInterface) : val :=
  match PqSphinx.bigSizeDec (bs.map UInt8.ofBitVec) with
  | some (v, n) => PairV (PairV #(W64 v) #(W64 n)) #interface.nil
  | none => PairV (PairV #(W64 0) #(W64 0)) #e

/-- The translated `readBigSize` returns what `bigSizeDec` returns: the value
and the length on success, and `errBigSize` on failure. -/
theorem wpReadBigSize [FuncUnfold bigSizeLen [] bigSizeLen.impl]
    (h16 : BigEndianUint16Spec (GF := GF)) (h32 : BigEndianUint32Spec (GF := GF))
    (h64 : BigEndianUint64Spec (GF := GF))
    (b : GoSlice) (bs : List w8) (dq : DFrac) (e : GoInterface) :
    {{ (b ↦*{dq} bs : IProp GF) ∗ globalAddr errBigSize ↦□ e }}
      (App (Val readBigSize.impl) (Val #b))
    {{ RET (readBigSizeRet bs e); b ↦*{dq} bs }} := by
  wp_start as ⟨Hb, #He⟩
  wp_auto
  ihave %Hlen := ownSlice_len $$ Hb
  wp_if_destruct
  · -- The empty slice: `bigSizeDec []` is `none`.
    have Hnil : bs = [] := by
      apply List.eq_nil_of_length_eq_zero
      rw [Hlen.1, Hif]; rfl
    subst Hnil
    have Hret : readBigSizeRet [] e = PairV (PairV #(W64 0) #(W64 0)) #e := by
      simp [readBigSizeRet, PqSphinx.bigSizeDec]
    rw [Hret]
    iapply HΦ $$ Hb
  · obtain ⟨x, rest, rfl⟩ : ∃ x rest, bs = x :: rest := by
      cases bs with
      | nil => exfalso; apply Hif; simp at Hlen; word
      | cons x rest => exact ⟨x, rest, rfl⟩
    have Hb0 : 0 ≤ sint.Z (W64 0) ∧ sint.Z (W64 0) < sint.Z b.len := by
      simp at Hlen; constructor <;> word
    simp only [Hb0]
    wp_apply wp_load_slice_index b (sint.Z (W64 0)) (x :: rest) dq x (by word) $$ [Hb] with Hb
    · iframe; ipureintro; simp
    wp_if_destruct
    · -- The three-byte form, 0xfd.
      wp_if_destruct
      · -- Fewer than three bytes: `bigSizeDec` rejects the input.
        have Hshort : rest.length < 2 := by simp at Hlen; word
        have Hret : readBigSizeRet (W8 253 :: rest) e =
            PairV (PairV #(W64 0) #(W64 0)) #e := by
          simp [readBigSizeRet, PqSphinx.bigSizeDec, Hshort]
        rw [Hret]
        iapply HΦ $$ Hb
      · ihave %Hwf := ownSlice_wf $$ Hb
        have Hrest : 2 ≤ rest.length := by simp at Hlen; word
        have Hsl : 0 ≤ sint.Z (W64 1) ∧ sint.Z (W64 1) ≤ sint.Z b.len ∧
            sint.Z b.len ≤ sint.Z b.cap := ⟨by word, by word, Hwf.2⟩
        simp only [Hsl, _root_.and_self, ↓reduceIte]
        have hsplit := ownSlice_slice (GF := GF) (V := w8) (W64 1) b.len b dq
          (W8 253 :: rest) ⟨by word, by word, Int.le_refl _⟩
        have n1 : sint.nat (W64 1) = 1 := rfl
        have nl : sint.nat b.len = rest.length + 1 := by simp at Hlen; omega
        have j2 : subslice 1 (rest.length + 1) (W8 253 :: rest) = rest := by
          simp [subslice]
        rw [n1, nl, j2] at hsplit
        icases hsplit.1 $$ Hb with ⟨H1, H2, H3⟩
        have Hsplit2 := List.take_append_drop 2 rest
        generalize hr2 : rest.take 2 = r2 at Hsplit2
        generalize hrem : rest.drop 2 = rem at Hsplit2
        have Hr2 : r2.length = 2 := by rw [← hr2]; simp; omega
        subst Hsplit2
        wp_apply h16 _ r2 rem dq Hr2 $$ [$H2] with H2
        generalize hn : PqSphinx.beNat (r2.map UInt8.ofBitVec) = n
        have hlt : n < 65536 := by
          have := PqSphinx.beNat_lt (r2.map UInt8.ofBitVec)
          simp [Hr2] at this; omega
        have hv : W64 (uint.Z (BitVec.ofNat 16 n)) = W64 (n : Int) := by
          simp [uint.Z, Nat.mod_eq_of_lt hlt]
        rw [hv]
        wp_apply wpBigSizeLenCall
        have htn : (W64 (n : Int)).toNat = n := by simp; omega
        rw [htn]
        have hdec : PqSphinx.bigSizeDec ((W8 253 :: (r2 ++ rem)).map UInt8.ofBitVec) =
            if PqSphinx.bigSizeLen n ≠ 3 then none else some (n, 3) := by
          have ht : List.take 2 (r2.map UInt8.ofBitVec ++ rem.map UInt8.ofBitVec) =
              r2.map UInt8.ofBitVec := by
            rw [List.take_append_of_le_length (by simp [Hr2])]
            exact List.take_of_length_le (by simp [Hr2])
          simp [PqSphinx.bigSizeDec, ht, hn, Hr2]
          omega
        rcases PqSphinx.bigSizeLen_cases n with hc | hc | hc | hc
        all_goals
          rw [hc]
          wp_auto
          ihave Hb := hsplit.2 $$ [H1 H2 H3]
          · iframe
          unfold readBigSizeRet
          rw [hdec, hc]
          simp
          iapply HΦ $$ Hb
    · wp_if_destruct
      · -- The five-byte form, 0xfe.
        wp_if_destruct
        · -- Fewer than 5 bytes: `bigSizeDec` rejects the input.
          have Hshort : rest.length < 4 := by simp at Hlen; word
          have Hret : readBigSizeRet (W8 254 :: rest) e =
              PairV (PairV #(W64 0) #(W64 0)) #e := by
            have hk : UInt8.ofBitVec (W8 254) = 254 := rfl
            simp only [readBigSizeRet, List.map_cons, hk]
            simp [PqSphinx.bigSizeDec, Hshort]
          rw [Hret]
          iapply HΦ $$ Hb
        · ihave %Hwf := ownSlice_wf $$ Hb
          have Hrest : 4 ≤ rest.length := by simp at Hlen; word
          have Hsl : 0 ≤ sint.Z (W64 1) ∧ sint.Z (W64 1) ≤ sint.Z b.len ∧
              sint.Z b.len ≤ sint.Z b.cap := ⟨by word, by word, Hwf.2⟩
          simp only [Hsl, _root_.and_self, ↓reduceIte]
          have hsplit := ownSlice_slice (GF := GF) (V := w8) (W64 1) b.len b dq
            (W8 254 :: rest) ⟨by word, by word, Int.le_refl _⟩
          have n1 : sint.nat (W64 1) = 1 := rfl
          have nl : sint.nat b.len = rest.length + 1 := by simp at Hlen; omega
          have j2 : subslice 1 (rest.length + 1) (W8 254 :: rest) = rest := by
            simp [subslice]
          rw [n1, nl, j2] at hsplit
          icases hsplit.1 $$ Hb with ⟨H1, H2, H3⟩
          have Hsplit2 := List.take_append_drop 4 rest
          generalize hr2 : rest.take 4 = r2 at Hsplit2
          generalize hrem : rest.drop 4 = rem at Hsplit2
          have Hr2 : r2.length = 4 := by rw [← hr2]; simp; omega
          subst Hsplit2
          wp_apply h32 _ r2 rem dq Hr2 $$ [$H2] with H2
          generalize hn : PqSphinx.beNat (r2.map UInt8.ofBitVec) = n
          have hlt : n < 4294967296 := by
            have := PqSphinx.beNat_lt (r2.map UInt8.ofBitVec)
            simp [Hr2] at this; omega
          have hv : W64 (uint.Z (BitVec.ofNat 32 n)) = W64 (n : Int) := by
            simp [uint.Z, Nat.mod_eq_of_lt hlt]
          rw [hv]
          wp_apply wpBigSizeLenCall
          have htn : (W64 (n : Int)).toNat = n := by simp; omega
          rw [htn]
          have hdec : PqSphinx.bigSizeDec ((W8 254 :: (r2 ++ rem)).map UInt8.ofBitVec) =
              if PqSphinx.bigSizeLen n ≠ 5 then none else some (n, 5) := by
            have ht : List.take 4 (r2.map UInt8.ofBitVec ++ rem.map UInt8.ofBitVec) =
                r2.map UInt8.ofBitVec := by
              rw [List.take_append_of_le_length (by simp [Hr2])]
              exact List.take_of_length_le (by simp [Hr2])
            have hk : UInt8.ofBitVec (W8 254) = 254 := rfl
            simp only [List.map_cons, hk]
            simp [PqSphinx.bigSizeDec, ht, hn, Hr2]
            omega
          rcases PqSphinx.bigSizeLen_cases n with hc | hc | hc | hc
          all_goals
            rw [hc]
            wp_auto
            ihave Hb := hsplit.2 $$ [H1 H2 H3]
            · iframe
            unfold readBigSizeRet
            rw [hdec, hc]
            simp
            iapply HΦ $$ Hb
      · wp_if_destruct
        · -- The nine-byte form, 0xff.
          wp_if_destruct
          · -- Fewer than 9 bytes: `bigSizeDec` rejects the input.
            have Hshort : rest.length < 8 := by simp at Hlen; word
            have Hret : readBigSizeRet (W8 255 :: rest) e =
                PairV (PairV #(W64 0) #(W64 0)) #e := by
              have hk : UInt8.ofBitVec (W8 255) = 255 := rfl
              simp only [readBigSizeRet, List.map_cons, hk]
              simp [PqSphinx.bigSizeDec, Hshort]
            rw [Hret]
            iapply HΦ $$ Hb
          · ihave %Hwf := ownSlice_wf $$ Hb
            have Hrest : 8 ≤ rest.length := by simp at Hlen; word
            have Hsl : 0 ≤ sint.Z (W64 1) ∧ sint.Z (W64 1) ≤ sint.Z b.len ∧
                sint.Z b.len ≤ sint.Z b.cap := ⟨by word, by word, Hwf.2⟩
            simp only [Hsl, _root_.and_self, ↓reduceIte]
            have hsplit := ownSlice_slice (GF := GF) (V := w8) (W64 1) b.len b dq
              (W8 255 :: rest) ⟨by word, by word, Int.le_refl _⟩
            have n1 : sint.nat (W64 1) = 1 := rfl
            have nl : sint.nat b.len = rest.length + 1 := by simp at Hlen; omega
            have j2 : subslice 1 (rest.length + 1) (W8 255 :: rest) = rest := by
              simp [subslice]
            rw [n1, nl, j2] at hsplit
            icases hsplit.1 $$ Hb with ⟨H1, H2, H3⟩
            have Hsplit2 := List.take_append_drop 8 rest
            generalize hr2 : rest.take 8 = r2 at Hsplit2
            generalize hrem : rest.drop 8 = rem at Hsplit2
            have Hr2 : r2.length = 8 := by rw [← hr2]; simp; omega
            subst Hsplit2
            wp_apply h64 _ r2 rem dq Hr2 $$ [$H2] with H2
            generalize hn : PqSphinx.beNat (r2.map UInt8.ofBitVec) = n
            have hlt : n < 18446744073709551616 := by
              have := PqSphinx.beNat_lt (r2.map UInt8.ofBitVec)
              simp [Hr2] at this; omega
            have hv : BitVec.ofNat 64 n = W64 (n : Int) := by
              simp [W64]
            rw [hv]
            wp_apply wpBigSizeLenCall
            have htn : (W64 (n : Int)).toNat = n := by simp; omega
            rw [htn]
            have hdec : PqSphinx.bigSizeDec ((W8 255 :: (r2 ++ rem)).map UInt8.ofBitVec) =
                if PqSphinx.bigSizeLen n ≠ 9 then none else some (n, 9) := by
              have ht : List.take 8 (r2.map UInt8.ofBitVec ++ rem.map UInt8.ofBitVec) =
                  r2.map UInt8.ofBitVec := by
                rw [List.take_append_of_le_length (by simp [Hr2])]
                exact List.take_of_length_le (by simp [Hr2])
              have hk : UInt8.ofBitVec (W8 255) = 255 := rfl
              simp only [List.map_cons, hk]
              simp [PqSphinx.bigSizeDec, ht, hn, Hr2]
              omega
            rcases PqSphinx.bigSizeLen_cases n with hc | hc | hc | hc
            all_goals
              rw [hc]
              wp_auto
              ihave Hb := hsplit.2 $$ [H1 H2 H3]
              · iframe
              unfold readBigSizeRet
              rw [hdec, hc]
              simp
              iapply HΦ $$ Hb
        · -- The one-byte form.
          simp only [Hb0, _root_.and_self, ↓reduceIte]
          wp_apply wp_load_slice_index b (sint.Z (W64 0)) (x :: rest) dq x (by word) $$ [Hb] with Hb
          · iframe; ipureintro; simp
          wp_apply wpBigSizeLenCall
          -- A byte other than 0xfd, 0xfe and 0xff is below 0xfd.
          have Hx : x.toNat < 253 := by
            rename_i h253 h254
            have ne : ∀ k : Nat, k < 256 → ¬x = W8 k → x.toNat ≠ k := by
              intro k hk h heq
              apply h
              apply BitVec.eq_of_toNat_eq
              simp [W8, heq]
              omega
            have := ne 253 (by omega) h253
            have := ne 254 (by omega) h254
            have := ne 255 (by omega) Hif
            have := x.isLt
            omega
          have Hlen1 : PqSphinx.bigSizeLen (BitVec.toNat (W64 (uint.Z x))) = 1 :=
            PqSphinx.bigSizeLen_one _ (by simp [uint.Z]; omega)
          rw [Hlen1]
          wp_auto
          have Hret : readBigSizeRet (x :: rest) e =
              PairV (PairV #(W64 (uint.Z x)) #(W64 1)) #interface.nil := by
            have hne : ∀ c : UInt8, 253 ≤ c.toNat → UInt8.ofBitVec x ≠ c := by
              intro c hc h
              subst h
              simp at hc
              omega
            have hb : (UInt8.ofBitVec x).toNat = x.toNat := rfl
            simp [readBigSizeRet, PqSphinx.bigSizeDec, hb, PqSphinx.bigSizeLen, Hx,
              hne 253 (by decide), hne 254 (by decide), hne 255 (by decide)]
          rw [Hret]
          iapply HΦ $$ Hb

end
end Perennial
