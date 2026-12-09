(* From one challenge to many, for any KEM.

   The library's IND-CCA game has one key pair and one challenge. A node
   key in Sphinx receives one encapsulation for every packet routed through
   it, so the notion the packet format needs has many challenges under one
   key. This file defines that game and proves it from the library's game
   by the standard hybrid argument: the advantage against q challenges is
   exactly q times the advantage of one reduction against one challenge.

   The game is the q-fold version of the library's single-stage game. All q
   challenges are handed to the adversary together with the public key, and
   the decapsulation oracle refuses each of the q challenge ciphertexts
   from the start. README.md says how this differs from a game in which
   the adversary asks for challenges one at a time.

   The file is a theory over an abstract KEM, so that HybridMulti.ec can
   clone it for the hybrid of Combiner.ec. Nothing here is specific to a
   scheme. *)

require import AllCore Distr List DInterval StdOrder StdBigop.
import RealOrder Bigreal BRA.
require (*--*) KeyEncapsulationMechanisms TotalProb.

(* A KEM in the same shape as the components of Combiner.ec: a key
   generation distribution, an encapsulation distribution for each public
   key, and a deterministic decapsulation that may fail. None of the
   distributions is assumed lossless. *)
type pk, sk, ct, key.

op kg : (pk * sk) distr.
op enc : pk -> (key * ct) distr.
op dec : sk -> ct -> key option.

(* The distribution of the random key in every game. *)
op dkey : key distr.

(* The number of challenges. The target lemma assumes it is positive. *)
op q : int.

clone KeyEncapsulationMechanisms as KEM with
  type pk_t <- pk,
  type sk_t <- sk,
  type key_t <- key,
  type ctxt_t <- ct.

clone KEM.IND as IND with
  op dkeym <- (fun _ => dkey).

(* The KEM as a module of the library's Scheme type. *)
module K : KEM.Scheme = {
  proc keygen() : pk * sk = {
    var r;

    r <$ kg;
    return r;
  }

  proc encaps(pk : pk) : key * ct = {
    var r;

    r <$ enc pk;
    return r;
  }

  proc decaps(sk : sk, c : ct) : key option = {
    return dec sk c;
  }
}.

(* The adversary of the multi-challenge game. It receives the public key
   and the whole list of challenges, each a key and a ciphertext, and has
   the same decapsulation oracle type as in the library's game. *)
module type Adv_MC (O : KEM.Oracles_CCA) = {
  proc distinguish(pk : pk, chs : (key * ct) list) : bool
}.

(* The decapsulation oracle of the multi-challenge game. It refuses every
   challenge ciphertext and answers everything else. *)
module MCO : KEM.Oracles_CCA = {
  var sk : sk
  var cts : ct list

  proc decaps(c : ct) : key option = {
    var k;

    k <- None;
    if (! (c \in cts)) {
      k <- dec sk c;
    }
    return k;
  }
}.

(* The multi-challenge IND-CCA game with a provided bit. With b = false
   every challenge carries the key encapsulated in its ciphertext; with
   b = true every challenge carries a fresh key from dkey. *)
module MC (A : Adv_MC) = {
  proc main(b : bool) : bool = {
    var r, e, k', j, chs, b';

    r <$ kg;
    chs <- [];
    j <- 0;
    while (j < q) {
      e <$ enc r.`1;
      k' <$ dkey;
      chs <- rcons chs (if b then k' else e.`1, e.`2);
      j <- j + 1;
    }
    MCO.sk <- r.`2;
    MCO.cts <- unzip2 chs;
    b' <@ A(MCO).distinguish(r.`1, chs);
    return b';
  }
}.

(* The hybrid games. In game i the first i challenges carry fresh keys and
   the rest carry real ones, so game 0 is MC with b = false and game q is
   MC with b = true. The unit argument is there to fit the module type of
   the library's total probability lemma. *)
module Hyb (A : Adv_MC) = {
  proc main(x : unit, i : int) : bool = {
    var r, e, k', j, chs, b';

    r <$ kg;
    chs <- [];
    j <- 0;
    while (j < q) {
      e <$ enc r.`1;
      k' <$ dkey;
      chs <- rcons chs (if j < i then k' else e.`1, e.`2);
      j <- j + 1;
    }
    MCO.sk <- r.`2;
    MCO.cts <- unzip2 chs;
    b' <@ A(MCO).distinguish(r.`1, chs);
    return b';
  }
}.

(* The reduction to the library's game at a fixed position RV.i. It puts
   the challenge it was given at position RV.i, makes the challenges before
   it with fresh keys and the ones after it with real keys, and answers a
   decapsulation query through its own oracle unless the query is one of
   the q challenge ciphertexts. Its own oracle refuses only the ciphertext
   it was given, which is among those, so no query it forwards is ever
   refused. *)
module RV = {
  var i : int
  var cts : ct list
}.

module RD (O : KEM.Oracles_CCA) : KEM.Oracles_CCA = {
  proc decaps(c : ct) : key option = {
    var k;

    k <- None;
    if (! (c \in RV.cts)) {
      k <@ O.decaps(c);
    }
    return k;
  }
}.

module R (A : Adv_MC) (O : KEM.Oracles_CCA) = {
  proc distinguish(pk : pk, k : key, c : ct) : bool = {
    var e, k', j, chs, b';

    chs <- [];
    j <- 0;
    while (j < RV.i) {
      e <$ enc pk;
      k' <$ dkey;
      chs <- rcons chs (k', e.`2);
      j <- j + 1;
    }
    chs <- rcons chs (k, c);
    j <- j + 1;
    while (j < q) {
      e <$ enc pk;
      k' <$ dkey;
      chs <- rcons chs (e.`1, e.`2);
      j <- j + 1;
    }
    RV.cts <- unzip2 chs;
    b' <@ A(RD(O)).distinguish(pk, chs);
    return b';
  }
}.

(* The reduction of the target lemma: R at a uniformly chosen position. It
   runs the adversary once, makes q - 1 encapsulations of its own, and
   forwards each decapsulation query at most once. *)
module B (A : Adv_MC) (O : KEM.Oracles_CCA) = {
  proc distinguish(pk : pk, k : key, c : ct) : bool = {
    var b';

    RV.i <$ drange 0 q;
    b' <@ R(A, O).distinguish(pk, k, c);
    return b';
  }
}.

clone TotalProb.TotalRange as TR with
  type input <- unit
proof *.

(* The library's game against R with the position passed as an argument,
   once for each value of the bit. *)
module Sf (A : Adv_MC) = {
  proc main(x : unit, i : int) : bool = {
    var b';

    RV.i <- i;
    b' <@ IND.IND_CCA_P(K, KEM.O_CCA2_Default, R(A)).main(false);
    return b';
  }
}.

module St (A : Adv_MC) = {
  proc main(x : unit, i : int) : bool = {
    var b';

    RV.i <- i;
    b' <@ IND.IND_CCA_P(K, KEM.O_CCA2_Default, R(A)).main(true);
    return b';
  }
}.

section.

declare module A <: Adv_MC {-MCO, -RV, -KEM.O_CCA2_Default}.

declare axiom gt0_q : 0 < q.

(* The two ends of the hybrid chain are the multi-challenge game. *)
lemma MC_false &m :
  Pr[MC(A).main(false) @ &m : res] = Pr[Hyb(A).main(tt, 0) @ &m : res].
proof.
byequiv => //; proc.
call (_: ={glob MCO}); first by sim.
wp.
while (={r, chs, j} /\ !b{1} /\ i{2} = 0 /\ 0 <= j{2}).
+ by auto => /> /#.
by auto.
qed.

lemma MC_true &m :
  Pr[MC(A).main(true) @ &m : res] = Pr[Hyb(A).main(tt, q) @ &m : res].
proof.
byequiv => //; proc.
call (_: ={glob MCO}); first by sim.
wp.
while (={r, chs, j} /\ b{1} /\ i{2} = q).
+ by auto => /> /#.
by auto.
qed.

(* What the oracles of the two sides of a hop have in common: the same
   secret key, the same refused list, and the single ciphertext the
   library's oracle refuses is on that list. *)
local equiv dec_hop :
  MCO.decaps ~ RD(KEM.O_CCA2_Default(K)).decaps :
  ={c} /\ MCO.sk{1} = KEM.O_CCA2_Default.sk{2} /\ MCO.cts{1} = RV.cts{2} /\
  KEM.O_CCA2_Default.c'{2} \in RV.cts{2}
  ==>
  ={res} /\ MCO.sk{1} = KEM.O_CCA2_Default.sk{2} /\ MCO.cts{1} = RV.cts{2} /\
  KEM.O_CCA2_Default.c'{2} \in RV.cts{2}.
proof.
by proc; inline *; auto => /> /#.
qed.

(* With the real key, R at position i is hybrid game i. *)
lemma hop_f (i0 : int) &m :
  0 <= i0 < q =>
  Pr[Hyb(A).main(tt, i0) @ &m : res] = Pr[Sf(A).main(tt, i0) @ &m : res].
proof.
move=> rng_i0.
byequiv (_: ={glob A} /\ i{1} = i0 /\ i{2} = i0 ==> ={res}) => //.
proc; inline *.
splitwhile{1} 4 : (j < i).
unroll{1} 5.
rcondt{1} 5.
+ move=> &m2; while (j <= i /\ i < q); first by auto => /> /#.
  by auto => /> /#.
swap{2} 14 -8; swap{2} [7..16] 3.
wp.
call (_:
  MCO.sk{1} = KEM.O_CCA2_Default.sk{2} /\ MCO.cts{1} = RV.cts{2} /\
  KEM.O_CCA2_Default.c'{2} \in RV.cts{2}).
+ exact dec_hop.
wp.
while (={chs, j} /\ r{1}.`1 = pk1{2} /\ i{1} < j{1} /\
       r{1}.`2 = KEM.O_CCA2_Default.sk{2} /\
       KEM.O_CCA2_Default.c'{2} \in unzip2 chs{2}).
+ auto => /> &1 &2 lt_i_j c_in _ e _ k _.
  by rewrite map_rcons mem_rcons /= c_in /#.
wp; rnd; wp; rnd.
while (={chs, j} /\ r{1} = (pk1, sk){2} /\ i{1} = RV.i{2} /\ j{1} <= i{1} /\
       i{1} < q).
+ by auto => /> /#.
auto => /> rL _; split => [/# | chs j _ nlt _ le_j _ e _ k _].
by rewrite nlt /= map_rcons mem_rcons /= /#.
qed.

(* With a fresh key, R at position i is hybrid game i + 1. *)
lemma hop_t (i0 : int) &m :
  0 <= i0 < q =>
  Pr[Hyb(A).main(tt, i0 + 1) @ &m : res] = Pr[St(A).main(tt, i0) @ &m : res].
proof.
move=> rng_i0.
byequiv (_: ={glob A} /\ i{1} = i0 + 1 /\ i{2} = i0 ==> ={res}) => //.
proc; inline *.
splitwhile{1} 4 : (j < i - 1).
unroll{1} 5.
rcondt{1} 5.
+ move=> &m2; while (j <= i - 1 /\ i - 1 < q); first by auto => /> /#.
  by auto => /> /#.
swap{2} 14 -8; swap{2} [7..16] 3.
wp.
call (_:
  MCO.sk{1} = KEM.O_CCA2_Default.sk{2} /\ MCO.cts{1} = RV.cts{2} /\
  KEM.O_CCA2_Default.c'{2} \in RV.cts{2}).
+ exact dec_hop.
wp.
while (={chs, j} /\ r{1}.`1 = pk1{2} /\ i{1} <= j{1} /\
       r{1}.`2 = KEM.O_CCA2_Default.sk{2} /\
       KEM.O_CCA2_Default.c'{2} \in unzip2 chs{2}).
+ auto => /> &1 &2 le_i_j c_in _ e _ k _.
  by rewrite map_rcons mem_rcons /= c_in /#.
wp; rnd; wp; rnd.
while (={chs, j} /\ r{1} = (pk1, sk){2} /\ i{1} - 1 = RV.i{2} /\
       j{1} <= i{1} - 1 /\ i{1} - 1 < q).
+ by auto => /> /#.
auto => /> rL _; split => [/# | chs j _ nlt _ le_j _ e _ k _].
have -> /= : j < i0 + 1 by smt().
by rewrite map_rcons mem_rcons /= /#.
qed.

(* The library's game against B is the game against R at a uniformly
   chosen position. *)
lemma rand_f &m :
  Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, B(A)).main(false) @ &m : res]
  = Pr[TR.Rand(Sf(A)).f(drange 0 q, tt) @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{1} 15 -14.
wp; call (_: ={glob RV, glob KEM.O_CCA2_Default}); first by sim.
wp; while (={chs, j, RV.i} /\ pk2{1} = pk1{2}); first by auto.
wp; while (={chs, j, RV.i} /\ pk2{1} = pk1{2}); first by auto.
by auto.
qed.

lemma rand_t &m :
  Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, B(A)).main(true) @ &m : res]
  = Pr[TR.Rand(St(A)).f(drange 0 q, tt) @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{1} 15 -14.
wp; call (_: ={glob RV, glob KEM.O_CCA2_Default}); first by sim.
wp; while (={chs, j, RV.i} /\ pk2{1} = pk1{2}); first by auto.
wp; while (={chs, j, RV.i} /\ pk2{1} = pk1{2}); first by auto.
by auto.
qed.

(* The target lemma. The advantage against q challenges is exactly q times
   the advantage of B against one challenge. There is no hypothesis on the
   KEM or on the adversary beyond the memory restriction, and none on q
   beyond being positive. *)
lemma mc_from_single &m :
  `|Pr[MC(A).main(false) @ &m : res] - Pr[MC(A).main(true) @ &m : res]|
  = q%r *
    `|Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, B(A)).main(false) @ &m : res]
      - Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, B(A)).main(true) @ &m : res]|.
proof.
have gt0_q := gt0_q.
rewrite MC_false MC_true rand_f rand_t.
rewrite (telescoping_sum (fun i => Pr[Hyb(A).main(tt, i) @ &m : res])) 1:/# /=.
rewrite (eq_big_int _ _ _
  (fun (i : int) =>
     Pr[Sf(A).main(tt, i) @ &m : res] - Pr[St(A).main(tt, i) @ &m : res])).
+ by move=> i rng_i /=; rewrite (hop_f i &m) // (hop_t i &m).
rewrite -sumrB.
rewrite (TR.total_prob_drange (Sf(A))) // (TR.total_prob_drange (St(A))) //=.
rewrite -!divr_suml -RField.mulrBl normrM.
have -> : `|inv q%r| = inv q%r by rewrite ger0_norm // invr_ge0 /#.
by field => /#.
qed.

end section.

print mc_from_single.
