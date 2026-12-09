import PqGoose.Contracts
import PqGoose.ReadBigSize
import Perennial.Proof.errors.Results
import Perennial.Proof.fmt.Results

/-!
# The translated `Process` computes the model's `peel`

`wpProcess` is the headline: the Goose translation of `Process` in
`process.go` returns what the Lean model's `peel` returns, on every path,
under the contracts of `Contracts.lean`. It is proved in two steps.
`wpProcess_bytes` proves the translated code against `processGo`, which is
`Process` written as a function in the order the Go code computes it, and
`processGo_eq_model` with `peelGo_eq_peel` (in `PeelBytes.lean`) identifies
that function with the model.

`Process` does not consult a replay log. It returns the replay tag, and the
caller (`Router`, not translated) is what looks the tag up. So no replay-log
contract appears here.

The last section states the `NewPacket` triple as a `Prop` and proves nothing
about it.
-/

set_option linter.unusedSectionVars false

namespace Perennial
open Iris Iris.BI Iris.ProgramLogic Iris.Std Iris.ProofMode
open github_com.roasbeef.pq_sphinx

/-- What `Process` returns, as a function: `none` for every rejection, and
otherwise the shared secret and what `peelGo` gives for it. The checks are in
the order `process.go` makes them. -/
def processGo (valid verOk : Bool) (R C : Nat) (dec : Option (GoArray w8 32))
    (ksOf : GoArray w8 32 → PqSphinx.Keystream)
    (macOf : GoArray w8 32 → PqSphinx.Bytes → PqSphinx.Bytes → PqSphinx.Bytes)
    (p : PqSphinx.Packet) : Option (GoArray w8 32 × PqSphinx.Peeled) :=
  if valid = false ∨ verOk = false then none
  else if p.ct.length ≠ C ∨ p.ri.length ≠ R then none
  else match dec with
    | none => none
    | some ss => (PqSphinx.peelGo R C (ksOf ss) (macOf ss) p).map fun r => (ss, r)

/-- Once the parameters, the version and the two sizes pass and decapsulation
succeeds, `processGo` is `peelGo` with the secret attached. -/
theorem processGo_some (R C : Nat) (ss : GoArray w8 32)
    (ksOf : GoArray w8 32 → PqSphinx.Keystream)
    (macOf : GoArray w8 32 → PqSphinx.Bytes → PqSphinx.Bytes → PqSphinx.Bytes)
    (p : PqSphinx.Packet) (hC : p.ct.length = C) (hR : p.ri.length = R) :
    processGo true true R C (some ss) ksOf macOf p =
      (PqSphinx.peelGo R C (ksOf ss) (macOf ss) p).map fun r => (ss, r) := by
  simp only [processGo, hC, hR, Bool.true_eq_false, _root_.or_self, ↓reduceIte, ne_eq,
    not_true_eq_false]

theorem map_ofBitVec_toBitVec (l : PqSphinx.Bytes) :
    (l.map UInt8.toBitVec).map UInt8.ofBitVec = l := by
  have e : (UInt8.ofBitVec ∘ UInt8.toBitVec) = id := by funext x; rfl
  simp [e]

theorem map_ofBitVec_inj {a b : List w8} (h : a.map UInt8.ofBitVec = b.map UInt8.ofBitVec) :
    a = b := by
  have := congrArg (List.map UInt8.toBitVec) h
  have e : (UInt8.toBitVec ∘ UInt8.ofBitVec) = id := by funext x; rfl
  simpa [e] using this

/-- The Go zero array is the model's 32 zero bytes. -/
theorem arr32_zero_iff (nh : PqSphinx.Bytes) :
    array.mk 32 (nh.map UInt8.toBitVec) = zero_val (GoArray w8 32) ↔ nh = PqSphinx.zeros 32 := by
  have hz : zero_val (GoArray w8 32) = array.mk 32 ((PqSphinx.zeros 32).map UInt8.toBitVec) := by
    rfl
  rw [hz]
  constructor
  · intro h
    have h2 : nh.map UInt8.toBitVec = (PqSphinx.zeros 32).map UInt8.toBitVec := by
      injection h
    have h3 := congrArg (List.map UInt8.ofBitVec) h2
    rwa [map_ofBitVec_toBitVec, map_ofBitVec_toBitVec] at h3
  · intro h; rw [h]

theorem map_subslice (a b : Nat) (l : PqSphinx.Bytes) :
    subslice a b (l.map UInt8.toBitVec) = (subslice a b l).map UInt8.toBitVec := by
  simp [subslice, List.map_take, List.map_drop]

noncomputable section
variable [GooseExts] [GooseSemantics] [GooseInterp] [GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [go.Semantics]

/-- The heap a successful `Process` returns: the `Processed` struct at `r`
with its payload, and for a forwarding hop the next packet with its
ciphertext and routing info, each a freshly allocated slice. -/
def ownProcessed (r : Loc) (ss tag : GoArray w8 32) (ver : w8) : PqSphinx.Peeled → IProp GF
  | .final pl => iprop(∃ sl : GoSlice,
      r ↦ Processed.mk sl null ss tag ∗ sl ↦* pl.map UInt8.toBitVec)
  | .forward pl nx => iprop(∃ (sl csl rsl : GoSlice) (n : Loc),
      r ↦ Processed.mk sl n ss tag ∗ sl ↦* pl.map UInt8.toBitVec ∗
      n ↦ Packet.mk ver csl rsl (array.mk 32 (nx.hmac.map UInt8.toBitVec)) ∗
      csl ↦* nx.ct.map UInt8.toBitVec ∗ rsl ↦* nx.ri.map UInt8.toBitVec)

/-- The four fields of a `Packet` struct at `l`, which is what the struct
points-to `l ↦{dq} v` unfolds to. -/
abbrev ownPacket (l : Loc) (v : Packet) (dq : DFrac) : IProp GF :=
  iprop(l.[Packet, go!"Version"] ↦{dq} v.Version' ∗
    l.[Packet, go!"Ciphertext"] ↦{dq} v.Ciphertext' ∗
    l.[Packet, go!"RoutingInfo"] ↦{dq} v.RoutingInfo' ∗
    l.[Packet, go!"HMAC"] ↦{dq} v.HMAC')

/-- Owning a 32-byte array is owning the slice `a[:]` of it. -/
theorem arr32_slice (l : Loc) (a : GoArray w8 32) (dq : DFrac) :
    (l ↦{dq} a : IProp GF) ⊣⊢
      slice.mk (arrayIndexRef w8 (sint.Z (W64 0)) l) (W64 32 - W64 0) (W64 32 - W64 0) ↦*{dq} a.arr := by
  obtain ⟨arr⟩ := a
  have e0 : arrayIndexRef w8 (sint.Z (W64 0)) l = l := go.arrayIndexRef_0 _ _
  have e1 : sint.Z (W64 32 - W64 0) = 32 := by decide
  have key : ∀ m : Int, m = 32 →
      ((l ↦{dq} array.mk m arr : IProp GF) ⊣⊢ l ↦{dq} array.mk 32 arr) := by
    intro m h; subst h; exact .rfl
  rw [e0, ownSlice_unseal]; unfold ownSliceDef
  constructor
  · iintro H
    iright
    ihave H := (key _ e1).2 $$ H
    iframe H
    ipureintro; simp only [e1]; omega
  · iintro H
    icases H with (⟨%h, -⟩ | ⟨H, -⟩)
    · have h2 : W64 32 - W64 0 = (slice.nil).len := congrArg (·.len) h
      exact absurd h2 (by decide)
    · iapply (key _ e1).1 $$ H

set_option maxHeartbeats 1600000 in
theorem wpProcess_bytes [github_com.roasbeef.pq_sphinx.Assumptions]
    (K : GoString → GoArray w8 32 → GoArray w8 32) (KS : GoArray w8 32 → PqSphinx.Keystream)
    (MAC : GoArray w8 32 → w8 → List w8 → List w8 → List w8 → GoArray w8 32)
    (Dec : GoInterface → List w8 → Option (GoArray w8 32)) (valid : Params → Bool)
    (isStream : Loc → PqSphinx.Keystream → Nat → IProp GF)
    (hK : DeriveKeyContract (GF := GF) K) (hS : StreamContract isStream KS)
    (hM : PacketHMACContract (GF := GF) MAC) (hEq : HmacEqualContract (GF := GF))
    (hV : ValidateContract (GF := GF) valid)
    (hArr : go.IsStrictlyComparable (go.ArrayType 32 go.byte) (GoArray w8 32))
    (pv : Params) (kem : GoInterfaceOk) (C : Nat) (hkem : pv.KEM' = interface.ok kem)
    (hSch : SchemeContract (GF := GF) kem C Dec)
    (hvalid : valid pv = true → 41 ≤ sint.Z pv.RoutingInfoSize')
    (hbound : sint.Z pv.RoutingInfoSize' + C < 2 ^ 62)
    (sk : GoInterface) (pkt : Loc) (pk : Packet) (ad : GoSlice)
    (cts ris : PqSphinx.Bytes) (ads : List w8) (dqp dqc dqr dqa : DFrac) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ∗
        ownPacket pkt pk dqp ∗ pk.Ciphertext' ↦*{dqc} cts.map UInt8.toBitVec ∗
        pk.RoutingInfo' ↦*{dqr} ris.map UInt8.toBitVec ∗ ad ↦*{dqa} ads }}
      (App (App (App (App (Val (@! Process)) (Val #pv)) (Val #sk)) (Val #pkt)) (Val #ad))
    {{ (r : Loc) (err : GoError), RET (PairV #r #err);
        ownPacket pkt pk dqp ∗ pk.Ciphertext' ↦*{dqc} cts.map UInt8.toBitVec ∗
        pk.RoutingInfo' ↦*{dqr} ris.map UInt8.toBitVec ∗ ad ↦*{dqa} ads ∗
        match processGo (valid pv) (decide (pk.Version' = pv.Version'))
            (sint.nat pv.RoutingInfoSize') C (Dec sk (cts.map UInt8.toBitVec))
            (fun ss => KS (K go!"rho" ss))
            (fun ss ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
              (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
            ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ with
        | none => ⌜r = null ∧ err ≠ interface.nil⌝
        | some (ss, peeled) =>
          ⌜err = interface.nil⌝ ∗ ownProcessed r ss (K go!"replay" ss) pk.Version' peeled }} := by
  wp_start as ⟨⟨PVersion, PCiphertext, PRoutingInfo, PHMAC⟩, Hct, Hri, Had⟩
  ihave #Hroot : isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx $$ []
  · iPkgInit
  ihave #Hinit := github_com.roasbeef.pq_sphinx.isInit_access $$ Hroot
  icases Hinit with ⟨#EBS, -, -, -, #EPS, #EVer, -, #EHMAC, #EFrame, -⟩
  iunfold errors.newVar at EBS
  icases EBS with ⟨%xbs, #EBS, -, -⟩
  iunfold errors.newVar at EPS
  icases EPS with ⟨%xps, #EPS, -, -⟩
  iunfold errors.newVar at EVer
  icases EVer with ⟨%xver, #EVer, #EVerErr, -⟩
  iunfold errors.newVar at EHMAC
  icases EHMAC with ⟨%xhmac, #EHMAC, -, -⟩
  iunfold errors.newVar at EFrame
  icases EFrame with ⟨%xframe, #EFrame, -, -⟩
  ihave #Hkem : isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem $$ []
  · iPkgInit
  ihave #ECt := github_com.roasbeef.pq_sphinx.kem.ErrCiphertext_of_init $$ Hkem
  iunfold errors.newVar at ECt
  icases ECt with ⟨%xct, #ECt, -, -⟩
  have htarget : ∀ tii, interface.mkOk (go.GoType.PointerType errors.errorString.ty) #xct =
      interface.ok tii → errors.IsPointerError tii := by
    intro tii h
    cases h
    exact errors.newVar_isPointerError xct
  ihave %Hctlen := ownSlice_len _ _ _ $$ Hct
  ihave %Hrilen := ownSlice_len _ _ _ $$ Hri
  simp only [List.length_map] at Hctlen Hrilen
  wp_auto
  wp_apply hV _ pv _ $$ [$params] as %verr ⟨params, %Hval⟩
  cases verr with
  | ok ve =>
    wp_auto
    have hv : valid pv = false := by
      cases h : valid pv
      · rfl
      · exact absurd (Hval.2 h) (by simp)
    iapply HΦ
    unfold ownPacket
    iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
    simp only [processGo, hv, _root_.true_or, ↓reduceIte]
    ipureintro
    simp
  | nil =>
    have hv : valid pv = true := Hval.1 rfl
    have hR := hvalid hv
    wp_auto
    rw [hkem]
    wp_apply hSch.ctSize
    wp_if_destruct
    · have hverF : decide (pk.Version' = pv.Version') = false := by simpa using Hif
      have hArgs : fmt.ArgWf ⟨go.byte, #pk.Version'⟩ :=
        fmt.ArgsWf.cons_int _ _ [] (fmt.IntArgValue.uint8 pk.Version') fmt.ArgsWf.nil _
          (List.mem_cons_self ..)
      have hD : fmt.fmtDirectives go!"%w: %d" = some [⟨W8 119, false⟩, ⟨W8 100, false⟩] := by
        decide
      wp_bind (App (Val (GoInstruction (CompositeLiteral (go.SliceType go.any))))
        (Val (LiteralValueV _)))
      iapply wp_slice_literal (V := GoInterface) (t := go.any)
        [interface.mkOk (go.GoType.PointerType errors.errorString.ty) #xver,
          interface.mkOk go.byte #pk.Version']
      wp_auto
      isplitl []
      · ipureintro; rfl
      iintro %sl_ptr ⟨Hsl, -⟩
      wp_apply fmt.wp_Errorf _ _ _ (DFrac.own 1) $$ [$Hsl] as %verr -
      · iapply fmt.argsOk_intro hD
        unfold fmt.argsOkAt fmt.argsOkAt fmt.argsOkAt
        isplitl []
        · unfold fmt.argOkAt
          simp only [interface.mkOk]
          iright; iright; ileft
          isplitr
          · ipureintro
            exact ⟨by decide, trivial, fun _ => fmt.errorString_facts.2⟩
          unfold fmt.argOk
          iright; ileft
          isplitl []
          · rw [fmt.stringMethodSpec_unfold]
            imodintro
            iintro %Ψ HΨ
            rw [method_unfold]
            wp_auto
            iapply HΨ
          · ipureintro; exact fmt.errorString_facts
        · isplitl []
          · iapply fmt.argOkAt_of_argWf
            intro ii h; cases h; exact hArgs
          · itrivial
      iapply HΦ
      unfold ownPacket
      iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
      simp only [processGo, hv, hverF, _root_.or_true, Bool.true_eq_false, ↓reduceIte]
      ipureintro
      simp
    · have hver : decide (pk.Version' = pv.Version') = true := by simpa using Hif
      have hC : sint.Z (W64 (C : Int)) = C := by word
      wp_if_destruct
      · have hne : ris.length ≠ sint.nat pv.RoutingInfoSize' := by
          have h1 : pk.RoutingInfo'.len ≠ pv.RoutingInfoSize' := by simpa using Hif
          intro h; apply h1; word
        iapply HΦ
        unfold ownPacket
        iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
        simp only [processGo, hv, hver, hne, ne_eq, not_false_eq_true, _root_.or_true,
          Bool.true_eq_false, _root_.or_self, ↓reduceIte]
        ipureintro
        simp [interface.mkOk]
      · have hRri : pk.RoutingInfo'.len = pv.RoutingInfoSize' := by simpa using Hif
        wp_if_destruct
        · have hne : cts.length ≠ C := by
            have h1 : pk.Ciphertext'.len ≠ W64 (C : Int) := by simpa using Hif
            intro h; apply h1; word
          iapply HΦ
          unfold ownPacket
          iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
          simp only [processGo, hv, hver, hne, ne_eq, not_false_eq_true, _root_.true_or,
            Bool.true_eq_false, _root_.or_self, ↓reduceIte]
          ipureintro
          simp [interface.mkOk]
        · have hCct : pk.Ciphertext'.len = W64 (C : Int) := by simpa using Hif
          have hctC : cts.length = C := by rw [Hctlen.1, hCct]; word
          have hriR : ris.length = sint.nat pv.RoutingInfoSize' := by rw [Hrilen.1, hRri]
          rw [hkem]
          wp_apply hSch.decap sk _ _ dqc $$ [$Hct] as %ss %derr ⟨Hct, Hdec⟩
          cases hD : Dec sk (cts.map UInt8.toBitVec) with
          | none =>
            icases Hdec with ⟨%hderr, Hwalk⟩
            iunfold errWalkable at Hwalk
            icases Hwalk $$ %_ %htarget with ⟨%S, %I, %U, %hS, #Htree⟩
            wp_apply errors.wp_Is_ptr S I U derr _ htarget hS.1 $$ [$Htree] as %b -
            · ipureintro; exact hS.2
            have hnone : processGo (valid pv) (decide (pk.Version' = pv.Version'))
                (sint.nat pv.RoutingInfoSize') C none (fun ss => KS (K go!"rho" ss))
                (fun ss ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
                  (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
                ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ = none := by
              simp [processGo]
            cases b with
            | true =>
              wp_auto
              iapply HΦ
              unfold ownPacket
              iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
              rw [hnone]
              ipureintro
              simp [interface.mkOk]
            | false =>
              cases derr with
              | nil => exact absurd rfl hderr
              | ok de =>
                wp_auto
                iapply HΦ
                unfold ownPacket
                iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
                rw [hnone]
                ipureintro
                simp
          | some s =>
            icases Hdec with ⟨%hss, %hderr⟩
            subst hss hderr
            wp_apply errors.wp_Is_ptr (· = interface.nil) (fun _ _ => True) (fun _ _ => True)
              interface.nil _ htarget (by intro ii tii h; cases h) $$ [] as %b ⟨%hb, -⟩
            · isplit
              · imodintro; iintro %ii %h; cases h
              · ipureintro; rfl
            have hbf : b = false := by
              rw [hb (Or.inl rfl)]; simp [interface.mkOk]
            subst hbf
            wp_auto
            wp_apply hM _ _ _ _ _ _ _ _ ads _ dqc dqr dqa $$ [$ss $Hct $Hri $Had] as ⟨ss, Hct, Hri, Had⟩
            ihave Hwant := (arr32_slice _ _ _).1 $$ want
            ihave Hpm := (arr32_slice _ _ _).1 $$ PHMAC
            wp_apply hEq _ _ _ _ _ _ $$ [$Hwant $Hpm] as ⟨Hwant, Hpm⟩
            ihave want := (arr32_slice _ _ _).2 $$ Hwant
            ihave PHMAC := (arr32_slice _ _ _).2 $$ Hpm
            rw [hv, hver, processGo_some _ _ _ _ _ _ hctC hriR]
            generalize hks : KS (K go!"rho" ss) = ks
            wp_if_destruct
            · have hmacOk := congrArg (List.map UInt8.ofBitVec) Hif
              wp_apply hK go!"rho" _ ss _ $$ [$ss] as ss
              wp_apply hS.new as %c Hstream
              rw [hks]
              wp_apply wp_slice_make2 (V := w8) (t := go.byte) as %isl ⟨Hinfo, Hinfocap⟩
              · ipureintro; omega
              wp_apply hS.xor c ks 0 isl _ _ _ dqr (by simp; word) $$ [$Hstream $Hinfo $Hri]
                as ⟨Hstream, Hinfo, Hri⟩
              have hinfo : xorW ks 0 (ris.map UInt8.toBitVec) ++
                  List.drop (ris.map UInt8.toBitVec).length
                    (List.replicate (sint.nat pv.RoutingInfoSize') (zero_val w8)) =
                  (PqSphinx.xorKs ks 0 ris).map UInt8.toBitVec := by
                rw [xorW_map, List.drop_of_length_le (by simp [hriR]), List.append_nil]
              rw [hinfo]
              generalize hinfoE : PqSphinx.xorKs ks 0 ris = info
              have hinfolen : info.length = sint.nat pv.RoutingInfoSize' := by
                rw [← hinfoE, PqSphinx.length_xorKs, hriR]
              wp_apply wpReadBigSize isl _ _ $$ [$Hroot $Hinfo] as %be ⟨Hinfo, #Hbe⟩
              simp only [readBigSizeRet, map_ofBitVec_toBitVec]
              cases hbs : PqSphinx.bigSizeDec info with
              | none =>
                icombine EBS Hbe gives %hbe
                subst hbe
                wp_auto
                iapply HΦ
                unfold ownPacket
                iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
                have hres : PqSphinx.peelGo (sint.nat pv.RoutingInfoSize') C ks
                    (fun ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
                      (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
                    ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ = none := by
                  simp [PqSphinx.peelGo, hctC, hriR, hmacOk, hinfoE, hbs]
                rw [hres]
                simp only [Option.map_none]
                ipureintro
                simp [interface.mkOk]
              | some vk =>
                obtain ⟨len, k⟩ := vk
                obtain ⟨hlen64, hk1, hkinfo⟩ := PqSphinx.bigSizeDec_bounds _ _ _ hbs
                have hk9 := PqSphinx.bigSizeDec_consumed_le _ _ _ hbs
                have hRnat : (sint.nat pv.RoutingInfoSize' : Int) = sint.Z pv.RoutingInfoSize' := by
                  word
                ihave %Hinfolen := ownSlice_len _ _ _ $$ Hinfo
                ihave %Hinfowf := ownSlice_wf _ _ _ $$ Hinfo
                simp only [List.length_map] at Hinfolen
                generalize hRn : sint.nat pv.RoutingInfoSize' = R at *
                have hsub : uint.Z (pv.RoutingInfoSize' - W64 (k : Int) - W64 32) = (R : Int) - k - 32 := by
                  word
                have hlenu : uint.Z (W64 (len : Int)) = len := by word
                wp_auto
                rw [hsub, hlenu]
                wp_if_destruct
                · iapply HΦ
                  unfold ownPacket
                  iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
                  have hres : PqSphinx.peelGo R C ks
                      (fun ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
                        (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
                      ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ = none := by
                    have : R - k - 32 < len := by omega
                    simp [PqSphinx.peelGo, hctC, hriR, hmacOk, hinfoE, hbs, this]
                  rw [hres]
                  simp only [Option.map_none]
                  ipureintro
                  simp [interface.mkOk]
                · have hfit : k + len + 32 ≤ R := by omega
                  have hislZ : sint.Z isl.len = R := by
                    have h1 := Hinfolen.1
                    have h2 : (sint.nat isl.len : Int) = sint.Z isl.len := by word
                    omega
                  have hkw : sint.Z (W64 (k : Int)) = k := by word
                  have hpe : sint.Z (W64 (k : Int) + W64 (len : Int)) = k + len := by word
                  have hcond : (0 ≤ sint.Z (W64 (k : Int)) ∧
                      sint.Z (W64 (k : Int)) ≤ sint.Z (W64 (k : Int) + W64 (len : Int)) ∧
                      sint.Z (W64 (k : Int) + W64 (len : Int)) ≤ sint.Z isl.cap) := by
                    rw [hkw, hpe]; omega
                  simp only [hcond, _root_.and_self, ↓reduceIte]
                  have hnk : sint.nat (W64 (k : Int)) = k := by word
                  have hnpe : sint.nat (W64 (k : Int) + W64 (len : Int)) = k + len := by word
                  have hsplit := ownSlice_slice (GF := GF) (W64 (k : Int))
                    (W64 (k : Int) + W64 (len : Int)) isl (DFrac.own 1) (info.map UInt8.toBitVec)
                    (by rw [hkw, hpe]; omega)
                  rw [hnk, hnpe] at hsplit
                  icases hsplit.1 $$ Hinfo with ⟨Hi1, Hi2, Hi3⟩
                  ihave Hnil := ownSlice_nil (GF := GF) (V := w8) (DFrac.own 1)
                  ihave Hnilcap := ownSliceCap_nil (GF := GF) (V := w8)
                  wp_apply wp_slice_append (V := w8) (t := go.byte) slice.nil []
                    (slice.slice isl w8 (W64 (k : Int)) (W64 (k : Int) + W64 (len : Int)))
                    (subslice k (k + len) (info.map UInt8.toBitVec)) (DFrac.own 1)
                    $$ [$Hnil $Hnilcap $Hi2] as %psl ⟨Hpl, Hplcap, Hi2⟩
                  simp only [List.nil_append]
                  wp_apply hK go!"replay" _ ss _ $$ [$ss] as ss
                  have hcond2 : (0 ≤ sint.Z (W64 (k : Int) + W64 (len : Int)) ∧
                      sint.Z (W64 (k : Int) + W64 (len : Int)) ≤ sint.Z isl.len ∧
                      sint.Z isl.len ≤ sint.Z isl.cap) := by
                    rw [hpe]; omega
                  simp only [hcond2, _root_.and_self, ↓reduceIte]
                  ihave Hnh := (arr32_slice _ _ _).1 $$ nextHMAC
                  wp_apply wp_slice_copy (V := w8) (t := go.byte) _ _ _ _ (DFrac.own 1)
                    $$ [$Hnh $Hi3] as %ncopy ⟨-, Hnh, Hi3⟩
                  have hnhE : List.take (List.replicate 32 (zero_val w8)).length
                        (List.drop (k + len) (info.map UInt8.toBitVec)) ++
                      List.drop (List.drop (k + len) (info.map UInt8.toBitVec)).length
                        (List.replicate 32 (zero_val w8)) =
                      (((info.drop (k + len)).take 32).map UInt8.toBitVec) := by
                    have h32 : 32 ≤ info.length - (k + len) := by omega
                    have e2 : List.drop (List.drop (k + len) (info.map UInt8.toBitVec)).length
                        (List.replicate 32 (zero_val w8)) = [] :=
                      List.drop_eq_nil_of_le (by simp; omega)
                    rw [e2, List.append_nil]
                    simp [List.map_take, List.map_drop]
                  rw [hnhE]
                  generalize hnh : (info.drop (k + len)).take 32 = nh
                  have hnhlen : nh.length = 32 := by
                    rw [← hnh, List.length_take, List.length_drop]; omega
                  ihave nextHMAC := (arr32_slice _ (array.mk 32 (nh.map UInt8.toBitVec)) _).2 $$ Hnh
                  wp_auto
                  wp_if_destruct
                  · have hz : nh = PqSphinx.zeros 32 := (arr32_zero_iff nh).1 Hif
                    iapply HΦ
                    unfold ownPacket
                    iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
                    have hres : PqSphinx.peelGo R C ks
                        (fun ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
                          (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
                        ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ =
                        some (.final (subslice k (k + len) info)) := by
                      have : ¬ R - k - 32 < len := by omega
                      simp [PqSphinx.peelGo, hctC, hriR, hmacOk, hinfoE, hbs, this, hnh, hz]
                    rw [hres]
                    simp only [Option.map_some, ownProcessed]
                    isplit
                    · ipureintro; trivial
                    · iexists psl
                      rw [map_subslice]
                      iframe «$r0» Hpl
                  · have hnz : nh ≠ PqSphinx.zeros 32 := fun h => Hif ((arr32_zero_iff nh).2 h)
                    have hfe : sint.Z (W64 (k : Int) + W64 (len : Int) + W64 32 + W64 (C : Int)) =
                        k + len + 32 + C := by word
                    rw [hfe]
                    wp_if_destruct
                    · iapply HΦ
                      unfold ownPacket
                      iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
                      have hres : PqSphinx.peelGo R C ks
                          (fun ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
                            (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
                          ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ = none := by
                        have h1 : ¬ R - k - 32 < len := by omega
                        have h2 : R < k + len + 32 + C := by omega
                        simp [PqSphinx.peelGo, hctC, hriR, hmacOk, hinfoE, hbs, h1, hnh, hnz, h2]
                      rw [hres]
                      simp only [Option.map_none]
                      ipureintro
                      simp [interface.mkOk]
                    · have hfeR : k + len + 32 + C ≤ R := by omega
                      ihave Hinfo := hsplit.2 $$ [$Hi1 $Hi2 $Hi3]
                      generalize hfeW : W64 (k : Int) + W64 (len : Int) + W64 32 + W64 (C : Int) = feW
                        at *
                      have hloZ : sint.Z (feW - W64 (C : Int)) = k + len + 32 := by word
                      have hlon : sint.nat (feW - W64 (C : Int)) = k + len + 32 := by word
                      have hfen : sint.nat feW = k + len + 32 + C := by word
                      have hcond3 : (0 ≤ sint.Z (feW - W64 (C : Int)) ∧
                          sint.Z (feW - W64 (C : Int)) ≤ sint.Z feW ∧ sint.Z feW ≤ sint.Z isl.cap) := by
                        rw [hloZ, hfe]; omega
                      simp only [hcond3, _root_.and_self, ↓reduceIte]
                      have hsplit2 := ownSlice_slice (GF := GF) (feW - W64 (C : Int)) feW isl
                        (DFrac.own 1) (info.map UInt8.toBitVec) (by rw [hloZ, hfe]; omega)
                      rw [hlon, hfen] at hsplit2
                      icases hsplit2.1 $$ Hinfo with ⟨Hj1, Hj2, Hj3⟩
                      ihave Hnil := ownSlice_nil (GF := GF) (V := w8) (DFrac.own 1)
                      ihave Hnilcap := ownSliceCap_nil (GF := GF) (V := w8)
                      wp_apply wp_slice_append (V := w8) (t := go.byte) slice.nil []
                        (slice.slice isl w8 (feW - W64 (C : Int)) feW)
                        (subslice (k + len + 32) (k + len + 32 + C) (info.map UInt8.toBitVec))
                        (DFrac.own 1) $$ [$Hnil $Hnilcap $Hj2] as %csl ⟨Hcsl, -, Hj2⟩
                      simp only [List.nil_append]
                      wp_apply wp_slice_make2 (V := w8) (t := go.byte) as %rsl ⟨Hrsl, -⟩
                      · ipureintro; omega
                      rw [hRn]
                      have hcond4 : (0 ≤ sint.Z feW ∧ sint.Z feW ≤ sint.Z isl.len ∧
                          sint.Z isl.len ≤ sint.Z isl.cap) := by
                        rw [hfe]; omega
                      simp only [hcond4, _root_.and_self, ↓reduceIte]
                      wp_apply wp_slice_copy_int (V := w8) (t := go.byte) rsl _
                        (slice.slice isl w8 feW isl.len) _ (DFrac.own 1)
                        $$ [$Hrsl $Hj3] as %kept ⟨%hkept, Hrsl, Hj3⟩
                      simp only [List.length_replicate, List.length_drop, List.length_map] at hkept
                      have hkeptZ : sint.Z kept = R - (k + len + 32 + C) := by omega
                      have hkeptn : sint.nat kept = R - (k + len + 32 + C) := by word
                      have hrslE : List.take (List.replicate R (zero_val w8)).length
                            (List.drop (k + len + 32 + C) (info.map UInt8.toBitVec)) ++
                          List.drop (List.drop (k + len + 32 + C) (info.map UInt8.toBitVec)).length
                            (List.replicate R (zero_val w8)) =
                          (info.drop (k + len + 32 + C)).map UInt8.toBitVec ++
                            (PqSphinx.zeros (k + len + 32 + C)).map UInt8.toBitVec := by
                        have e1 : (List.drop (k + len + 32 + C) (info.map UInt8.toBitVec)).length =
                            R - (k + len + 32 + C) := by simp; omega
                        rw [List.take_of_length_le (by rw [e1]; simp), e1, List.drop_replicate,
                          List.map_drop]
                        have e2 : R - (R - (k + len + 32 + C)) = k + len + 32 + C := by omega
                        rw [e2]
                        congr 1
                        unfold PqSphinx.zeros
                        rw [List.map_replicate]
                        exact congrArg (List.replicate _) (rfl : zero_val w8 = UInt8.toBitVec 0)
                      rw [hrslE]
                      ihave %Hrsllen := ownSlice_len _ _ _ $$ Hrsl
                      ihave %Hrslwf := ownSlice_wf _ _ _ $$ Hrsl
                      simp only [List.length_append, List.length_map, List.length_drop,
                        PqSphinx.length_zeros] at Hrsllen
                      have hcond5 : (0 ≤ sint.Z kept ∧ sint.Z kept ≤ sint.Z rsl.len ∧
                          sint.Z rsl.len ≤ sint.Z rsl.cap) := by
                        have h2 : (sint.nat rsl.len : Int) = sint.Z rsl.len := by word
                        omega
                      simp only [hcond5, _root_.and_self, ↓reduceIte]
                      wp_auto
                      simp only [hcond5, _root_.and_self, ↓reduceIte]
                      wp_auto
                      icases (ownSlice_split_all kept rsl _ _ ⟨hcond5.1, hcond5.2.1⟩).1 $$ Hrsl
                        with ⟨Hr1, Hr2⟩
                      rw [hkeptn, List.take_left' (by simp; omega), List.drop_left' (by simp; omega)]
                      wp_apply hS.xorInPlace c ks _ _ _ $$ [$Hstream $Hr2] as ⟨Hstream, Hr2⟩
                      rw [xorW_map]
                      simp only [List.length_map, Nat.zero_add, hriR]
                      ihave Hrsl := ownSlice_combine kept rsl _ _ _ (W64 0) rsl.len
                        ⟨by simp; word, by decide, hcond5.1, hcond5.2.1⟩ $$ Hr1 Hr2
                      ihave Hrsl := (ownSlice_trivial_slice _ _ _).2 $$ Hrsl
                      rw [← List.map_append]
                      iapply HΦ
                      unfold ownPacket
                      iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
                      have hres : PqSphinx.peelGo R C ks
                          (fun ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
                            (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
                          ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ =
                          some (.forward (subslice k (k + len) info)
                            ⟨subslice (k + len + 32) (k + len + 32 + C) info,
                              info.drop (k + len + 32 + C) ++
                                PqSphinx.xorKs ks R (PqSphinx.zeros (k + len + 32 + C)), nh⟩) := by
                        have h1 : ¬ R - k - 32 < len := by omega
                        have h2 : ¬ R < k + len + 32 + C := by omega
                        simp [PqSphinx.peelGo, hctC, hriR, hmacOk, hinfoE, hbs, h1, hnh, hnz, h2]
                      rw [hres]
                      simp only [Option.map_some, ownProcessed]
                      isplit
                      · ipureintro; trivial
                      · iexists psl, csl, rsl, _
                        rw [map_subslice, map_subslice]
                        iframe
            · iapply HΦ
              unfold ownPacket
              iframe PVersion PCiphertext PRoutingInfo PHMAC Hct Hri Had
              have hres : PqSphinx.peelGo (sint.nat pv.RoutingInfoSize') C ks
                  (fun ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
                    (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
                  ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ = none := by
                have : ¬ (MAC ss pk.Version' (cts.map UInt8.toBitVec)
                    (ris.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec =
                    pk.HMAC'.arr.map UInt8.ofBitVec := fun h => Hif (map_ofBitVec_inj h)
                simp [PqSphinx.peelGo, hctC, hriR, this]
              rw [hres]
              simp only [Option.map_none]
              ipureintro
              simp [interface.mkOk]

/-- The geometry of a packet with routing info of `R` bytes and KEM
ciphertexts of `C` bytes: the 32-byte HMAC and the BigSize length prefix are
fixed by the Go code. -/
def goGeometry (R C : Nat) : PqSphinx.Geometry := ⟨R, C, 32, PqSphinx.bigSize⟩

/-- What `Process` returns, over the model's `peel`: `none` for every
rejection, and otherwise the shared secret and the peeled layer. -/
def processModel (valid verOk : Bool) (R C : Nat) (dec : Option (GoArray w8 32))
    (ksOf : GoArray w8 32 → PqSphinx.Keystream)
    (macOf : GoArray w8 32 → PqSphinx.Bytes → PqSphinx.Bytes → PqSphinx.Bytes)
    (p : PqSphinx.Packet) : Option (GoArray w8 32 × PqSphinx.Peeled) :=
  if valid = false ∨ verOk = false then none
  else match dec with
    | none => none
    | some ss => (PqSphinx.peel (goGeometry R C) (ksOf ss) (macOf ss) p).map fun r => (ss, r)

/-- `processGo` is `processModel` once valid parameters give a routing info of
at least 41 bytes. The size check `processGo` makes before decapsulating is
the one `peel` makes first, so it disappears here. -/
theorem processGo_eq_model (valid verOk : Bool) (R C : Nat) (dec : Option (GoArray w8 32))
    (ksOf : GoArray w8 32 → PqSphinx.Keystream)
    (macOf : GoArray w8 32 → PqSphinx.Bytes → PqSphinx.Bytes → PqSphinx.Bytes)
    (p : PqSphinx.Packet) (hR : valid = true → 41 ≤ R) :
    processGo valid verOk R C dec ksOf macOf p = processModel valid verOk R C dec ksOf macOf p := by
  unfold processGo processModel
  by_cases h1 : valid = false ∨ verOk = false
  · simp only [h1, ↓reduceIte]
  · simp only [h1, ↓reduceIte]
    have hv : valid = true := by
      cases valid
      · exact absurd (Or.inl rfl) h1
      · rfl
    have hpe : ∀ ss, PqSphinx.peel (goGeometry R C) (ksOf ss) (macOf ss) p =
        PqSphinx.peelGo R C (ksOf ss) (macOf ss) p :=
      fun ss => PqSphinx.peelGo_eq_peel (goGeometry R C) rfl rfl (hR hv) _ _ _
    by_cases h2 : p.ct.length ≠ C ∨ p.ri.length ≠ R
    · simp only [h2, ↓reduceIte]
      cases dec with
      | none => rfl
      | some ss => simp only [hpe, PqSphinx.peelGo, h2, ↓reduceIte, Option.map_none]
    · simp only [h2, ↓reduceIte]
      cases dec with
      | none => rfl
      | some ss => simp only [hpe]

/-- **The translated `Process` computes the model's `peel`.** Under the
contracts of `Contracts.lean`, for parameters `pv`, a private key `sk`, a
packet at `pkt` and associated data, `Process` returns `(nil, err)` with a
non-nil error exactly when `processModel` is `none`, and otherwise a
`Processed` holding the shared secret, the replay tag `K "replay" ss` and what
`peel` returns: the payload, and for a forwarding hop the next packet. The
packet and the associated data come back unchanged. -/
theorem wpProcess [github_com.roasbeef.pq_sphinx.Assumptions]
    (K : GoString → GoArray w8 32 → GoArray w8 32) (KS : GoArray w8 32 → PqSphinx.Keystream)
    (MAC : GoArray w8 32 → w8 → List w8 → List w8 → List w8 → GoArray w8 32)
    (Dec : GoInterface → List w8 → Option (GoArray w8 32)) (valid : Params → Bool)
    (isStream : Loc → PqSphinx.Keystream → Nat → IProp GF)
    (hK : DeriveKeyContract (GF := GF) K) (hS : StreamContract isStream KS)
    (hM : PacketHMACContract (GF := GF) MAC) (hEq : HmacEqualContract (GF := GF))
    (hV : ValidateContract (GF := GF) valid)
    (hArr : go.IsStrictlyComparable (go.ArrayType 32 go.byte) (GoArray w8 32))
    (pv : Params) (kem : GoInterfaceOk) (C : Nat) (hkem : pv.KEM' = interface.ok kem)
    (hSch : SchemeContract (GF := GF) kem C Dec)
    (hvalid : valid pv = true → 41 ≤ sint.Z pv.RoutingInfoSize')
    (hbound : sint.Z pv.RoutingInfoSize' + C < 2 ^ 62)
    (sk : GoInterface) (pkt : Loc) (pk : Packet) (ad : GoSlice)
    (cts ris : PqSphinx.Bytes) (ads : List w8) (dqp dqc dqr dqa : DFrac) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ∗
        ownPacket pkt pk dqp ∗ pk.Ciphertext' ↦*{dqc} cts.map UInt8.toBitVec ∗
        pk.RoutingInfo' ↦*{dqr} ris.map UInt8.toBitVec ∗ ad ↦*{dqa} ads }}
      (App (App (App (App (Val (@! Process)) (Val #pv)) (Val #sk)) (Val #pkt)) (Val #ad))
    {{ (r : Loc) (err : GoError), RET (PairV #r #err);
        ownPacket pkt pk dqp ∗ pk.Ciphertext' ↦*{dqc} cts.map UInt8.toBitVec ∗
        pk.RoutingInfo' ↦*{dqr} ris.map UInt8.toBitVec ∗ ad ↦*{dqa} ads ∗
        match processModel (valid pv) (decide (pk.Version' = pv.Version'))
            (sint.nat pv.RoutingInfoSize') C (Dec sk (cts.map UInt8.toBitVec))
            (fun ss => KS (K go!"rho" ss))
            (fun ss ct ri => (MAC ss pk.Version' (ct.map UInt8.toBitVec)
              (ri.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec)
            ⟨cts, ris, pk.HMAC'.arr.map UInt8.ofBitVec⟩ with
        | none => ⌜r = null ∧ err ≠ interface.nil⌝
        | some (ss, peeled) =>
          ⌜err = interface.nil⌝ ∗ ownProcessed r ss (K go!"replay" ss) pk.Version' peeled }} := by
  rw [← processGo_eq_model _ _ _ _ _ _ _ _ (fun h => by have := hvalid h; word)]
  exact wpProcess_bytes K KS MAC Dec valid isStream hK hS hM hEq hV hArr pv kem C hkem hSch
    hvalid hbound sk pkt pk ad cts ris ads dqp dqc dqr dqa

/-! ## `NewPacket`, stated and not proved

`NewPacket` is not translated: its body calls `kem.Encapsulate` and
`io.ReadFull`, and it is the largest function in the package. What follows is
the statement a proof would establish, as a `Prop`. Nothing in this project
proves it, and no theorem takes it as a hypothesis. -/

/-- The payloads of a list of Go `Hop` values. -/
def ownPayloads (dq : DFrac) : List Hop → List PqSphinx.Bytes → IProp GF
  | [], [] => iprop(True)
  | h :: hs, pl :: pls => iprop(h.Payload' ↦*{dq} pl.map UInt8.toBitVec ∗ ownPayloads dq hs pls)
  | _, _ => iprop(False)

/-- The model's view of a route: each hop's payload and ciphertext, with the
keystream and the MAC its shared secret determines. -/
def modelHops (K : GoString → GoArray w8 32 → GoArray w8 32)
    (KS : GoArray w8 32 → PqSphinx.Keystream)
    (MAC : GoArray w8 32 → w8 → List w8 → List w8 → List w8 → GoArray w8 32)
    (ver : w8) (ads : List w8) :
    List PqSphinx.Bytes → List PqSphinx.Bytes → List (GoArray w8 32) → List PqSphinx.Hop
  | pl :: pls, ct :: cts, ss :: sss =>
    ⟨pl, ct, KS (K go!"rho" ss), fun c r => (MAC ss ver (c.map UInt8.toBitVec)
      (r.map UInt8.toBitVec) ads).arr.map UInt8.ofBitVec⟩ :: modelHops K KS MAC ver ads pls cts sss
  | _, _, _ => []

/-- **The `NewPacket` triple, as a statement.** When `NewPacket` returns a nil
error, the packet it returns is the model's `wrap` of the route, for the
ciphertexts and secrets encapsulation produced and the padding read from the
random source, and the secrets come back in route order. The statement says
nothing about which inputs make `NewPacket` fail, and it leaves the
ciphertexts, the secrets and the padding existential: tying them to the KEM
and to the random source needs contracts for `kem.Encapsulate` and
`io.ReadFull` that are not written. -/
def NewPacketSpec [github_com.roasbeef.pq_sphinx.Assumptions]
    (K : GoString → GoArray w8 32 → GoArray w8 32) (KS : GoArray w8 32 → PqSphinx.Keystream)
    (MAC : GoArray w8 32 → w8 → List w8 → List w8 → List w8 → GoArray w8 32) : Prop :=
  ∀ (pv : Params) (C : Nat) (rand : GoInterface) (hopsSl ad : GoSlice) (hops : List Hop)
    (payloads : List PqSphinx.Bytes) (ads : List w8) (dq dqa : DFrac),
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ∗
        hopsSl ↦*{dq} hops ∗ ownPayloads dq hops payloads ∗ ad ↦*{dqa} ads }}
      (App (App (App (App (Val (@! NewPacket)) (Val #pv)) (Val #rand)) (Val #hopsSl)) (Val #ad))
    {{ (p : Loc) (ssSl : GoSlice) (err : GoError), RET (PairV (PairV #p #ssSl) #err);
        hopsSl ↦*{dq} hops ∗ ownPayloads dq hops payloads ∗ ad ↦*{dqa} ads ∗
        (⌜err ≠ interface.nil⌝ ∨
          ∃ (cts : List PqSphinx.Bytes) (sss : List (GoArray w8 32)) (pad : PqSphinx.Bytes)
            (out : PqSphinx.Packet) (csl rsl : GoSlice),
            ⌜err = interface.nil ∧ cts.length = hops.length ∧ sss.length = hops.length ∧
              PqSphinx.wrap (goGeometry (sint.nat pv.RoutingInfoSize') C) pad
                (modelHops K KS MAC pv.Version' ads payloads cts sss) = some out⌝ ∗
            p ↦ Packet.mk pv.Version' csl rsl (array.mk 32 (out.hmac.map UInt8.toBitVec)) ∗
            csl ↦* out.ct.map UInt8.toBitVec ∗ rsl ↦* out.ri.map UInt8.toBitVec ∗
            ssSl ↦* sss) }}

end
end Perennial
