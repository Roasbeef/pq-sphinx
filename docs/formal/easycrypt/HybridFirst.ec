(* The hybrid is IND-CCA if its first half is.

   The proof is a chain of four exact game equalities and two assumption
   steps, written once for either Mode so the same reductions serve both
   sides of the IND-CCA game:

     IND_CCA_P(H).main(b)            = HG(M)                       (Hyb_real, Hyb_rand)
     HG(M)                           = IND_CCA_P(K1, B1(M)).main(false)  (hop_kem)
     IND_CCA_P(K1, B1(M)).main(true) = PRF real game, C1(M)              (hop_prf)
     PRF random game, C1(RealKey)    = PRF random game, C1(RandKey)      (hop_rf)

   Hyb_real and Hyb_rand are in Combiner.ec, since both proofs use them.

   The file states the target lemma twice. hybrid_cca_first assumes the first KEM
   is perfectly correct and then every step is an equality of games.
   hybrid_cca_first_delta drops that hypothesis and pays twice the first KEM's
   decapsulation failure probability, through an up-to-bad step that needs
   the adversary to terminate.

   The first half's IND-CCA advantage pays for replacing its secret with a
   uniform key, the PRF advantage pays for replacing HMAC under that key with
   a random function, and the last equality holds because the random
   function is never queried at the challenge ciphertext again. *)

require import AllCore Distr DBool FMap.
require import Combiner.

(* ---------------------------------------------------------------------- *)
(* The reduction to the first KEM's IND-CCA game. It makes the second half
   itself, so it can decapsulate the second half of any query. For the first
   half it asks its own decapsulation oracle, except at the challenge's first
   ciphertext, which that oracle refuses; there it uses the key the game
   handed it. That is exact only if the honest key decapsulates back to
   itself, which is the correctness hypothesis below. *)
module B1V = {
  var sk2 : sk2
  var c1s : ct1
  var cs : ct1 * ct2
  var ks : key
}.

module B1D (O : KEM1.Oracles_CCA) : KEMH.Oracles_CCA = {
  proc decaps(c : ct1 * ct2) : key option = {
    var r, o1;

    r <- None;
    if (c <> B1V.cs) {
      if (c.`1 = B1V.c1s) {
        if (dec2 B1V.sk2 c.`2 <> None) {
          r <- Some (comb B1V.ks (oget (dec2 B1V.sk2 c.`2)) c);
        }
      } else {
        o1 <@ O.decaps(c.`1);
        if (o1 <> None /\ dec2 B1V.sk2 c.`2 <> None) {
          r <- Some (comb (oget o1) (oget (dec2 B1V.sk2 c.`2)) c);
        }
      }
    }
    return r;
  }
}.

module B1 (M : Mode) (A : INDH.Adv_INDCCA) (O : KEM1.Oracles_CCA) = {
  proc distinguish(pk : pk1, k : key, c : ct1) : bool = {
    var r2, e2, k0, b';

    r2 <$ kg2;
    e2 <$ enc2 r2.`1;
    B1V.sk2 <- r2.`2;
    B1V.c1s <- c;
    B1V.cs <- (c, e2.`2);
    B1V.ks <- k;
    k0 <@ M.ch(comb k e2.`1 (c, e2.`2));
    b' <@ A(B1D(O)).distinguish((pk, r2.`1), k0, (c, e2.`2));
    return b';
  }
}.

(* ---------------------------------------------------------------------- *)
(* The reduction to PRF security. It makes both halves itself. Wherever the
   first half's secret is the challenge's, it asks the PRF oracle for the
   first PRF output instead of computing it. *)
module C1V = {
  var sk1 : sk1
  var sk2 : sk2
  var c1s : ct1
  var cs : ct1 * ct2
}.

module C1D (O : PRFt.PRF_Oracles) : KEMH.Oracles_CCA = {
  proc decaps(c : ct1 * ct2) : key option = {
    var r, y;

    r <- None;
    if (c <> C1V.cs) {
      if (c.`1 = C1V.c1s) {
        if (dec2 C1V.sk2 c.`2 <> None) {
          y <@ O.f(in1 c);
          r <- Some (Key.(+^) y (F (oget (dec2 C1V.sk2 c.`2)) (in2 c)));
        }
      } else {
        r <- hdec (C1V.sk1, C1V.sk2) c;
      }
    }
    return r;
  }
}.

module C1 (M : Mode) (A : INDH.Adv_INDCCA) (O : PRFt.PRF_Oracles) = {
  proc distinguish() : bool = {
    var r1, e1, r2, e2, y, k0, b';

    r1 <$ kg1;
    e1 <$ enc1 r1.`1;
    r2 <$ kg2;
    e2 <$ enc2 r2.`1;
    C1V.sk1 <- r1.`2;
    C1V.sk2 <- r2.`2;
    C1V.c1s <- e1.`2;
    C1V.cs <- (e1.`2, e2.`2);
    y <@ O.f(in1 C1V.cs);
    k0 <@ M.ch(Key.(+^) y (F e2.`1 (in2 C1V.cs)));
    b' <@ A(C1D(O)).distinguish((r1.`1, r2.`1), k0, C1V.cs);
    return b';
  }
}.

(* ---------------------------------------------------------------------- *)
(* The steps that need no hypothesis about either KEM. *)
section.

declare module A <: INDH.Adv_INDCCA {
  -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

section Generic.

declare module M <: Mode {
  -A, -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

(* With a uniform first secret, B1 is C1 running against the real PRF. *)
lemma hop_prf &m :
  Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(true) @ &m : res]
  = Pr[PRFt.IND(PRFF.PRF, C1(M, A)).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{2} 1 2.
wp.
call (_:
  KEM1.O_CCA2_Default.sk{1} = C1V.sk1{2} /\
  B1V.sk2{1} = C1V.sk2{2} /\
  B1V.c1s{1} = C1V.c1s{2} /\
  B1V.cs{1} = C1V.cs{2} /\
  KEM1.O_CCA2_Default.c'{1} = B1V.c1s{1} /\
  B1V.ks{1} = PRFF.PRF.k{2}).
+ proc; inline *; auto => />; smt().
call (_: true).
wp; rnd; rnd; wp; rnd; wp; rnd; wp; rnd; auto => />.
qed.

end section Generic.

end section.

(* ---------------------------------------------------------------------- *)
(* The last hop, the only step that needs in1_sep. *)
section.

declare module A <: INDH.Adv_INDCCA {
  -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

(* The secure half's PRF input separates ciphertexts that share that half.
   go_in1_sep and cross_in1_sep in Combiner.ec discharge it for the Go
   combiner and for Stainton's. *)
declare axiom in1_sep (c c' : ct1 * ct2) :
  c.`1 = c'.`1 => c <> c' => in1 c <> in1 c'.

(* Once the first PRF is a random function, the challenge key is that
   function at the challenge ciphertext XORed with something the adversary
   could compute. No decapsulation query reaches the function at that point,
   since the oracle refuses the challenge ciphertext and the first PRF is
   only queried at in1 c for the query c. So that value is a fresh uniform
   key, and the XOR with it is too: the real and fresh modes coincide. *)
lemma hop_rf &m :
  Pr[PRFt.IND(RFt.RF, C1(RealKey, A)).main() @ &m : res]
  = Pr[PRFt.IND(RFt.RF, C1(RandKey, A)).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
rcondt{1} 11; first by auto => />; smt(mem_empty).
rcondt{2} 11; first by auto => />; smt(mem_empty).
wp.
call (_:
  ={C1V.sk1, C1V.sk2, C1V.c1s, C1V.cs} /\
  C1V.c1s{1} = C1V.cs{1}.`1 /\
  forall x, x <> (in1 C1V.cs{1}) => RFt.RF.m{1}.[x] = RFt.RF.m{2}.[x]).
+ proc; inline *; sp.
  if => //.
  if => //; last by auto.
  if => //.
  sp; if; first by move=> /> &1 &2 inv *; smt(in1_sep).
  + auto => /> &1 &2 inv _ _ _ _ r _.
    rewrite !get_set_sameE /= => x0 hx0.
    by rewrite !get_setE; case: (x0 = (in1 c{2})) => // _; exact: inv.
  by auto => /> &1 &2 inv *; smt(in1_sep).
wp.
rnd (fun r => Key.(+^) r (F e2{1}.`1 (in2 C1V.cs{1})))
    (fun r => Key.(+^) r (F e2{1}.`1 (in2 C1V.cs{1}))).
wp; rnd{2}; wp; rnd; rnd; rnd; rnd; auto => />.
move=> r1 _ e1 _ r2 _ e2 _ r0 _; split => [kR _ | _ rL _]; first by rewrite xorK2.
by rewrite xorK2 /=; smt(get_setE).
qed.

end section.

(* ---------------------------------------------------------------------- *)
(* The target lemma under perfect correctness of the first KEM. *)
section.

declare module A <: INDH.Adv_INDCCA {
  -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

(* The first KEM is perfectly correct: an honestly generated key always
   decapsulates back. README.md says which KEMs meet this. *)
(* The secure half's PRF input separates ciphertexts that share that half.
   go_in1_sep and cross_in1_sep in Combiner.ec discharge it for the Go
   combiner and for Stainton's. *)
declare axiom in1_sep (c c' : ct1 * ct2) :
  c.`1 = c'.`1 => c <> c' => in1 c <> in1 c'.

declare axiom dec1_correct (pk : pk1) (sk : sk1) (s : key) (c : ct1) :
  (pk, sk) \in kg1 => (s, c) \in enc1 pk => dec1 sk c = Some s.

section Generic.

declare module M <: Mode {
  -A, -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

(* With the real first secret, B1 is the hybrid game exactly. *)
lemma hop_kem &m :
  Pr[HG(M, A).main() @ &m : res]
  = Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{2} 15 -11; swap{2} 16 -9.
wp.
call (_:
  KEMH.O_CCA2_Default.sk{1} = (KEM1.O_CCA2_Default.sk{2}, B1V.sk2{2}) /\
  KEMH.O_CCA2_Default.c'{1} = B1V.cs{2} /\
  B1V.c1s{2} = B1V.cs{2}.`1 /\
  KEM1.O_CCA2_Default.c'{2} = B1V.c1s{2} /\
  dec1 KEM1.O_CCA2_Default.sk{2} B1V.c1s{2} = Some B1V.ks{2}).
+ proc; inline *; auto => />; smt().
call (_: true).
wp; rnd{2}; rnd; wp; rnd; wp; rnd; wp; rnd; auto => />.
move=> [pk sk] r1_in r2 _ [s c] e1_in *.
exact (dec1_correct pk sk s c).
qed.

end section Generic.

(* The target lemma for the first half. The hybrid's IND-CCA advantage, in
   the library's provided-bit form, is at most the first KEM's IND-CCA
   advantage against B1 in each mode plus the PRF advantage against C1 in
   each mode. Every reduction runs the adversary once and answers each of its
   decapsulation queries with at most one query of its own. *)
lemma hybrid_cca_first &m :
  `|Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(false) @ &m : res]
    - Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(true) @ &m : res]|
  <=
  `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, A)).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, A)).main(true) @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, A)).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, A)).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RealKey, A)).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RealKey, A)).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RandKey, A)).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RandKey, A)).main() @ &m : res]|.
proof.
rewrite (Hyb_real A &m) (Hyb_rand A &m) (hop_kem RealKey &m) (hop_kem RandKey &m).
rewrite (hop_prf A RealKey &m) (hop_prf A RandKey &m).
have := hop_rf A in1_sep &m.
smt().
qed.

end section.

print hybrid_cca_first.

(* ---------------------------------------------------------------------- *)
(* The library's correctness game for the first KEM, followed by a key
   generation and an encapsulation of the second. Its failure probability is
   at most the correctness game's, with no assumption on the second KEM's
   distributions (corrX1_le): if they can fail to produce a result, runs are
   only lost. *)
module CorrX1 = {
  proc main() : bool = {
    var b, r2, e2;

    b <@ KEM1.Correctness(K1).main();
    r2 <$ kg2;
    e2 <$ enc2 r2.`1;
    return b;
  }
}.

lemma corr1_ph &m :
  phoare[KEM1.Correctness(K1).main : true ==> !res]
  <= Pr[KEM1.Correctness(K1).main() @ &m : !res].
proof.
bypr => &m'; split; first by rewrite Pr[mu_ge0].
move=> _; byequiv (_: true ==> ={res}) => //.
by proc; inline *; auto.
qed.

lemma corrX1_le &m :
  Pr[CorrX1.main() @ &m : !res] <= Pr[KEM1.Correctness(K1).main() @ &m : !res].
proof.
byphoare (_: true ==> !res) => //.
proc.
seq 1 : (!b) (Pr[KEM1.Correctness(K1).main() @ &m : !res]) 1%r _ 0%r => //.
+ by call (corr1_ph &m).
by hoare; auto.
qed.

(* ---------------------------------------------------------------------- *)
(* The target lemma with a decapsulation failure rate in place of perfect
   correctness, for a first KEM that is not perfectly correct. The price is
   one hypothesis: the adversary terminates whenever its oracle does. No KEM
   distribution needs to be lossless, so a KEM whose key generation or
   encapsulation can fail, as the Go DHKEM's can on a bad seed, is covered;
   a run that fails ends the game without output. *)
section.

declare module A <: INDH.Adv_INDCCA {
  -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

(* The secure half's PRF input separates ciphertexts that share that half.
   go_in1_sep and cross_in1_sep in Combiner.ec discharge it for the Go
   combiner and for Stainton's. *)
declare axiom in1_sep (c c' : ct1 * ct2) :
  c.`1 = c'.`1 => c <> c' => in1 c <> in1 c'.

declare axiom A_ll (O <: KEMH.Oracles_CCA {-A}) :
  islossless O.decaps => islossless A(O).distinguish.


(* The adversary cannot touch the state the failure event reads. *)
lemma A_pres1 v1 v2 v3 :
  phoare[A(B1D(KEM1.O_CCA2_Default(K1))).distinguish :
    KEM1.O_CCA2_Default.sk = v1 /\ B1V.c1s = v2 /\ B1V.ks = v3
    ==> KEM1.O_CCA2_Default.sk = v1 /\ B1V.c1s = v2 /\ B1V.ks = v3] = 1%r.
proof.
proc (KEM1.O_CCA2_Default.sk = v1 /\ B1V.c1s = v2 /\ B1V.ks = v3) => //.
+ exact A_ll.
by proc; inline *; auto.
qed.

section Generic.

declare module M <: Mode {
  -A, -KEMH.O_CCA2_Default, -KEM1.O_CCA2_Default,
  -B1V, -C1V, -RFt.RF, -PRFF.PRF
}.

declare axiom M_ll : islossless M.ch.

(* As hop_kem, except that the two games agree only when the challenge's
   first ciphertext decapsulates to the key encapsulated in it. That event
   is fixed before the adversary runs and no oracle changes it. *)
equiv kem1_upto :
  HG(M, A).main ~ IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main :
  ={glob A, glob M} /\ !b{2}
  ==> dec1 KEM1.O_CCA2_Default.sk{2} B1V.c1s{2} = Some B1V.ks{2} => ={res}.
proof.
proc; inline *.
swap{2} 15 -11; swap{2} 16 -9.
wp.
call (_: dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks,
  KEMH.O_CCA2_Default.sk{1} = (KEM1.O_CCA2_Default.sk{2}, B1V.sk2{2}) /\
  KEMH.O_CCA2_Default.c'{1} = B1V.cs{2} /\
  B1V.c1s{2} = B1V.cs{2}.`1 /\
  KEM1.O_CCA2_Default.c'{2} = B1V.c1s{2}).
+ exact A_ll.
+ proc; inline *; auto => />; smt().
+ by move=> &2 _; proc; inline *; auto.
+ by move=> &1; proc; inline *; auto.
call (_: true).
wp; rnd{2}; rnd; wp; rnd; wp; rnd; wp; rnd; auto => />; smt().
qed.

(* The failure event of the reduction's game is at most as likely as the
   library's correctness game failing for the first KEM. *)
lemma bad1_corr &m :
  Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks]
  <= Pr[KEM1.Correctness(K1).main() @ &m : !res].
proof.
apply (StdOrder.RealOrder.ler_trans Pr[CorrX1.main() @ &m : !res]); last first.
+ exact (corrX1_le &m).
byequiv => //; proc; inline *.
seq 20 11 : (dec1 KEM1.O_CCA2_Default.sk{1} B1V.c1s{1} <> Some B1V.ks{1}
             => !b{2}).
+ wp; rnd; rnd; wp; rnd{1}; wp; rnd; wp; rnd; auto => />.
exists* KEM1.O_CCA2_Default.sk{1}, B1V.c1s{1}, B1V.ks{1}; elim* => v1 v2 v3.
wp; call{1} (A_pres1 v1 v2 v3).
call{1} M_ll.
by auto.
qed.

(* So the hybrid game and the reduction's game differ by at most the first
   KEM's decapsulation failure probability. *)
lemma kem1_close &m :
  `|Pr[HG(M, A).main() @ &m : res] - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res]|
  <= Pr[KEM1.Correctness(K1).main() @ &m : !res].
proof.
have h0 := bad1_corr &m.
have h1 : Pr[HG(M, A).main() @ &m : res] <= Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res \/ dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks].
+ by byequiv kem1_upto => /#.
have h2 : Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res /\ !(dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks)] <= Pr[HG(M, A).main() @ &m : res].
+ byequiv (_: ={glob A, glob M} /\ !b{1} ==>
     (res /\ !(dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks)){1} => res{2}) => //.
  by symmetry; conseq kem1_upto => /#.
have h3 : Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res \/ dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks] <= Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res] + Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks].
+ rewrite Pr[mu_or].
  have : 0%r <= Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res /\ dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks] by rewrite Pr[mu_ge0].
  smt().
have h4 : Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res] = Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res /\ dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks] + Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res /\ !(dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks)].
+ by rewrite Pr[mu_split (dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks)].
have h5 : Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : res /\ dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks] <= Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(M, A)).main(false) @ &m : dec1 KEM1.O_CCA2_Default.sk B1V.c1s <> Some B1V.ks].
+ by rewrite Pr[mu_sub].
smt().
qed.

end section Generic.

(* The target lemma for the first half with a failure rate. *)
lemma hybrid_cca_first_delta &m :
  `|Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(false) @ &m : res]
    - Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(true) @ &m : res]|
  <=
  `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, A)).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RealKey, A)).main(true) @ &m : res]|
  + `|Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, A)).main(false) @ &m : res]
    - Pr[IND1.IND_CCA_P(K1, KEM1.O_CCA2_Default, B1(RandKey, A)).main(true) @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RealKey, A)).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RealKey, A)).main() @ &m : res]|
  + `|Pr[PRFt.IND(PRFF.PRF, C1(RandKey, A)).main() @ &m : res]
    - Pr[PRFt.IND(RFt.RF, C1(RandKey, A)).main() @ &m : res]|
  + 2%r * Pr[KEM1.Correctness(K1).main() @ &m : !res].
proof.
have real_ll : islossless RealKey.ch by proc.
have rand_ll : islossless RandKey.ch by proc; auto; rewrite dkey_ll.
have := kem1_close RealKey real_ll &m.
have := kem1_close RandKey rand_ll &m.
rewrite (Hyb_real A &m) (Hyb_rand A &m).
rewrite (hop_prf A RealKey &m) (hop_prf A RandKey &m).
have := hop_rf A in1_sep &m.
smt().
qed.

end section.

print hybrid_cca_first_delta.
