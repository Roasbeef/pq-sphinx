(* The hop lemmas with the hybrid KEM, composed with the combiner lemmas.

   Hop.ec is about any KEM given by three operators. This file clones it
   for the hybrid of Combiner.ec, using the distributions hkg and henc of
   HybridMulti.ec, and replaces the hybrid's IND-CCA term in each bound by
   the bound a combiner lemma gives for it. The result bounds integrity
   and payload secrecy of one honest hop by advantages against one
   component KEM, the combiner's PRF, the key derivation's PRF, the MAC
   and the PRG.

   Each statement comes in two forms. The _first form relies on the first
   KEM and assumes it perfectly correct, which a Diffie-Hellman KEM is.
   The _second form relies on the second KEM and adds a multiple of its
   decapsulation failure probability, which is the form ML-KEM needs. *)

require import AllCore Distr DBool FMap FSet List.
require import Combiner HybridFirst HybridSecond HybridMulti.
require (*--*) Hop.

clone Hop as HH with
  type pk <- pk1 * pk2,
  type sk <- sk1 * sk2,
  type ct <- ct1 * ct2,
  op kg <- hkg,
  op enc <- henc,
  op dec <- hdec.

(* The clone's KEM module is the hybrid module H: the same argument as in
   HybridMulti.ec, for this clone's copy of the module. *)
lemma hkgo_pr (a : (pk1 * pk2) * (sk1 * sk2)) &m :
  Pr[HH.K.keygen() @ &m : res = a] = mu1 hkg a.
proof. by byphoare => //; proc; rnd (pred1 a); skip. qed.

equiv hkg_eq : HH.K.keygen ~ H.keygen : true ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 a.
by rewrite (kg_pr a &2) (hkgo_pr a &1).
qed.

lemma henco_pr (pk0 : pk1 * pk2) (a : key * (ct1 * ct2)) &m :
  Pr[HH.K.encaps(pk0) @ &m : res = a] = mu1 (henc pk0) a.
proof.
by byphoare (_: pk = pk0 ==> res = a) => //; proc; rnd (pred1 a); skip.
qed.

equiv henc_eq : HH.K.encaps ~ H.encaps : ={pk} ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 a ->.
by rewrite (enc_pr pk{2} a &2) (henco_pr pk{2} a &1).
qed.

lemma hbridge (D <: INDH.Adv_INDCCA {-HH.KEM.O_CCA2_Default, -KEMH.O_CCA2_Default})
  (b0 : bool) &m :
  Pr[HH.IND.IND_CCA_P(HH.K, HH.KEM.O_CCA2_Default, D).main(b0) @ &m : res]
  = Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, D).main(b0) @ &m : res].
proof.
byequiv => //; proc.
call (_: HH.KEM.O_CCA2_Default.sk{1} = KEMH.O_CCA2_Default.sk{2} /\
         HH.KEM.O_CCA2_Default.c'{1} = KEMH.O_CCA2_Default.c'{2}).
+ by proc; inline *; auto => /> /#.
inline HH.KEM.O_CCA2_Default(HH.K).init KEMH.O_CCA2_Default(H).init.
wp; rnd; call henc_eq; call hkg_eq.
by auto.
qed.

(* The same for the correctness game. *)
lemma hcorr &m :
  Pr[HH.KEM.Correctness(HH.K).main() @ &m : !res]
  = Pr[KEMH.Correctness(H).main() @ &m : !res].
proof.
byequiv => //; proc.
inline HH.K.decaps H.decaps.
by wp; call henc_eq; call hkg_eq.
qed.

(* ---------------------------------------------------------------------- *)
(* Integrity, first half secure. *)
section.

declare module A <: HH.Adv_Hop {
  -HH.HV, -HH.BIV, -HH.DIV, -HH.KEM.O_CCA2_Default, -HH.RFk.RF, -HH.PRFK.PRF,
  -HH.MACt.Wrap,
  -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default, -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

declare axiom in1_sep (c c' : ct1 * ct2) :
  c.`1 = c'.`1 => c <> c' => in1 c <> in1 c'.

declare axiom dec1_correct (pk : pk1) (sk : sk1) (s : key) (c : ct1) :
  (pk, sk) \in kg1 => (s, c) \in enc1 pk => dec1 sk c = Some s.

declare axiom A_choose_ll (O <: HH.HopOracle {-A}) : islossless A(O).choose.

declare axiom A_attack_ll (O <: HH.HopOracle {-A}) :
  islossless O.process => islossless A(O).attack.

lemma hop_integrity_hybrid_first &m :
  Pr[HH.INT(A).main() @ &m : res]
  <=
  `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, HH.BI(A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, HH.BI(A))).main(true) @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, HH.BI(A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, HH.BI(A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RealKey, HH.BI(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RealKey, HH.BI(A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RandKey, HH.BI(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RandKey, HH.BI(A))).main() @ &m : res]|
  + `|Pr[HH.PRFk.IND(HH.PRFK.PRF, HH.CI(A)).main() @ &m : res]
    - Pr[HH.PRFk.IND(HH.RFk.RF, HH.CI(A)).main() @ &m : res]|
  + Pr[HH.MACt.CMA(HH.HM, HH.DI(A)).main() @ &m : res]
  + Pr[KEMH.Correctness(H).main() @ &m : !res].
proof.
have := HH.hop_integrity_delta A A_choose_ll A_attack_ll &m.
rewrite (hbridge (HH.BI(A)) false &m) (hbridge (HH.BI(A)) true &m) (hcorr &m).
have := hybrid_cca_first (HH.BI(A)) in1_sep dec1_correct &m.
smt().
qed.

end section.

print hop_integrity_hybrid_first.

(* ---------------------------------------------------------------------- *)
(* Integrity, second half secure. *)
section.

declare module A <: HH.Adv_Hop {
  -HH.HV, -HH.BIV, -HH.DIV, -HH.KEM.O_CCA2_Default, -HH.RFk.RF, -HH.PRFK.PRF,
  -HH.MACt.Wrap,
  -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default, -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

declare axiom in2_sep (c c' : ct1 * ct2) :
  c.`2 = c'.`2 => c <> c' => in2 c <> in2 c'.

declare axiom A_choose_ll (O <: HH.HopOracle {-A}) : islossless A(O).choose.

declare axiom A_attack_ll (O <: HH.HopOracle {-A}) :
  islossless O.process => islossless A(O).attack.

(* The integrity reduction terminates when the adversary does. *)
lemma BI_ll (O <: KEMH.Oracles_CCA {-A, -HH.BIV}) :
  islossless O.decaps => islossless HH.BI(A, O).distinguish.
proof.
move=> O_ll; proc.
call (A_attack_ll (HH.BIO(O)) _).
+ by proc; wp; if => //; [auto | wp; call O_ll].
wp; call (A_choose_ll (HH.BIO(O))).
by auto.
qed.

lemma hop_integrity_hybrid_second &m :
  Pr[HH.INT(A).main() @ &m : res]
  <=
  `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, HH.BI(A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, HH.BI(A))).main(true) @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, HH.BI(A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, HH.BI(A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RealKey, HH.BI(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RealKey, HH.BI(A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RandKey, HH.BI(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RandKey, HH.BI(A))).main() @ &m : res]|
  + 2%r * Pr[KEM2.Correctness(K2).main() @ &m : !res]
  + `|Pr[HH.PRFk.IND(HH.PRFK.PRF, HH.CI(A)).main() @ &m : res]
    - Pr[HH.PRFk.IND(HH.RFk.RF, HH.CI(A)).main() @ &m : res]|
  + Pr[HH.MACt.CMA(HH.HM, HH.DI(A)).main() @ &m : res]
  + Pr[KEMH.Correctness(H).main() @ &m : !res].
proof.
have := HH.hop_integrity_delta A A_choose_ll A_attack_ll &m.
rewrite (hbridge (HH.BI(A)) false &m) (hbridge (HH.BI(A)) true &m) (hcorr &m).
have := hybrid_cca_second_delta (HH.BI(A)) in2_sep BI_ll &m.
smt().
qed.

end section.

print hop_integrity_hybrid_second.

(* ---------------------------------------------------------------------- *)
(* Payload secrecy, first half secure. *)
section.

declare module A <: HH.Adv_Hop {
  -HH.HV, -HH.BSV, -HH.KEM.O_CCA2_Default, -HH.RFk.RF, -HH.PRFK.PRF,
  -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default, -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

declare axiom in1_sep (c c' : ct1 * ct2) :
  c.`1 = c'.`1 => c <> c' => in1 c <> in1 c'.

declare axiom dec1_correct (pk : pk1) (sk : sk1) (s : key) (c : ct1) :
  (pk, sk) \in kg1 => (s, c) \in enc1 pk => dec1 sk c = Some s.

declare axiom pxorK (x y : HH.pay) : HH.pxor (HH.pxor x y) y = x.

declare axiom pxorC (x y : HH.pay) : HH.pxor x y = HH.pxor y x.

declare axiom dpay_funi : is_funiform HH.dpay.

(* The hybrid's IND-CCA advantage against the secrecy reduction with
   either body, by hybrid_cca_first. *)
local lemma cca_first (M <: HH.Body {
    -A, -HH.HV, -HH.BSV, -HH.KEM.O_CCA2_Default, -HH.RFk.RF, -HH.PRFK.PRF,
    -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default, -B1V, -C1V, -RFt.RF, -PRFF.PRF}) &m :
  `|Pr[HH.IND.IND_CCA_P(HH.K, HH.KEM.O_CCA2_Default, HH.BS(M, A)).main(false) @ &m : res]
    - Pr[HH.IND.IND_CCA_P(HH.K, HH.KEM.O_CCA2_Default, HH.BS(M, A)).main(true) @ &m : res]|
  <=
  `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, HH.BS(M, A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, HH.BS(M, A))).main(true) @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, HH.BS(M, A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, HH.BS(M, A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RealKey, HH.BS(M, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RealKey, HH.BS(M, A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RandKey, HH.BS(M, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RandKey, HH.BS(M, A))).main() @ &m : res]|.
proof.
rewrite (hbridge (HH.BS(M, A)) false &m) (hbridge (HH.BS(M, A)) true &m).
exact (hybrid_cca_first (HH.BS(M, A)) in1_sep dec1_correct &m).
qed.

lemma hop_secrecy_hybrid_first &m :
  `|Pr[HH.SEC(HH.RealBody, A).main() @ &m : res]
    - Pr[HH.SEC(HH.RandBody, A).main() @ &m : res]|
  <=
  `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, HH.BS(HH.RealBody, A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, HH.BS(HH.RealBody, A))).main(true) @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, HH.BS(HH.RealBody, A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, HH.BS(HH.RealBody, A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RealKey, HH.BS(HH.RealBody, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RealKey, HH.BS(HH.RealBody, A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RandKey, HH.BS(HH.RealBody, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RandKey, HH.BS(HH.RealBody, A))).main() @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, HH.BS(HH.RandBody, A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, HH.BS(HH.RandBody, A))).main(true) @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, HH.BS(HH.RandBody, A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, HH.BS(HH.RandBody, A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RealKey, HH.BS(HH.RandBody, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RealKey, HH.BS(HH.RandBody, A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RandKey, HH.BS(HH.RandBody, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RandKey, HH.BS(HH.RandBody, A))).main() @ &m : res]|
  + `|Pr[HH.PRFk.IND(HH.PRFK.PRF, HH.CS(HH.RealBody, A)).main() @ &m : res]
    - Pr[HH.PRFk.IND(HH.RFk.RF, HH.CS(HH.RealBody, A)).main() @ &m : res]|
  + `|Pr[HH.PRFk.IND(HH.PRFK.PRF, HH.CS(HH.RandBody, A)).main() @ &m : res]
    - Pr[HH.PRFk.IND(HH.RFk.RF, HH.CS(HH.RandBody, A)).main() @ &m : res]|
  + `|Pr[HH.PRG_Real(HH.DS(A)).main() @ &m : res]
    - Pr[HH.PRG_Ideal(HH.DS(A)).main() @ &m : res]|.
proof.
have := HH.hop_secrecy A pxorK pxorC dpay_funi &m.
have := cca_first HH.RealBody &m.
have := cca_first HH.RandBody &m.
smt().
qed.

end section.

print hop_secrecy_hybrid_first.

(* ---------------------------------------------------------------------- *)
(* Payload secrecy, second half secure. *)
section.

declare module A <: HH.Adv_Hop {
  -HH.HV, -HH.BSV, -HH.KEM.O_CCA2_Default, -HH.RFk.RF, -HH.PRFK.PRF,
  -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default, -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

declare axiom in2_sep (c c' : ct1 * ct2) :
  c.`2 = c'.`2 => c <> c' => in2 c <> in2 c'.

declare axiom A_choose_ll (O <: HH.HopOracle {-A}) : islossless A(O).choose.

declare axiom A_attack_ll (O <: HH.HopOracle {-A}) :
  islossless O.process => islossless A(O).attack.

declare axiom dpay_ll : is_lossless HH.dpay.

declare axiom pxorK (x y : HH.pay) : HH.pxor (HH.pxor x y) y = x.

declare axiom pxorC (x y : HH.pay) : HH.pxor x y = HH.pxor y x.

declare axiom dpay_funi : is_funiform HH.dpay.

(* The secrecy reduction terminates when the adversary and the body
   procedure do. *)
local lemma BS_ll (M <: HH.Body {-A, -HH.BSV}) :
  islossless M.make =>
  forall (O <: KEMH.Oracles_CCA {-A, -HH.BSV, -M}),
    islossless O.decaps => islossless HH.BS(M, A, O).distinguish.
proof.
move=> M_ll O O_ll; proc.
call (A_attack_ll (HH.BSO(O)) _).
+ by proc; sp; if => //; wp; call O_ll.
wp; call M_ll; call (A_choose_ll (HH.BSO(O))).
by auto.
qed.

(* The hybrid's IND-CCA advantage against the secrecy reduction with
   either body, by hybrid_cca_second_delta. *)
local lemma cca_second (M <: HH.Body {
    -A, -HH.HV, -HH.BSV, -HH.KEM.O_CCA2_Default, -HH.RFk.RF, -HH.PRFK.PRF,
    -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default, -B2V, -C2V, -RFt.RF, -PRFF.PRF}) &m :
  islossless M.make =>
  `|Pr[HH.IND.IND_CCA_P(HH.K, HH.KEM.O_CCA2_Default, HH.BS(M, A)).main(false) @ &m : res]
    - Pr[HH.IND.IND_CCA_P(HH.K, HH.KEM.O_CCA2_Default, HH.BS(M, A)).main(true) @ &m : res]|
  <=
  `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, HH.BS(M, A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, HH.BS(M, A))).main(true) @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, HH.BS(M, A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, HH.BS(M, A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RealKey, HH.BS(M, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RealKey, HH.BS(M, A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RandKey, HH.BS(M, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RandKey, HH.BS(M, A))).main() @ &m : res]|
  + 2%r * Pr[KEM2.Correctness(K2).main() @ &m : !res].
proof.
move=> M_ll.
rewrite (hbridge (HH.BS(M, A)) false &m) (hbridge (HH.BS(M, A)) true &m).
exact (hybrid_cca_second_delta (HH.BS(M, A)) in2_sep (BS_ll M M_ll) &m).
qed.

lemma hop_secrecy_hybrid_second &m :
  `|Pr[HH.SEC(HH.RealBody, A).main() @ &m : res]
    - Pr[HH.SEC(HH.RandBody, A).main() @ &m : res]|
  <=
  `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, HH.BS(HH.RealBody, A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, HH.BS(HH.RealBody, A))).main(true) @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, HH.BS(HH.RealBody, A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, HH.BS(HH.RealBody, A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RealKey, HH.BS(HH.RealBody, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RealKey, HH.BS(HH.RealBody, A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RandKey, HH.BS(HH.RealBody, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RandKey, HH.BS(HH.RealBody, A))).main() @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, HH.BS(HH.RandBody, A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, HH.BS(HH.RandBody, A))).main(true) @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, HH.BS(HH.RandBody, A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, HH.BS(HH.RandBody, A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RealKey, HH.BS(HH.RandBody, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RealKey, HH.BS(HH.RandBody, A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RandKey, HH.BS(HH.RandBody, A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RandKey, HH.BS(HH.RandBody, A))).main() @ &m : res]|
  + `|Pr[HH.PRFk.IND(HH.PRFK.PRF, HH.CS(HH.RealBody, A)).main() @ &m : res]
    - Pr[HH.PRFk.IND(HH.RFk.RF, HH.CS(HH.RealBody, A)).main() @ &m : res]|
  + `|Pr[HH.PRFk.IND(HH.PRFK.PRF, HH.CS(HH.RandBody, A)).main() @ &m : res]
    - Pr[HH.PRFk.IND(HH.RFk.RF, HH.CS(HH.RandBody, A)).main() @ &m : res]|
  + `|Pr[HH.PRG_Real(HH.DS(A)).main() @ &m : res]
    - Pr[HH.PRG_Ideal(HH.DS(A)).main() @ &m : res]|
  + 4%r * Pr[KEM2.Correctness(K2).main() @ &m : !res].
proof.
have real_ll : islossless HH.RealBody.make by proc.
have rand_ll : islossless HH.RandBody.make by proc; auto; rewrite dpay_ll.
have := HH.hop_secrecy A pxorK pxorC dpay_funi &m.
have := cca_second HH.RealBody &m real_ll.
have := cca_second HH.RandBody &m rand_ll.
smt().
qed.

end section.

print hop_secrecy_hybrid_second.
