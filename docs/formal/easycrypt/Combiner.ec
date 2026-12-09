(* The hybrid KEM of kem/hybrid.go and the games its security is stated in.

   This file holds definitions only. The proofs are in HybridFirst.ec and
   HybridSecond.ec, one for each half being the secure one, and the negative
   control is in XorAttack.ec. Keeping the definitions apart means both proofs
   are about the same hybrid and the same games, not two copies of them. *)

require import AllCore Distr DBool FMap.
require (*--*) BitWord KeyEncapsulationMechanisms PRF.

(* Shared secrets are 256-bit words, as SharedSecretSize is 32 bytes in the Go
   code. The combiner XORs two of them, so the type needs the XOR of BitWord,
   and the random key of every game is uniform on it. *)
clone BitWord as Key with
  op n <- 256
proof gt0_n by done.

type key = Key.word.

op dkey : key distr = Key.DWord.dunifin.

lemma dkey_ll : is_lossless dkey by exact/Key.DWord.dunifin_ll.

lemma dkey_funi : is_funiform dkey by exact/Key.DWord.dunifin_funi.

lemma dkey_fu : is_full dkey by exact/Key.DWord.dunifin_fu.

(* XORing the same word twice cancels. The last hop of each proof needs it
   to show that XOR with a fixed word is a bijection on keys. *)
lemma xorK2 (a b : key) : Key.(+^) (Key.(+^) a b) b = a.
proof. by rewrite -Key.xorwA Key.xorwK Key.xorw0. qed.

lemma xorK2l (a b : key) : Key.(+^) a (Key.(+^) a b) = b.
proof. by rewrite Key.xorwA Key.xorwK Key.xorwC Key.xorw0. qed.

(* The two component KEMs. A KEM here is three operators: a key generation
   distribution, an encapsulation distribution for each public key, and a
   deterministic decapsulation that may fail. ML-KEM and the hashed ElGamal
   DHKEM of kem/dhkem.go both have this shape: neither keeps state, and both
   decapsulate deterministically. ML-KEM never returns None (it rejects
   implicitly with a pseudorandom key); the DHKEM returns None on a point
   that does not parse. Nothing below assumes either behaviour. *)
type pk1, sk1, ct1.
op kg1 : (pk1 * sk1) distr.
op enc1 : pk1 -> (key * ct1) distr.
op dec1 : sk1 -> ct1 -> key option.

type pk2, sk2, ct2.
op kg2 : (pk2 * sk2) distr.
op enc2 : pk2 -> (key * ct2) distr.
op dec2 : sk2 -> ct2 -> key option.

(* The PRF behind the combiner. In the Go code it is HMAC-SHA256 keyed by a
   half's secret over label || index || ct1 || ct2. The label is the same
   constant in every call, so it is left out of the input type: it changes
   which function F is, not the shape of the argument. The index is kept as
   an int, 1 or 2 as in the code. *)
type prfin = int * (ct1 * ct2).

op F : key -> prfin -> key.

(* The combiner of hybrid.go's combine method. *)
op comb (s1 s2 : key) (c : ct1 * ct2) : key =
  Key.(+^) (F s1 (1, c)) (F s2 (2, c)).

(* Hybrid decapsulation: both halves must succeed, as in Decapsulate. *)
op hdec (sk : sk1 * sk2) (c : ct1 * ct2) : key option =
  if dec1 sk.`1 c.`1 = None \/ dec2 sk.`2 c.`2 = None then None
  else Some (comb (oget (dec1 sk.`1 c.`1)) (oget (dec2 sk.`2 c.`2)) c).

(* The standard library's KEM theory, once per KEM. Each IND clone fixes the
   random key of the IND-CCA game to be uniform on 256-bit words, for every
   public key. *)
clone KeyEncapsulationMechanisms as KEM1 with
  type pk_t <- pk1,
  type sk_t <- sk1,
  type key_t <- key,
  type ctxt_t <- ct1.

clone KEM1.IND as IND1 with
  op dkeym <- (fun _ => dkey).

clone KeyEncapsulationMechanisms as KEM2 with
  type pk_t <- pk2,
  type sk_t <- sk2,
  type key_t <- key,
  type ctxt_t <- ct2.

clone KEM2.IND as IND2 with
  op dkeym <- (fun _ => dkey).

clone KeyEncapsulationMechanisms as KEMH with
  type pk_t <- pk1 * pk2,
  type sk_t <- sk1 * sk2,
  type key_t <- key,
  type ctxt_t <- ct1 * ct2.

clone KEMH.IND as INDH with
  op dkeym <- (fun _ => dkey).

(* The component KEMs as modules of the library's Scheme type. *)
module K1 : KEM1.Scheme = {
  proc keygen() : pk1 * sk1 = {
    var r;

    r <$ kg1;
    return r;
  }

  proc encaps(pk : pk1) : key * ct1 = {
    var r;

    r <$ enc1 pk;
    return r;
  }

  proc decaps(sk : sk1, c : ct1) : key option = {
    return dec1 sk c;
  }
}.

module K2 : KEM2.Scheme = {
  proc keygen() : pk2 * sk2 = {
    var r;

    r <$ kg2;
    return r;
  }

  proc encaps(pk : pk2) : key * ct2 = {
    var r;

    r <$ enc2 pk;
    return r;
  }

  proc decaps(sk : sk2, c : ct2) : key option = {
    return dec2 sk c;
  }
}.

(* The hybrid. Keys and ciphertexts are pairs, first half then second, and
   the secret is the combiner over both ciphertexts. *)
module H : KEMH.Scheme = {
  proc keygen() : (pk1 * pk2) * (sk1 * sk2) = {
    var r1, r2;

    r1 <$ kg1;
    r2 <$ kg2;
    return ((r1.`1, r2.`1), (r1.`2, r2.`2));
  }

  proc encaps(pk : pk1 * pk2) : key * (ct1 * ct2) = {
    var e1, e2;

    e1 <$ enc1 pk.`1;
    e2 <$ enc2 pk.`2;
    return (comb e1.`1 e2.`1 (e1.`2, e2.`2), (e1.`2, e2.`2));
  }

  proc decaps(sk : sk1 * sk2, c : ct1 * ct2) : key option = {
    return hdec sk c;
  }
}.

(* The PRF game of the standard library, over the combiner's input. *)
clone PRF as PRFt with
  type D <- prfin,
  type R <- key.

clone PRFt.RF as RFt with
  op dR <- (fun _ => dkey)
proof dR_ll by (move=> _; exact/dkey_ll).

clone PRFt.PseudoRF as PRFF with
  type K <- key,
  op dK <- dkey,
  op F <- F
proof dK_ll by exact/dkey_ll.

(* Which key a game hands the adversary: the real one, or a fresh uniform
   one. Writing the reductions over this choice gives one reduction for both
   sides of the IND-CCA game instead of two copies that differ in a line. *)
module type Mode = {
  proc ch(k0 : key) : key
}.

module RealKey : Mode = {
  proc ch(k0 : key) : key = {
    return k0;
  }
}.

module RandKey : Mode = {
  proc ch(k0 : key) : key = {
    var k;

    k <$ dkey;
    return k;
  }
}.

(* The hybrid's IND-CCA game with the challenge key chosen by a Mode. The
   lemmas Hyb_real and Hyb_rand in the proof files show that it is the
   library's IND_CCA_P game for b = false and b = true. *)
module HG (M : Mode) (A : INDH.Adv_INDCCA) = {
  proc main() : bool = {
    var pk, sk, k, c, b';

    (pk, sk) <@ H.keygen();
    (k, c) <@ H.encaps(pk);
    KEMH.O_CCA2_Default(H).init(sk, c);
    k <@ M.ch(k);
    b' <@ A(KEMH.O_CCA2_Default(H)).distinguish(pk, k, c);
    return b';
  }
}.

section.

declare module A <: INDH.Adv_INDCCA {-KEMH.O_CCA2_Default}.

(* The library's game with b = false is HG with the real key. *)
lemma Hyb_real &m :
  Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(false) @ &m : res]
  = Pr[HG(RealKey, A).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
wp; call (_: ={glob KEMH.O_CCA2_Default}); first by sim.
wp; rnd{1}; auto => />; exact dkey_ll.
qed.

(* The library's game with b = true is HG with a fresh key. *)
lemma Hyb_rand &m :
  Pr[INDH.IND_CCA_P(H, KEMH.O_CCA2_Default, A).main(true) @ &m : res]
  = Pr[HG(RandKey, A).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
wp; call (_: ={glob KEMH.O_CCA2_Default}); first by sim.
wp; rnd; wp; auto.
qed.

end section.
