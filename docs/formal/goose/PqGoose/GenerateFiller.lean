import PqGoose.XorBytes
import PqGoose.FrameSize

/-!
# The translated `generateFiller` returns the model's `filler`

`generateFiller` calls two functions whose bodies are not translated:
`deriveKey`, an HMAC-SHA256 key derivation, and `keystream`, a ChaCha20
stream. Their behaviour is taken as two contracts in the style of btclean's
crypto boundary: named `Prop`s, passed to the theorem as hypotheses and never
asserted as axioms. `DeriveKeyContract K` says `deriveKey(label, &ss)` returns
`K label ss` for an abstract key schedule `K`, and `KeystreamContract KS` says
`keystream(key, n)` returns the first `n` bytes of the abstract keystream
`KS key`. Nothing is assumed about `K` or `KS`, so the theorem holds for any
key schedule and any stream, as the model's theorems do.

`fillerGo` is the model's `filler` written over the pairs of a keystream and
a frame length that the Go loop sees, and `filler_eq_fillerGo` shows the two
agree. `wpGenerateFiller` states the Go triple against `fillerGo`, and
`wpGenerateFiller_model` restates it against `filler` for a route whose
frame lengths and keystreams are the Go arguments.
-/

set_option linter.unusedSectionVars false

namespace PqSphinx

/-- `filler` over the (keystream, frame length) pairs of the hops. -/
def fillerGo (R : Nat) (steps : List (Keystream × Nat)) : Bytes :=
  steps.foldl (fun φ st => xorKs st.1 (R - φ.length) (φ ++ zeros st.2)) []

theorem filler_eq_fillerGo (g : Geometry) (hs : List Hop) :
    filler g hs = fillerGo g.R (hs.map fun h => (h.ks, frameLen g h false)) := by
  simp only [filler, fillerGo, List.foldl_map]
  rfl

theorem fillerGo_append (R : Nat) (steps : List (Keystream × Nat)) (st : Keystream × Nat) :
    fillerGo R (steps ++ [st]) =
      xorKs st.1 (R - (fillerGo R steps).length) (fillerGo R steps ++ zeros st.2) := by
  simp [fillerGo, List.foldl_append]

theorem length_foldl_filler (R : Nat) (steps : List (Keystream × Nat)) (acc : Bytes) :
    (steps.foldl (fun φ st => xorKs st.1 (R - φ.length) (φ ++ zeros st.2)) acc).length =
      acc.length + (steps.map Prod.snd).sum := by
  induction steps generalizing acc with
  | nil => simp
  | cons st rest ih =>
    rw [List.foldl_cons, ih]
    simp [zeros]
    omega

theorem length_fillerGo (R : Nat) (steps : List (Keystream × Nat)) :
    (fillerGo R steps).length = (steps.map Prod.snd).sum := by
  simp [fillerGo, length_foldl_filler]

theorem getElem_le_sum (l : List Nat) (i : Nat) (h : i < l.length) : l[i] ≤ l.sum := by
  induction l generalizing i with
  | nil => simp at h
  | cons x t ih =>
    cases i with
    | zero => simp
    | succ i => simp only [List.getElem_cons_succ, List.sum_cons]; have := ih i (by simpa using h); omega

theorem sum_take_le (l : List Nat) (k : Nat) : (l.take k).sum ≤ l.sum := by
  induction l generalizing k with
  | nil => simp
  | cons x t ih =>
    cases k with
    | zero => simp
    | succ k => simp only [List.take_succ_cons, List.sum_cons]; have := ih k; omega

theorem map_snd_zipWith {α : Type} (g : α → Keystream) (xs : List α) (l : List Nat)
    (h : l.length ≤ xs.length) :
    (List.zipWith (fun x f => (g x, f)) xs l).map Prod.snd = l := by
  induction l generalizing xs with
  | nil => simp
  | cons f t ih =>
    cases xs with
    | nil => simp at h
    | cons x xs => simp [ih xs (by simpa using h)]

end PqSphinx

namespace Perennial
open Iris Iris.BI Iris.ProgramLogic Iris.Std Iris.ProofMode
open github_com.roasbeef.pq_sphinx

/-- The bytes `off, ..., off + n - 1` of a keystream, as Go bytes. -/
def ksBytes (ks : PqSphinx.Keystream) (off n : Nat) : List w8 :=
  (List.range n).map fun j => (ks (off + j)).toBitVec

/-- One iteration of the Go loop, on lists: XORing the stream from `start`
into the filler extended with zeros is the model's step. -/
theorem xorInto_step (ks : PqSphinx.Keystream) (φ : PqSphinx.Bytes) (R f : Nat)
    (hfit : φ.length ≤ R) :
    xorInto (φ.map UInt8.toBitVec ++ List.replicate f (W8 0))
        (subslice (R - φ.length) (R + f) (ksBytes ks 0 (R + f))) =
      (PqSphinx.xorKs ks (R - φ.length) (φ ++ PqSphinx.zeros f)).map UInt8.toBitVec := by
  apply List.ext_getElem
  · simp [subslice, ksBytes, PqSphinx.zeros]
  · intro i h1 h2
    have hi : i < φ.length + f := by simpa using h1
    have hs : i < (subslice (R - φ.length) (R + f) (ksBytes ks 0 (R + f))).length := by
      simp [subslice, ksBytes]; omega
    simp only [xorInto, List.getElem_mapIdx, hs, ↓reduceDIte, List.getElem_map,
      PqSphinx.getElem_xorKs, UInt8.toBitVec_xor]
    congr 1
    · by_cases hφ : i < φ.length
      · simp [List.getElem_append_left (by simpa using hφ), hφ]
      · have h0 : (φ ++ List.replicate f (0 : UInt8))[i]'(by simp; omega) = 0 := by
          rw [List.getElem_append_right (by omega)]; simp
        rw [List.getElem_append_right (by simp; omega)]
        simp [PqSphinx.zeros, W8, h0]
    · simp [subslice, ksBytes]

section
variable [GooseExts] [GooseSemantics] [GooseInterp] [GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [go.Semantics]

/-- Contract for `deriveKey`, whose body (HMAC-SHA256) is not translated: a
call with a label and a pointer to a shared secret returns `K label ss` and
leaves the secret unchanged. `K` is an arbitrary key schedule. -/
def DeriveKeyContract (K : GoString → GoArray w8 32 → GoArray w8 32) : Prop :=
  ∀ (label : GoString) (l : Loc) (ss : GoArray w8 32) (dq : DFrac),
    {{ (l ↦{dq} ss : IProp GF) }}
      (App (App (Val (@! deriveKey)) (Val #label)) (Val #l))
    {{ RET #(K label ss); l ↦{dq} ss }}

/-- Contract for `keystream`, whose body (ChaCha20) is not translated: a call
with a key and a length `n` returns a fresh slice holding the first `n` bytes
of the keystream `KS key`. `KS` is an arbitrary map from keys to streams. -/
def KeystreamContract (KS : GoArray w8 32 → PqSphinx.Keystream) : Prop :=
  ∀ (key : GoArray w8 32) (n : w64), 0 ≤ sint.Z n →
    {{ (True : IProp GF) }}
      (App (App (Val (@! keystream)) (Val #key)) (Val #n))
    {{ (s : GoSlice), RET #s; s ↦* ksBytes (KS key) 0 (sint.nat n) ∗
        ownSliceCap w8 s (DFrac.own 1) }}

/-- The (keystream, frame length) pair of each hop the Go loop visits: every
hop but the last. -/
def fillerSteps (K : GoString → GoArray w8 32 → GoArray w8 32)
    (KS : GoArray w8 32 → PqSphinx.Keystream) (ss : List (GoArray w8 32)) (fs : List Nat) :
    List (PqSphinx.Keystream × Nat) :=
  List.zipWith (fun x f => (KS (K go!"rho" x), f)) ss fs.dropLast

/-- `generateFiller(R, frameSizes, secrets)` returns the model's filler over
the hops before the last, given the two contracts. The frame sizes of the
hops before the last must fit in `R`, as `NewPacket`'s route check ensures,
and the sizes are bounded so that no Go `int` overflows. -/
theorem wpGenerateFiller [github_com.roasbeef.pq_sphinx.Assumptions]
    (K : GoString → GoArray w8 32 → GoArray w8 32) (KS : GoArray w8 32 → PqSphinx.Keystream)
    (hK : DeriveKeyContract (GF := GF) K) (hKS : KeystreamContract (GF := GF) KS)
    (R : Nat) (fsl ssl : GoSlice) (fs : List Nat) (ss : List (GoArray w8 32))
    (dqf dqs : DFrac)
    (hss : fs.length ≤ ss.length + 1) (hfit : fs.dropLast.sum ≤ R)
    (hbound : R + fs.sum < 2 ^ 62) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ∗
        fsl ↦*{dqf} (fs.map fun n : Nat => W64 (n : Int)) ∗ ssl ↦*{dqs} ss }}
      (App (App (App (Val (@! generateFiller)) (Val #(W64 R))) (Val #fsl)) (Val #ssl))
    {{ (s : GoSlice), RET #s;
        s ↦* (PqSphinx.fillerGo R (fillerSteps K KS ss fs)).map UInt8.toBitVec ∗
        ownSliceCap w8 s (DFrac.own 1) ∗
        fsl ↦*{dqf} (fs.map fun n : Nat => W64 (n : Int)) ∗ ssl ↦*{dqs} ss }} := by
  wp_start as ⟨Hfs, Hss⟩
  ihave %Hfslen := ownSlice_len _ _ _ $$ Hfs
  ihave %Hsslen := ownSlice_len _ _ _ $$ Hss
  wp_auto
  ihave Hfl0 : (slice.nil ↦* ([] : List w8) : IProp GF) $$ []
  · iapply ownSlice_nil
  ihave Hcap0 : ownSliceCap (GF := GF) w8 slice.nil (DFrac.own 1) $$ []
  · iapply ownSliceCap_nil
  ihave HI : (∃ (k : Nat) (fl : GoSlice),
      "i" ∷ i_ptr ↦ W64 (k : Int) ∗ "filler" ∷ filler_ptr ↦ fl ∗
      "Hfl" ∷ fl ↦* (PqSphinx.fillerGo R ((fillerSteps K KS ss fs).take k)).map UInt8.toBitVec ∗
      "Hcap" ∷ ownSliceCap w8 fl (DFrac.own 1) ∗
      "%Hk" ∷ ⌜k ≤ (fillerSteps K KS ss fs).length⌝ : IProp GF) $$ [i filler Hfl0 Hcap0]
  · iexists 0, slice.nil
    iframe
    ipureintro; omega
  have HL : (fillerSteps K KS ss fs).length = fs.length - 1 := by
    simp [fillerSteps]; omega
  have Hfsn : sint.nat fsl.len = fs.length := by simpa using Hfslen.1.symm
  have HfsZ : sint.Z fsl.len = fs.length := by
    have h : sint.nat fsl.len = (sint.Z fsl.len).toNat := rfl
    have := Hfslen.2
    omega
  have Hfs63 : sint.Z fsl.len < 2 ^ 63 := by word
  wp_for HI
  ihave %Hfllen := ownSlice_len _ _ _ $$ Hfl
  have Hk63 : sint.Z (W64 (k : Int)) = k := by
    have : (k : Int) < 2 ^ 63 := by omega
    word
  have Hlen1 : sint.Z (fsl.len - W64 1) = sint.Z fsl.len - 1 := by word
  wp_if_destruct
  · have HkL : k < (fillerSteps K KS ss fs).length := by omega
    wp_pures
    have HkF : k < fs.length := by omega
    have HkS : k < ss.length := by
      simp only [fillerSteps, List.length_zipWith, List.length_dropLast] at HkL; omega
    have Hfsb : 0 ≤ sint.Z (W64 (k : Int)) ∧ sint.Z (W64 (k : Int)) < sint.Z fsl.len := by
      omega
    simp only [Hfsb, _root_.and_self, ↓reduceIte]
    wp_apply wp_load_slice_index fsl (sint.Z (W64 (k : Int))) _ dqf (W64 (fs[k] : Int))
      (by omega) $$ [Hfs] as Hfs
    · iframe; ipureintro
      rw [Hk63]; simp [HkF]
    have Hfk : fs[k] ≤ fs.sum := PqSphinx.getElem_le_sum fs k HkF
    have Hfk63 : sint.Z (W64 (fs[k] : Int)) = fs[k] := by
      have : (fs[k] : Int) < 2 ^ 63 := by omega
      word
    wp_apply wp_slice_make2 (V := w8) (t := go.byte) as %ms ⟨Hms, Hmscap⟩
    · ipureintro; omega
    wp_apply wp_slice_append (V := w8) (t := go.byte) fl _ ms _ _ $$ [$Hfl $Hcap $Hms]
      as %s1 ⟨Hs1, Hcap1, -⟩
    have HssZ : sint.Z ssl.len = ss.length := by
      have h : sint.nat ssl.len = (sint.Z ssl.len).toNat := rfl
      have := Hsslen.2
      omega
    have Hssb : 0 ≤ sint.Z (W64 (k : Int)) ∧ sint.Z (W64 (k : Int)) < sint.Z ssl.len := by
      omega
    simp only [Hssb, _root_.and_self, ↓reduceIte]
    icases ownSlice_elem_acc (sint.Z (W64 (k : Int))) ss[k] ssl dqs ss (by omega)
      (by rw [Hk63]; simp [HkS]) $$ Hss with ⟨Hel, Hss⟩
    wp_apply hK go!"rho" _ ss[k] dqs $$ [$Hel] as Hel
    ihave Hss := Hss $$ Hel
    rw [Hk63, Int.toNat_natCast, List.set_getElem_self]
    have Hfsb' : 0 ≤ (k : Int) ∧ (k : Int) < sint.Z fsl.len := by omega
    simp only [Hfsb', _root_.and_self, ↓reduceIte]
    wp_apply wp_load_slice_index fsl (k : Int) _ dqf (W64 (fs[k] : Int)) (by omega) $$ [Hfs]
      as Hfs
    · iframe; ipureintro
      simp [HkF]
    have Hn63 : sint.Z (W64 (R : Int) + W64 (fs[k] : Int)) = R + fs[k] := by
      have : (R : Int) + fs[k] < 2 ^ 62 := by omega
      word
    wp_apply hKS _ (W64 (R : Int) + W64 (fs[k] : Int)) (by omega) as %st ⟨Hst, -⟩
    ihave %Hstlen := ownSlice_len _ _ _ $$ Hst
    ihave %Hstwf := ownSlice_wf _ _ _ $$ Hst
    -- The filler so far fits in the routing info.
    have Hsnd : (fillerSteps K KS ss fs).map Prod.snd = fs.dropLast :=
      PqSphinx.map_snd_zipWith _ ss fs.dropLast (by simp; omega)
    have Hφ : (PqSphinx.fillerGo R ((fillerSteps K KS ss fs).take k)).length ≤ R := by
      rw [PqSphinx.length_fillerGo, List.map_take, Hsnd]
      have := PqSphinx.sum_take_le fs.dropLast k
      omega
    generalize hφ : PqSphinx.fillerGo R ((fillerSteps K KS ss fs).take k) = φ at Hφ Hfllen ⊢
    have HflZ : sint.Z fl.len = φ.length := by
      have h : sint.nat fl.len = (sint.Z fl.len).toNat := rfl
      have := Hfllen.2
      simp only [List.length_map] at Hfllen
      omega
    have HnN : sint.nat (W64 (R : Int) + W64 (fs[k] : Int)) = R + fs[k] := by
      have h : sint.nat (W64 (R : Int) + W64 (fs[k] : Int)) =
          (sint.Z (W64 (R : Int) + W64 (fs[k] : Int))).toNat := rfl
      omega
    have HstZ : sint.Z st.len = R + fs[k] := by
      have h : sint.nat st.len = (sint.Z st.len).toNat := rfl
      have := Hstlen.2
      simp only [ksBytes, List.length_map, List.length_range, HnN] at Hstlen
      omega
    have Hstart : sint.Z (W64 (R : Int) - fl.len) = R - φ.length := by
      have : sint.Z fl.len < 2 ^ 62 := by omega
      have : (R : Int) < 2 ^ 62 := by omega
      word
    have Hsb : 0 ≤ sint.Z (W64 (R : Int) - fl.len) ∧
        sint.Z (W64 (R : Int) - fl.len) ≤ sint.Z st.len ∧ sint.Z st.len ≤ sint.Z st.cap :=
      ⟨by omega, by omega, Hstwf.2⟩
    simp only [Hsb, _root_.and_self, ↓reduceIte]
    have hsplit := ownSlice_slice (GF := GF) (V := w8) (W64 (R : Int) - fl.len) st.len st
      (DFrac.own 1) (ksBytes (KS (K go!"rho" ss[k])) 0 (sint.nat (W64 (R : Int) + W64 (fs[k] : Int))))
      ⟨Hsb.1, Hsb.2.1, Int.le_refl _⟩
    icases hsplit.1 $$ Hst with ⟨-, Hsub, -⟩
    have HfN : sint.nat (W64 (fs[k] : Int)) = fs[k] := by
      have h : sint.nat (W64 (fs[k] : Int)) = (sint.Z (W64 (fs[k] : Int))).toNat := rfl
      omega
    have HstartN : sint.nat (W64 (R : Int) - fl.len) = R - φ.length := by
      have h : sint.nat (W64 (R : Int) - fl.len) = (sint.Z (W64 (R : Int) - fl.len)).toNat := rfl
      omega
    have HstN : sint.nat st.len = R + fs[k] := by
      have h : sint.nat st.len = (sint.Z st.len).toNat := rfl
      omega
    have Hzero : (zero_val w8) = W8 0 := rfl
    rw [HfN, HnN, HstartN, HstN, Hzero]
    wp_apply wpXorBytes s1 _ _ _ _ (by simp [subslice, ksBytes]; omega) $$ [$Hs1 $Hsub]
      as ⟨Hs1, -⟩
    rw [xorInto_step _ φ R fs[k] Hφ]
    have Hstep : (fillerSteps K KS ss fs)[k] = (KS (K go!"rho" ss[k]), fs[k]) := by
      simp [fillerSteps, List.getElem_dropLast]
    have Hnext : PqSphinx.fillerGo R ((fillerSteps K KS ss fs).take (k + 1)) =
        PqSphinx.xorKs (KS (K go!"rho" ss[k])) (R - φ.length) (φ ++ PqSphinx.zeros fs[k]) := by
      rw [List.take_add_one, List.getElem?_eq_getElem HkL, Hstep, Option.toList_some,
        PqSphinx.fillerGo_append, hφ]
    have Hinc : W64 (k : Int) + W64 1 = W64 ((k + 1 : Nat) : Int) := by
      apply BitVec.eq_of_toNat_eq
      simp [W64, BitVec.toNat_add]
      omega
    wp_for_post
    iframe
    iexists k + 1, s1
    rw [Hnext, Hinc]
    iframe
    ipureintro
    omega
  · have HkL : k = (fillerSteps K KS ss fs).length := by omega
    rw [HkL, List.take_length]
    iapply HΦ
    iframe

/-- `wpGenerateFiller` against the model's `filler`: for hops `hs` (every hop
of the route but the last) whose keystreams are the streams the contracts
give for the Go secrets and whose forwarding frame lengths are the Go frame
sizes, `generateFiller` returns `filler g hs`. -/
theorem wpGenerateFiller_model [github_com.roasbeef.pq_sphinx.Assumptions]
    (K : GoString → GoArray w8 32 → GoArray w8 32) (KS : GoArray w8 32 → PqSphinx.Keystream)
    (hK : DeriveKeyContract (GF := GF) K) (hKS : KeystreamContract (GF := GF) KS)
    (g : PqSphinx.Geometry) (hs : List PqSphinx.Hop)
    (fsl ssl : GoSlice) (fs : List Nat) (ss : List (GoArray w8 32)) (dqf dqs : DFrac)
    (hsteps : fillerSteps K KS ss fs = hs.map fun h => (h.ks, PqSphinx.frameLen g h false))
    (hss : fs.length ≤ ss.length + 1) (hfit : fs.dropLast.sum ≤ g.R)
    (hbound : g.R + fs.sum < 2 ^ 62) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ∗
        fsl ↦*{dqf} (fs.map fun n : Nat => W64 (n : Int)) ∗ ssl ↦*{dqs} ss }}
      (App (App (App (Val (@! generateFiller)) (Val #(W64 (g.R : Int)))) (Val #fsl)) (Val #ssl))
    {{ (s : GoSlice), RET #s;
        s ↦* (PqSphinx.filler g hs).map UInt8.toBitVec ∗
        ownSliceCap w8 s (DFrac.own 1) ∗
        fsl ↦*{dqf} (fs.map fun n : Nat => W64 (n : Int)) ∗ ssl ↦*{dqs} ss }} := by
  rw [PqSphinx.filler_eq_fillerGo, ← hsteps]
  exact wpGenerateFiller K KS hK hKS g.R fsl ssl fs ss dqf dqs hss hfit hbound

end

end Perennial
