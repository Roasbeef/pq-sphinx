(* Negative controls for the two games of Hop.ec.

   A game that no adversary can win says nothing, so this file shows that
   each game is won when the primitive it is meant to depend on is broken.

   int_attack: if the MAC ignores the body, an adversary that changes the
   body of the sender's header wins the integrity game with probability 1.

   sec_attack_real and sec_attack_rand: if the stream does not depend on
   its key, an adversary that removes the stream from the body tells the
   real header from the random one, with advantage one minus the weight of
   a single string under the uniform distribution on bodies.

   The hypotheses of these lemmas contradict the assumptions under which
   hop_integrity and hop_secrecy give a small bound: such a MAC is
   forgeable and such a stream is no PRG. *)

require import AllCore Distr DBool FMap FSet List.
require import Hop.

(* Some way of changing a body. *)
op flip : pay -> pay.

module AttI (O : HopOracle) = {
  proc choose(pk : pk) : pay * ad = {
    return (witness, witness);
  }

  proc attack(c : ct, body : pay, t : tag) : bool = {
    var r;

    r <@ O.process(c, flip body, witness, t);
    return true;
  }
}.

section.

declare axiom kg_ll : is_lossless kg.

declare axiom enc_ll (pk0 : pk) : is_lossless (enc pk0).

declare axiom dec_correct (pk0 : pk) (sk0 : sk) (s : key) (c : ct) :
  (pk0, sk0) \in kg => (s, c) \in enc pk0 => dec sk0 c = Some s.

declare axiom flip_ne (b : pay) : flip b <> b.

(* The broken MAC: the tag does not depend on the body. *)
declare axiom mac_no_body (k : key) (c : ct) (b b' : pay) (a : ad) :
  mac k (c, b, a) = mac k (c, b', a).

lemma int_attack &m : Pr[INT(AttI).main() @ &m : res] = 1%r.
proof.
byphoare => //; proc; inline *.
auto => />; rewrite kg_ll /= => -[pk0 sk0] r_in /=.
rewrite enc_ll /= => -[s c] e_in /=.
rewrite /hop (dec_correct pk0 sk0 s c) //= /procK.
by rewrite (mac_no_body _ c (flip (pxor witness (prg (kdf s Rho)))) (pxor witness (prg (kdf s Rho)))) /= flip_ne.
qed.

end section.

print int_attack.

module AttS (O : HopOracle) = {
  proc choose(pk : pk) : pay * ad = {
    return (witness, witness);
  }

  proc attack(c : ct, body : pay, t : tag) : bool = {
    return body = pxor witness (prg witness);
  }
}.

section.

declare axiom kg_ll : is_lossless kg.

declare axiom enc_ll (pk0 : pk) : is_lossless (enc pk0).

(* The broken stream: it is the same for every key. *)
declare axiom prg_const (k k' : key) : prg k = prg k'.

lemma sec_attack_real &m : Pr[SEC(RealBody, AttS).main() @ &m : res] = 1%r.
proof.
byphoare => //; proc; inline *.
auto => />; rewrite kg_ll /= => r _; rewrite enc_ll /= => e _.
by rewrite (prg_const _ witness).
qed.

lemma sec_attack_rand &m :
  Pr[SEC(RandBody, AttS).main() @ &m : res]
  = mu1 dpay (pxor witness (prg witness)).
proof.
byphoare => //; proc; inline *.
wp; rnd (pred1 (pxor witness (prg witness))); wp; rnd predT; rnd predT.
by auto => />; rewrite kg_ll /= => r _; rewrite enc_ll.
qed.

end section.

print sec_attack_real.
print sec_attack_rand.
