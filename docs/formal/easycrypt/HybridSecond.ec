(* The hybrid is IND-CCA if its second half is.

   This is HybridFirst.ec with the roles of the halves exchanged, and with
   the same chain of games:

     IND_CCA_P(H).main(b)            = HG(M)                       (Hyb_real, Hyb_rand)
     HG(M)                           = IND_CCA_P(K2, B2(M)).main(false)  (hop_kem2)
     IND_CCA_P(K2, B2(M)).main(true) = PRF real game, C2(M)              (hop_prf2)
     PRF random game, C2(RealKey)    = PRF random game, C2(RandKey)      (hop_rf2)

   The hybrid is not symmetric in its halves: the first half's secret keys
   the PRF with index 1 and is XORed on the left. So this is a second proof
   rather than an instance of the first; it is written out in full so that
   each statement is about the hybrid exactly as defined in Combiner.ec.

   The file states the target lemma twice. hybrid_cca_second assumes the second KEM
   is perfectly correct and then every step is an equality of games.
   hybrid_cca_second_delta drops that hypothesis and pays twice the second KEM's
   decapsulation failure probability, through an up-to-bad step that needs
   the adversary to terminate. *)

require import AllCore Distr DBool FMap.
require import Combiner.

(* ---------------------------------------------------------------------- *)
(* The reduction to the second KEM's IND-CCA game. It makes the first half
   itself. For the second half it asks its own decapsulation oracle, except
   at the challenge's second ciphertext, where it uses the key the game
   handed it. *)
module B2V = {
  var sk1 : sk1
  var c2s : ct2
  var cs : ct1 * ct2
  var ks : key
}.

module B2D (O : KEM2.Oracles_CCA) : KEMH.Oracles_CCA = {
  proc decaps(c : ct1 * ct2) : key option = {
    var r, o2;

    r <- None;
    if (c <> B2V.cs) {
      if (c.`2 = B2V.c2s) {
        if (dec1 B2V.sk1 c.`1 <> None) {
          r <- Some (comb (oget (dec1 B2V.sk1 c.`1)) B2V.ks c);
        }
      } else {
        o2 <@ O.decaps(c.`2);
        if (dec1 B2V.sk1 c.`1 <> None /\ o2 <> None) {
          r <- Some (comb (oget (dec1 B2V.sk1 c.`1)) (oget o2) c);
        }
      }
    }
    return r;
  }
}.

module B2 (M : Mode) (A : INDH.Adv_INDCCA) (O : KEM2.Oracles_CCA) = {
  proc distinguish(pk : pk2, k : key, c : ct2) : bool = {
    var r1, e1, k0, b';

    r1 <$ kg1;
    e1 <$ enc1 r1.`1;
    B2V.sk1 <- r1.`2;
    B2V.c2s <- c;
    B2V.cs <- (e1.`2, c);
    B2V.ks <- k;
    k0 <@ M.ch(comb e1.`1 k (e1.`2, c));
    b' <@ A(B2D(O)).distinguish((r1.`1, pk), k0, (e1.`2, c));
    return b';
  }
}.

(* ---------------------------------------------------------------------- *)
(* The reduction to PRF security, now on the PRF instance with index 2. *)
module C2V = {
  var sk1 : sk1
  var sk2 : sk2
  var c2s : ct2
  var cs : ct1 * ct2
}.

module C2D (O : PRFt.PRF_Oracles) : KEMH.Oracles_CCA = {
  proc decaps(c : ct1 * ct2) : key option = {
    var r, y;

    r <- None;
    if (c <> C2V.cs) {
      if (c.`2 = C2V.c2s) {
        if (dec1 C2V.sk1 c.`1 <> None) {
          y <@ O.f(in2 c);
          r <- Some (Key.(+^) (F (oget (dec1 C2V.sk1 c.`1)) (in1 c)) y);
        }
      } else {
        r <- hdec (C2V.sk1, C2V.sk2) c;
      }
    }
    return r;
  }
}.

module C2 (M : Mode) (A : INDH.Adv_INDCCA) (O : PRFt.PRF_Oracles) = {
  proc distinguish() : bool = {
    var r1, e1, r2, e2, y, k0, b';

    r1 <$ kg1;
    e1 <$ enc1 r1.`1;
    r2 <$ kg2;
    e2 <$ enc2 r2.`1;
    C2V.sk1 <- r1.`2;
    C2V.sk2 <- r2.`2;
    C2V.c2s <- e2.`2;
    C2V.cs <- (e1.`2, e2.`2);
    y <@ O.f(in2 C2V.cs);
    k0 <@ M.ch(Key.(+^) (F e1.`1 (in1 C2V.cs)) y);
    b' <@ A(C2D(O)).distinguish((r1.`1, r2.`1), k0, C2V.cs);
    return b';
  }
}.

(* ---------------------------------------------------------------------- *)
(* The steps that need no hypothesis about either KEM. *)
section.

declare module A <: INDH.Adv_INDCCA {
  -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

section Generic.

declare module M <: Mode {
  -A, -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

(* With a uniform second secret, B2 is C2 running against the real PRF. *)
lemma hop_prf2 &m :
  Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(true) @ &m : res]
  = Pr[PRFt.IND(PRFF.PRF, C2(M, A)).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{2} [4..5] -3.
wp.
call (_:
  B2V.sk1{1} = C2V.sk1{2} /\
  KEM2.O_CCA2_Default.sk{1} = C2V.sk2{2} /\
  B2V.c2s{1} = C2V.c2s{2} /\
  B2V.cs{1} = C2V.cs{2} /\
  KEM2.O_CCA2_Default.c'{1} = B2V.c2s{1} /\
  B2V.ks{1} = PRFF.PRF.k{2}).
+ proc; inline *; auto => />; smt().
call (_: true).
wp; rnd; rnd; wp; rnd; wp; rnd; wp; rnd; auto => />.
qed.

end section Generic.

end section.

(* ---------------------------------------------------------------------- *)
(* The last hop, the only step that needs in2_sep. *)
section.

declare module A <: INDH.Adv_INDCCA {
  -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

(* The secure half's PRF input separates ciphertexts that share that half.
   go_in2_sep and cross_in2_sep in Combiner.ec discharge it for the Go
   combiner and for Stainton's. *)
declare axiom in2_sep (c c' : ct1 * ct2) :
  c.`2 = c'.`2 => c <> c' => in2 c <> in2 c'.

(* Once the second PRF is a random function, the challenge key is a fresh
   uniform key, for the reason given at hop_rf in HybridFirst.ec. *)
lemma hop_rf2 &m :
  Pr[PRFt.IND(RFt.RF, C2(RealKey, A)).main() @ &m : res]
  = Pr[PRFt.IND(RFt.RF, C2(RandKey, A)).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
rcondt{1} 11; first by auto => />; smt(mem_empty).
rcondt{2} 11; first by auto => />; smt(mem_empty).
wp.
call (_:
  ={C2V.sk1, C2V.sk2, C2V.c2s, C2V.cs} /\
  C2V.c2s{1} = C2V.cs{1}.`2 /\
  forall x, x <> (in2 C2V.cs{1}) => RFt.RF.m{1}.[x] = RFt.RF.m{2}.[x]).
+ proc; inline *; sp.
  if => //.
  if => //; last by auto.
  if => //.
  sp; if; first by move=> /> &1 &2 inv *; smt(in2_sep).
  + auto => /> &1 &2 inv _ _ _ _ r _.
    rewrite !get_set_sameE /= => x0 hx0.
    by rewrite !get_setE; case: (x0 = (in2 c{2})) => // _; exact: inv.
  by auto => /> &1 &2 inv *; smt(in2_sep).
wp.
rnd (fun r => Key.(+^) (F e1{1}.`1 (in1 C2V.cs{1})) r)
    (fun r => Key.(+^) (F e1{1}.`1 (in1 C2V.cs{1})) r).
wp; rnd{2}; wp; rnd; rnd; rnd; rnd; auto => />.
move=> r1 _ e1 _ r2 _ e2 _ r0 _; split => [kR _ | _ rL _]; first by rewrite xorK2l.
by rewrite xorK2l /=; smt(get_setE).
qed.

end section.

(* ---------------------------------------------------------------------- *)
(* The target lemma under perfect correctness of the second KEM. *)
section.

declare module A <: INDH.Adv_INDCCA {
  -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

(* The second KEM is perfectly correct. *)
(* The secure half's PRF input separates ciphertexts that share that half.
   go_in2_sep and cross_in2_sep in Combiner.ec discharge it for the Go
   combiner and for Stainton's. *)
declare axiom in2_sep (c c' : ct1 * ct2) :
  c.`2 = c'.`2 => c <> c' => in2 c <> in2 c'.

declare axiom dec2_correct (pk : pk2) (sk : sk2) (s : key) (c : ct2) :
  (pk, sk) \in kg2 => (s, c) \in enc2 pk => dec2 sk c = Some s.

section Generic.

declare module M <: Mode {
  -A, -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

(* With the real second secret, B2 is the hybrid game exactly. *)
lemma hop_kem2 &m :
  Pr[HG(M, A).main() @ &m : res]
  = Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{1} 1 1; swap{1} 6 -1.
swap{2} 15 -13; swap{2} 16 -9.
wp.
call (_:
  KEMH.O_CCA2_Default.sk{1} = (B2V.sk1{2}, KEM2.O_CCA2_Default.sk{2}) /\
  KEMH.O_CCA2_Default.c'{1} = B2V.cs{2} /\
  B2V.c2s{2} = B2V.cs{2}.`2 /\
  KEM2.O_CCA2_Default.c'{2} = B2V.c2s{2} /\
  dec2 KEM2.O_CCA2_Default.sk{2} B2V.c2s{2} = Some B2V.ks{2}).
+ proc; inline *; auto => />; smt().
call (_: true).
wp; rnd{2}; rnd; wp; rnd; wp; rnd; wp; rnd; auto => />.
move=> [pk sk] r2_in r1 _ [s c] e2_in *.
exact (dec2_correct pk sk s c).
qed.

end section Generic.

(* The target lemma for the second half, with the same shape as
   hybrid_cca_first. *)
lemma hybrid_cca_second &m :
  `|Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(false) @ &m : res]
    - Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(true) @ &m : res]|
  <=
  `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, A)).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, A)).main(true) @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, A)).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, A)).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RealKey, A)).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RealKey, A)).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RandKey, A)).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RandKey, A)).main() @ &m : res]|.
proof.
rewrite (Hyb_real A &m) (Hyb_rand A &m) (hop_kem2 RealKey &m) (hop_kem2 RandKey &m).
rewrite (hop_prf2 A RealKey &m) (hop_prf2 A RandKey &m).
have := hop_rf2 A in2_sep &m.
smt().
qed.

end section.

print hybrid_cca_second.

(* ---------------------------------------------------------------------- *)
(* The library's correctness game for the second KEM, followed by a key
   generation and an encapsulation of the first. As CorrX1 in
   HybridFirst.ec. *)
module CorrX2 = {
  proc main() : bool = {
    var b, r1, e1;

    b <@ KEM2.Correctness(K2).main();
    r1 <$ kg1;
    e1 <$ enc1 r1.`1;
    return b;
  }
}.

lemma corr2_ph &m :
  phoare[KEM2.Correctness(K2).main : true ==> !res]
  <= Pr[KEM2.Correctness(K2).main() @ &m : !res].
proof.
bypr => &m'; split; first by rewrite Pr[mu_ge0].
move=> _; byequiv (_: true ==> ={res}) => //.
by proc; inline *; auto.
qed.

lemma corrX2_le &m :
  Pr[CorrX2.main() @ &m : !res] <= Pr[KEM2.Correctness(K2).main() @ &m : !res].
proof.
byphoare (_: true ==> !res) => //.
proc.
seq 1 : (!b) (Pr[KEM2.Correctness(K2).main() @ &m : !res]) 1%r _ 0%r => //.
+ by call (corr2_ph &m).
by hoare; auto.
qed.

(* ---------------------------------------------------------------------- *)
(* The target lemma with a decapsulation failure rate in place of perfect
   correctness. ML-KEM, the second half of every hybrid the Go code
   defines, is not perfectly correct, so this is the form that applies to
   it. The price is one hypothesis: the adversary terminates whenever its
   oracle does. No KEM distribution needs to be lossless, so a first half
   whose key generation or encapsulation can fail, as the Go DHKEM's can on
   a bad seed, is covered; a run that fails ends the game without output. *)
section.

declare module A <: INDH.Adv_INDCCA {
  -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

(* The secure half's PRF input separates ciphertexts that share that half.
   go_in2_sep and cross_in2_sep in Combiner.ec discharge it for the Go
   combiner and for Stainton's. *)
declare axiom in2_sep (c c' : ct1 * ct2) :
  c.`2 = c'.`2 => c <> c' => in2 c <> in2 c'.

declare axiom A_ll (O <: KEMH.Oracles_CCA {-A}) :
  islossless O.decaps => islossless A(O).distinguish.


section Generic.

declare module M <: Mode {
  -A, -KEMH.O_CCA2_Default, -KEM2.O_CCA2_Default,
  -B2V, -C2V, -RFt.RF, -PRFF.PRF
}.

declare axiom M_ll : islossless M.ch.

(* As hop_kem2, except that the two games agree only when the challenge's
   second ciphertext decapsulates to the key encapsulated in it. That event
   is fixed before the adversary runs and no oracle changes it. *)
equiv kem2_upto :
  HG(M, A).main ~ IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main :
  ={glob A, glob M} /\ !b{2}
  ==> dec2 KEM2.O_CCA2_Default.sk{2} B2V.c2s{2} = Some B2V.ks{2} => ={res}.
proof.
proc; inline *.
swap{1} 1 1; swap{1} 6 -1.
swap{2} 15 -13; swap{2} 16 -9.
wp.
call (_: dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks,
  KEMH.O_CCA2_Default.sk{1} = (B2V.sk1{2}, KEM2.O_CCA2_Default.sk{2}) /\
  KEMH.O_CCA2_Default.c'{1} = B2V.cs{2} /\
  B2V.c2s{2} = B2V.cs{2}.`2 /\
  KEM2.O_CCA2_Default.c'{2} = B2V.c2s{2}).
+ exact A_ll.
+ proc; inline *; auto => />; smt().
+ by move=> &2 _; proc; inline *; auto.
+ by move=> &1; proc; inline *; auto.
call (_: true).
wp; rnd{2}; rnd; wp; rnd; wp; rnd; wp; rnd; auto => />; smt().
qed.

(* The adversary cannot touch the state the failure event reads. *)
lemma A_pres2 v1 v2 v3 :
  phoare[A(B2D(KEM2.O_CCA2_Default(K2))).distinguish :
    KEM2.O_CCA2_Default.sk = v1 /\ B2V.c2s = v2 /\ B2V.ks = v3
    ==> KEM2.O_CCA2_Default.sk = v1 /\ B2V.c2s = v2 /\ B2V.ks = v3] = 1%r.
proof.
proc (KEM2.O_CCA2_Default.sk = v1 /\ B2V.c2s = v2 /\ B2V.ks = v3) => //.
+ exact A_ll.
by proc; inline *; auto.
qed.

(* The failure event of the reduction's game is at most as likely as the
   library's correctness game failing for the second KEM. *)
lemma bad2_corr &m :
  Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m :
     dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks]
  <= Pr[KEM2.Correctness(K2).main() @ &m : !res].
proof.
apply (StdOrder.RealOrder.ler_trans Pr[CorrX2.main() @ &m : !res]); last first.
+ exact (corrX2_le &m).
byequiv => //; proc; inline *.
seq 20 11 : (dec2 KEM2.O_CCA2_Default.sk{1} B2V.c2s{1} <> Some B2V.ks{1}
             => !b{2}).
+ by wp; rnd; rnd; wp; rnd{1}; wp; rnd; wp; rnd; auto => />.
exists* KEM2.O_CCA2_Default.sk{1}, B2V.c2s{1}, B2V.ks{1}; elim* => v1 v2 v3.
wp; call{1} (A_pres2 v1 v2 v3).
call{1} M_ll.
by auto.
qed.

(* So the hybrid game and the reduction's game differ by at most the second
   KEM's decapsulation failure probability. *)
lemma kem2_close &m :
  `|Pr[HG(M, A).main() @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res]|
  <= Pr[KEM2.Correctness(K2).main() @ &m : !res].
proof.
have h0 := bad2_corr &m.
have h1 : Pr[HG(M, A).main() @ &m : res]
  <= Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m :
        res \/ dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks].
+ by byequiv kem2_upto => /#.
have h2 : Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m :
        res /\ !(dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks)]
  <= Pr[HG(M, A).main() @ &m : res].
+ byequiv (_: ={glob A, glob M} /\ !b{1} ==>
     (res /\ !(dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks)){1} => res{2}) => //.
  by symmetry; conseq kem2_upto => /#.
have h3 : Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res \/ dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks]
  <= Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res] + Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks].
+ rewrite Pr[mu_or].
  have : 0%r <= Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res /\ dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks] by rewrite Pr[mu_ge0].
  smt().
have h4 : Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res]
  = Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res /\ dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks] + Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res /\ !(dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks)].
+ by rewrite Pr[mu_split (dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks)].
have h5 : Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : res /\ dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks] <= Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(M, A)).main(false) @ &m : dec2 KEM2.O_CCA2_Default.sk B2V.c2s <> Some B2V.ks].
+ by rewrite Pr[mu_sub].
smt().
qed.

end section Generic.

(* The target lemma for the second half with ML-KEM's failure rate. It is
   hybrid_cca_second with one more term: twice the probability that an
   honest encapsulation under the second KEM fails to decapsulate, once for
   each side of the IND-CCA game. *)
lemma hybrid_cca_second_delta &m :
  `|Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(false) @ &m : res]
    - Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(true) @ &m : res]|
  <=
  `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, A)).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RealKey, A)).main(true) @ &m : res]|
  + `|Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, A)).main(false) @ &m : res]
    - Pr[IND2.IND_CCA_P(K2, KEM2.O_CCA2_Default, B2(RandKey, A)).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RealKey, A)).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RealKey, A)).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C2(RandKey, A)).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C2(RandKey, A)).main() @ &m : res]|
  + 2%r * Pr[KEM2.Correctness(K2).main() @ &m : !res].
proof.
have real_ll : islossless RealKey.ch by proc.
have rand_ll : islossless RandKey.ch by proc; auto; rewrite dkey_ll.
have := kem2_close RealKey real_ll &m.
have := kem2_close RandKey rand_ll &m.
rewrite (Hyb_real A &m) (Hyb_rand A &m).
rewrite (hop_prf2 A RealKey &m) (hop_prf2 A RandKey &m).
have := hop_rf2 A in2_sep &m.
smt().
qed.

end section.

print hybrid_cca_second_delta.
