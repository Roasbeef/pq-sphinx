(* The combiner result carried to q challenges.

   MultiChal.ec proves, for any KEM given by three operators, that the
   advantage against q challenges is q times the advantage of a reduction
   against one. This file applies it to the hybrid of Combiner.ec and then
   applies the combiner lemmas of HybridFirst.ec and HybridSecond.ec to
   that reduction, so the hybrid's multi-challenge advantage is bounded by
   q times the bound those lemmas give.

   The hybrid of Combiner.ec is a module whose key generation and
   encapsulation each draw two samples. MultiChal.ec wants one distribution
   for each. The first part of this file writes those two distributions
   down (hkg and henc) and proves that sampling from them is the hybrid's
   own code (kg_eq, enc_eq), so that the library's game for the hybrid
   module H is the game MultiChal.ec talks about (bridge). *)

require import AllCore Distr DBool FMap List.
require import Combiner HybridFirst HybridSecond.
require (*--*) MultiChal.

(* The hybrid's key generation and encapsulation as distributions: the
   product of the two halves, with the results arranged as H arranges
   them. *)
op hkg_f (r : (pk1 * sk1) * (pk2 * sk2)) : (pk1 * pk2) * (sk1 * sk2) =
  ((r.`1.`1, r.`2.`1), (r.`1.`2, r.`2.`2)).

op hkg : ((pk1 * pk2) * (sk1 * sk2)) distr = dmap (kg1 `*` kg2) hkg_f.

op henc_f (e : (key * ct1) * (key * ct2)) : key * (ct1 * ct2) =
  (comb e.`1.`1 e.`2.`1 (e.`1.`2, e.`2.`2), (e.`1.`2, e.`2.`2)).

op henc (pk : pk1 * pk2) : (key * (ct1 * ct2)) distr =
  dmap (enc1 pk.`1 `*` enc2 pk.`2) henc_f.

(* The multi-challenge theory for the hybrid. The number of challenges
   stays a parameter. *)
clone MultiChal as MCH with
  type pk <- pk1 * pk2,
  type sk <- sk1 * sk2,
  type ct <- ct1 * ct2,
  type key <- key,
  op kg <- hkg,
  op enc <- henc,
  op dec <- hdec,
  op dkey <- dkey.

(* Two samples in sequence are one sample from the product. *)
lemma prod_seq ['a 'b] (da : 'a distr) (db : 'b distr) :
  dlet da (fun (a : 'a) => dmap db (fun (b : 'b) => (a, b))) = da `*` db.
proof. by rewrite dprod_dlet. qed.

lemma kg_pr (a : (pk1 * pk2) * (sk1 * sk2)) &m :
  Pr[H.keygen() @ &m : res = a] = mu1 hkg a.
proof.
byphoare => //; proc.
rndsem 0.
rnd (pred1 a \o hkg_f); skip => /> .
by rewrite prod_seq /hkg dmap1E.
qed.

lemma kgo_pr (a : (pk1 * pk2) * (sk1 * sk2)) &m :
  Pr[MCH.K.keygen() @ &m : res = a] = mu1 hkg a.
proof. by byphoare => //; proc; rnd (pred1 a); skip. qed.

equiv kg_eq : MCH.K.keygen ~ H.keygen : true ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 a.
by rewrite (kg_pr a &2) (kgo_pr a &1).
qed.

lemma enc_pr (pk0 : pk1 * pk2) (a : key * (ct1 * ct2)) &m :
  Pr[H.encaps(pk0) @ &m : res = a] = mu1 (henc pk0) a.
proof.
byphoare (_: pk = pk0 ==> res = a) => //; proc.
rndsem 0.
rnd (pred1 a \o henc_f); skip => /> .
by rewrite prod_seq /henc dmap1E.
qed.

lemma enco_pr (pk0 : pk1 * pk2) (a : key * (ct1 * ct2)) &m :
  Pr[MCH.K.encaps(pk0) @ &m : res = a] = mu1 (henc pk0) a.
proof.
by byphoare (_: pk = pk0 ==> res = a) => //; proc; rnd (pred1 a); skip.
qed.

equiv enc_eq : MCH.K.encaps ~ H.encaps : ={pk} ==> ={res}.
proof.
bypr (res{1}) (res{2}) => // &1 &2 a ->.
by rewrite (enc_pr pk{2} a &2) (enco_pr pk{2} a &1).
qed.

(* The single-challenge game of MultiChal.ec's clone is the library game
   for the hybrid module H that the combiner lemmas are about. *)
lemma bridge (D <: INDH.Adv_INDCCA {-MCH.KEM.O_CCA2_Default, -KEMH.O_CCA2_Default})
  (b0 : bool) &m :
  Pr[MCH.IND.IND_CCA_P(MCH.K, MCH.KEM.O_CCA2_Default, D).main(b0) @ &m : res]
  = Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, D).main(b0) @ &m : res].
proof.
byequiv => //; proc.
call (_: MCH.KEM.O_CCA2_Default.sk{1} = KEMH.O_CCA2_Default.sk{2} /\
         MCH.KEM.O_CCA2_Default.c'{1} = KEMH.O_CCA2_Default.c'{2}).
+ by proc; inline *; auto => /> /#.
inline MCH.KEM.O_CCA2_Default(MCH.K).init KEMH.O_CCA2_Default(H).init.
wp; rnd; call enc_eq; call kg_eq.
by auto.
qed.

(* ---------------------------------------------------------------------- *)
(* The hybrid against q challenges, first half secure. *)
section.

declare module A <: MCH.Adv_MC {
  -MCH.MCO, -MCH.RV, -MCH.KEM.O_CCA2_Default,
  -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

declare axiom gt0_q : 0 < MCH.q.

declare axiom in1_sep (c c' : ct1 * ct2) :
  c.`1 = c'.`1 => c <> c' => in1 c <> in1 c'.

declare axiom dec1_correct (pk : pk1) (sk : sk1) (s : key) (c : ct1) :
  (pk, sk) \in kg1 => (s, c) \in enc1 pk => dec1 sk c = Some s.

(* The hybrid's advantage against q challenges is at most q times the
   bound of hybrid_cca_first, with the multi-challenge reduction MCH.B(A)
   in the place of the single-challenge adversary. *)
lemma hybrid_mc_first &m :
  `|Pr[MCH.MC(A).main(false) @ &m : res] - Pr[MCH.MC(A).main(true) @ &m : res]|
  <=
  MCH.q%r * (
  `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, MCH.B(A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, MCH.B(A))).main(true) @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, MCH.B(A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, MCH.B(A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RealKey, MCH.B(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RealKey, MCH.B(A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RandKey, MCH.B(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RandKey, MCH.B(A))).main() @ &m : res]|).
proof.
rewrite (MCH.mc_from_single A gt0_q &m).
rewrite (bridge (MCH.B(A)) false &m) (bridge (MCH.B(A)) true &m).
have h := hybrid_cca_first (MCH.B(A)) in1_sep dec1_correct &m.
have gt0_q := gt0_q.
by apply StdOrder.RealOrder.ler_wpmul2l => // /#.
qed.

end section.

print hybrid_mc_first.

(* ---------------------------------------------------------------------- *)
(* The hybrid against q challenges, first half secure, with a
   decapsulation failure rate in place of perfect correctness. The lemma it
   rests on needs its adversary to terminate, and here that adversary is
   the reduction MCH.B(A), which makes q - 1 hybrid encapsulations. So this
   form assumes both encapsulation distributions are lossless, which the
   single-challenge form did not. *)
section.

declare module A <: MCH.Adv_MC {
  -MCH.MCO, -MCH.RV, -MCH.KEM.O_CCA2_Default,
  -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

declare axiom gt0_q : 0 < MCH.q.

declare axiom in1_sep (c c' : ct1 * ct2) :
  c.`1 = c'.`1 => c <> c' => in1 c <> in1 c'.

declare axiom enc1_ll (pk : pk1) : is_lossless (enc1 pk).

declare axiom enc2_ll (pk : pk2) : is_lossless (enc2 pk).

declare axiom A_ll (O <: MCH.KEM.Oracles_CCA {-A}) :
  islossless O.decaps => islossless A(O).distinguish.

(* The reduction terminates when the adversary does. *)
lemma B_ll (O <: KEMH.Oracles_CCA {-A, -MCH.RV}) :
  islossless O.decaps => islossless MCH.B(A, O).distinguish.
proof.
move=> O_ll; proc; inline MCH.R(A, O).distinguish.
have henc_ll : forall pk, is_lossless (henc pk).
+ by move=> pk; rewrite /henc dmap_ll dprod_ll enc1_ll enc2_ll.
wp; call (A_ll (MCH.RD(O)) _).
+ by proc; sp; if => //; call O_ll.
wp.
while true (MCH.q - j).
+ by move=> z; wp; rnd; rnd; skip => />; smt(dkey_ll).
wp.
while true (MCH.RV.i - j).
+ by move=> z; wp; rnd; rnd; skip => />; smt(dkey_ll).
wp; rnd predT; skip => />.
by rewrite drange_ll 1:gt0_q /= /#.
qed.

(* As hybrid_mc_second, with twice the first KEM's decapsulation failure
   probability added inside the factor q. *)
lemma hybrid_mc_first_delta &m :
  `|Pr[MCH.MC(A).main(false) @ &m : res] - Pr[MCH.MC(A).main(true) @ &m : res]|
  <=
  MCH.q%r * (
  `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, MCH.B(A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, MCH.B(A))).main(true) @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, MCH.B(A))).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, MCH.B(A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RealKey, MCH.B(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RealKey, MCH.B(A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RandKey, MCH.B(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RandKey, MCH.B(A))).main() @ &m : res]|
  + 2%r * Pr[KEM1.Correctness(K1).main() @ &m : !res]).
proof.
rewrite (MCH.mc_from_single A gt0_q &m).
rewrite (bridge (MCH.B(A)) false &m) (bridge (MCH.B(A)) true &m).
have h := hybrid_cca_first_delta (MCH.B(A)) in1_sep B_ll &m.
have gt0_q := gt0_q.
by apply StdOrder.RealOrder.ler_wpmul2l => // /#.
qed.

end section.

print hybrid_mc_first_delta.

(* ---------------------------------------------------------------------- *)
(* The hybrid against q challenges, second half secure. *)
section.

declare module A <: MCH.Adv_MC {
  -MCH.MCO, -MCH.RV, -MCH.KEM.O_CCA2_Default,
  -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

declare axiom gt0_q : 0 < MCH.q.

declare axiom in2_sep (c c' : ct1 * ct2) :
  c.`2 = c'.`2 => c <> c' => in2 c <> in2 c'.

declare axiom dec2_correct (pk : pk2) (sk : sk2) (s : key) (c : ct2) :
  (pk, sk) \in kg2 => (s, c) \in enc2 pk => dec2 sk c = Some s.

(* The hybrid's advantage against q challenges is at most q times the
   bound of hybrid_cca_second, with the multi-challenge reduction MCH.B(A)
   in the place of the single-challenge adversary. *)
lemma hybrid_mc_second &m :
  `|Pr[MCH.MC(A).main(false) @ &m : res] - Pr[MCH.MC(A).main(true) @ &m : res]|
  <=
  MCH.q%r * (
  `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, MCH.B(A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, MCH.B(A))).main(true) @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, MCH.B(A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, MCH.B(A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RealKey, MCH.B(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RealKey, MCH.B(A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RandKey, MCH.B(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RandKey, MCH.B(A))).main() @ &m : res]|).
proof.
rewrite (MCH.mc_from_single A gt0_q &m).
rewrite (bridge (MCH.B(A)) false &m) (bridge (MCH.B(A)) true &m).
have h := hybrid_cca_second (MCH.B(A)) in2_sep dec2_correct &m.
have gt0_q := gt0_q.
by apply StdOrder.RealOrder.ler_wpmul2l => // /#.
qed.

end section.

print hybrid_mc_second.

(* ---------------------------------------------------------------------- *)
(* The hybrid against q challenges, second half secure, with a
   decapsulation failure rate in place of perfect correctness. The lemma it
   rests on needs its adversary to terminate, and here that adversary is
   the reduction MCH.B(A), which makes q - 1 hybrid encapsulations. So this
   form assumes both encapsulation distributions are lossless, which the
   single-challenge form did not. *)
section.

declare module A <: MCH.Adv_MC {
  -MCH.MCO, -MCH.RV, -MCH.KEM.O_CCA2_Default,
  -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

declare axiom gt0_q : 0 < MCH.q.

declare axiom in2_sep (c c' : ct1 * ct2) :
  c.`2 = c'.`2 => c <> c' => in2 c <> in2 c'.

declare axiom enc1_ll (pk : pk1) : is_lossless (enc1 pk).

declare axiom enc2_ll (pk : pk2) : is_lossless (enc2 pk).

declare axiom A_ll (O <: MCH.KEM.Oracles_CCA {-A}) :
  islossless O.decaps => islossless A(O).distinguish.

(* The reduction terminates when the adversary does. *)
lemma B2_ll (O <: KEMH.Oracles_CCA {-A, -MCH.RV}) :
  islossless O.decaps => islossless MCH.B(A, O).distinguish.
proof.
move=> O_ll; proc; inline MCH.R(A, O).distinguish.
have henc_ll : forall pk, is_lossless (henc pk).
+ by move=> pk; rewrite /henc dmap_ll dprod_ll enc1_ll enc2_ll.
wp; call (A_ll (MCH.RD(O)) _).
+ by proc; sp; if => //; call O_ll.
wp.
while true (MCH.q - j).
+ by move=> z; wp; rnd; rnd; skip => />; smt(dkey_ll).
wp.
while true (MCH.RV.i - j).
+ by move=> z; wp; rnd; rnd; skip => />; smt(dkey_ll).
wp; rnd predT; skip => />.
by rewrite drange_ll 1:gt0_q /= /#.
qed.

(* As hybrid_mc_second, with twice the second KEM's decapsulation failure
   probability added inside the factor q. *)
lemma hybrid_mc_second_delta &m :
  `|Pr[MCH.MC(A).main(false) @ &m : res] - Pr[MCH.MC(A).main(true) @ &m : res]|
  <=
  MCH.q%r * (
  `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, MCH.B(A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, MCH.B(A))).main(true) @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, MCH.B(A))).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, MCH.B(A))).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RealKey, MCH.B(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RealKey, MCH.B(A))).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RandKey, MCH.B(A))).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RandKey, MCH.B(A))).main() @ &m : res]|
  + 2%r * Pr[KEM2.Correctness(K2).main() @ &m : !res]).
proof.
rewrite (MCH.mc_from_single A gt0_q &m).
rewrite (bridge (MCH.B(A)) false &m) (bridge (MCH.B(A)) true &m).
have h := hybrid_cca_second_delta (MCH.B(A)) in2_sep B2_ll &m.
have gt0_q := gt0_q.
by apply StdOrder.RealOrder.ler_wpmul2l => // /#.
qed.

end section.

print hybrid_mc_second_delta.
