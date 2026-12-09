(* Negative control: a combiner where the secure half's PRF does not see
   the other half's ciphertext is broken.

   The hybrid here is H with its combiner replaced by
   p1(ss1, ct1) XOR p2(ss2, ct2), for arbitrary functions p1 and p2 of one
   secret and that half's own ciphertext. Three combiners are instances:
   plain ss1 XOR ss2 (both ignore everything but the secret), the Go
   combiner with the ciphertext taken out of the PRF input
   (p_i = F(., (i, c0)) for a fixed c0), and each PRF seeing only its own
   half's ciphertext (p_i(s, c) = F(s, (i, c)) up to encoding). In none of
   them does the first half's output depend on the second ciphertext, which
   is what in1_sep in HybridFirst.ec asks for; own_in1_not_sep in
   Combiner.ec shows the own-ciphertext input fails it.

   The lemma xor_attack exhibits an adversary that wins the IND-CCA game of
   that hybrid with advantage 1 - 2^-256 whenever the second KEM is broken
   in the simplest way (its key is a public function of its ciphertext),
   whatever the first KEM is, so the first KEM may be IND-CCA secure. The
   adversary asks to decapsulate the challenge with only its second half
   changed. The oracle must answer, since that is a different ciphertext,
   and the answer reveals p1 of the first secret and the first ciphertext,
   which is the first term of the challenge key. In the proof of
   HybridFirst.ec this is the query that the last hop handles: there the
   changed ciphertext is in the first PRF's input, so the answer is the
   random function at a fresh point and says nothing about the challenge. *)

require import AllCore Distr DBool FMap.
require import Combiner.

op p1 : key -> ct1 -> key.
op p2 : key -> ct2 -> key.

op xcomb (s1 s2 : key) (c : ct1 * ct2) : key =
  Key.(+^) (p1 s1 c.`1) (p2 s2 c.`2).

op xdec (sk : sk1 * sk2) (c : ct1 * ct2) : key option =
  if dec1 sk.`1 c.`1 = None \/ dec2 sk.`2 c.`2 = None then None
  else Some (xcomb (oget (dec1 sk.`1 c.`1)) (oget (dec2 sk.`2 c.`2)) c).

module HX : KEMH.Scheme = {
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
    return (xcomb e1.`1 e2.`1 (e1.`2, e2.`2), (e1.`2, e2.`2));
  }

  proc decaps(sk : sk1 * sk2, c : ct1 * ct2) : key option = {
    return xdec sk c;
  }
}.

(* The broken second KEM: anyone can compute its key from its ciphertext
   with g, and flip gives a second ciphertext different from any first. *)
op g : ct2 -> key.
op flip : ct2 -> ct2.

(* The adversary. It answers true when it thinks the key is random. *)
module Atk (O : KEMH.Oracles_CCA) = {
  proc distinguish(pk : pk1 * pk2, k : key, c : ct1 * ct2) : bool = {
    var o, t;

    o <@ O.decaps((c.`1, flip c.`2));
    t <- Key.(+^) (oget o) (p2 (g (flip c.`2)) (flip c.`2));
    return k <> Key.(+^) t (p2 (g c.`2) c.`2);
  }
}.

section.

(* What makes the second KEM broken, and what the first must satisfy. These
   are hypotheses of xor_attack, and the README gives an instance that meets
   all of them. *)
declare axiom dec2_pub (sk : sk2) (c : ct2) : dec2 sk c = Some (g c).
declare axiom enc2_pub (pk : pk2) (s : key) (c : ct2) :
  (s, c) \in enc2 pk => s = g c.
declare axiom flip_ne (c : ct2) : flip c <> c.
declare axiom dec1_correct (pk : pk1) (sk : sk1) (s : key) (c : ct1) :
  (pk, sk) \in kg1 => (s, c) \in enc1 pk => dec1 sk c = Some s.
declare axiom kg1_ll : is_lossless kg1.
declare axiom kg2_ll : is_lossless kg2.
declare axiom enc1_ll (pk : pk1) : is_lossless (enc1 pk).
declare axiom enc2_ll (pk : pk2) : is_lossless (enc2 pk).

(* Given the real key, the adversary always answers false. *)
lemma atk_real &m :
  Pr[INDH.IND_CCA_P(HX, KEMH.O_CCA2_Default, Atk).main(false) @ &m : res] = 0%r.
proof.
byphoare (_: !b ==> res) => //; hoare.
proc; inline *.
rcondt 18; first by auto => />; smt(flip_ne).
wp; rnd; wp; rnd; rnd; wp; rnd; rnd; skip => />.
move=> &hr hb [pk1 sk1] r1_in [pk2 sk2] r2_in [s1 c1] e1_in [s2 c2] e2_in k k_in /=.
rewrite /xdec /xcomb /= (dec1_correct pk1 sk1 s1 c1) // dec2_pub /=.
rewrite (enc2_pub pk2 s2 c2) //.
by rewrite xorK2.
qed.

(* A fixed key is hit by a uniform one with probability 2^-256. *)
lemma dkey1E (x : key) : mu1 dkey x = 1%r / (2 ^ 256)%r.
proof. by rewrite /dkey Key.DWord.dunifin1E Key.word_card. qed.

lemma dkey_ne (x : key) : mu dkey (fun y => y <> x) = 1%r - 1%r / (2 ^ 256)%r.
proof.
rewrite -(dkey1E x) -dkey_ll -mu_not.
by congr; apply fun_ext => y; rewrite /predC /pred1.
qed.

(* Given a fresh key, the adversary answers true unless the fresh key
   happens to equal the real one. *)
lemma atk_rand &m :
  Pr[INDH.IND_CCA_P(HX, KEMH.O_CCA2_Default, Atk).main(true) @ &m : res]
  = 1%r - 1%r / (2 ^ 256)%r.
proof.
byphoare (_: b ==> res) => //.
proc; inline *.
rcondt 18; first by auto => />; smt(flip_ne).
seq 7 : (b /\ dec1 r1.`2 e1.`2 = Some e1.`1 /\ e2.`1 = g e2.`2 /\
         sk = (r1.`2, r2.`2) /\ c = (e1.`2, e2.`2) /\
         k = xcomb e1.`1 e2.`1 (e1.`2, e2.`2))
        1%r (1%r - 1%r / (2 ^ 256)%r) 0%r 0%r => //.
+ conseq (: _ ==> true) (: b ==> b /\ dec1 r1.`2 e1.`2 = Some e1.`1 /\ e2.`1 = g e2.`2 /\
         sk = (r1.`2, r2.`2) /\ c = (e1.`2, e2.`2) /\
         k = xcomb e1.`1 e2.`1 (e1.`2, e2.`2)) => //.
  + auto => /> &hr hb [pk1 sk1] r1_in [pk2 sk2] r2_in [s1 c1] e1_in [s2 c2] e2_in /=.
    by rewrite (dec1_correct pk1 sk1 s1 c1) // (enc2_pub pk2 s2 c2).
  by auto => />; smt(kg1_ll kg2_ll enc1_ll enc2_ll).
+ wp; rnd; skip => /> &hr *.
  exact dkey_ne.
hoare; auto => /> &hr hb [pk1 sk1] r1_in [pk2 sk2] r2_in [s1 c1] e1_in [s2 c2] e2_in /=.
by rewrite (dec1_correct pk1 sk1 s1 c1) // (enc2_pub pk2 s2 c2).
qed.

(* The negative control. Its hypotheses say nothing about the first KEM's
   security, so they hold for a first KEM that is IND-CCA secure, and the
   combiner still loses all security. Compare hybrid_cca_first, whose
   combiner puts both ciphertexts into each PRF input. *)
lemma xor_attack &m :
  Pr[INDH.IND_CCA_P(HX, KEMH.O_CCA2_Default, Atk).main(true) @ &m : res]
  - Pr[INDH.IND_CCA_P(HX, KEMH.O_CCA2_Default, Atk).main(false) @ &m : res]
  = 1%r - 1%r / (2 ^ 256)%r.
proof. by rewrite (atk_rand &m) (atk_real &m). qed.

end section.

print xor_attack.
