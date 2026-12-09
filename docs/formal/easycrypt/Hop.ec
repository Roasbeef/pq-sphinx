(* One honest hop of the packet format: integrity and payload secrecy.

   This file models a single hop of the onion of docs/spec/pq-onion-routing.md
   and one honest sender, and proves two statements about them.

   The hop holds a KEM key pair. A header is a KEM ciphertext, an encrypted
   body, associated data and a tag. To process one the hop decapsulates the
   ciphertext, derives the keys mu and rho from the shared secret, checks
   the tag under mu over the ciphertext, the body and the associated data,
   and on success returns the body XORed with the stream of rho. The honest
   sender encapsulates to the hop's key once and builds one header that way
   for a payload and associated data the adversary chose.

   hop_integrity: the hop accepts a header that carries the sender's KEM
   ciphertext and is not the sender's header with probability at most the
   KEM's IND-CCA advantage, plus the PRF advantage of the key derivation,
   plus the forgery probability of the MAC, each against a reduction given
   here. It assumes the KEM is perfectly correct.

   hop_secrecy: the sender's encrypted body is indistinguishable from a
   uniform string, to an adversary whose processing oracle refuses the
   sender's KEM ciphertext, up to twice the IND-CCA advantage, twice the
   PRF advantage and once the PRG advantage of the stream.

   README.md states both games in plain terms and lists what they leave
   out: more than one hop, more than one honest packet, the filler, replay
   protection and unlinkability. *)

require import AllCore Distr DBool FMap FSet List.
require (*--*) Combiner KeyEncapsulationMechanisms PRF MAC.

(* Shared secrets and derived keys are the 256-bit words of Combiner.ec,
   so that the hybrid of that file is a KEM of the kind used here. *)
type key = Combiner.key.

op dkey : key distr = Combiner.dkey.

lemma dkey_ll : is_lossless dkey by exact/Combiner.dkey_ll.

(* The hop's KEM, in the same shape as everywhere else in this directory:
   two distributions, which may be sub-distributions, and a deterministic
   decapsulation that may fail. *)
type pk, sk, ct.

op kg : (pk * sk) distr.
op enc : pk -> (key * ct) distr.
op dec : sk -> ct -> key option.

(* The key types of the spec's key generation section. The spec computes
   HMAC(key = key_type, message = ss); kdf ss l stands for that value. Only
   Mu and Rho are used below. *)
type label = [ Rho | Mu | Um | Ammag | Replay ].

op kdf : key -> label -> key.

(* The body of a header, with the XOR the stream cipher is applied by, and
   the uniform distribution the secrecy game compares against. The two
   lemmas that use them assume what they need about them. *)
type pay.

op pxor : pay -> pay -> pay.
op dpay : pay distr.

(* The stream of a key, cut to the length of the body: ChaCha20 with a zero
   nonce in the spec. *)
op prg : key -> pay.

(* Associated data, tags, and the MAC: HMAC-SHA256 in the spec, over the
   ciphertext, the body and the associated data. The spec's version byte is
   a constant prefix of the MAC input and is folded into mac. *)
type ad, tag.

op mac : key -> ct * pay * ad -> tag.

(* What the hop does with a header once it has the two keys, and what it
   does with a header from the wire. None is a rejection. Verification
   recomputes the tag and compares, as the code does. *)
op procK (mu rho : key) (c : ct) (body : pay) (a : ad) (t : tag) : pay option =
  if mac mu (c, body, a) = t then Some (pxor body (prg rho)) else None.

op hop (sk : sk) (c : ct) (body : pay) (a : ad) (t : tag) : pay option =
  if dec sk c = None then None
  else procK (kdf (oget (dec sk c)) Mu) (kdf (oget (dec sk c)) Rho) c body a t.

lemma hop_some (sk : sk) (ks : key) (c : ct) (body : pay) (a : ad) (t : tag) :
  dec sk c = Some ks =>
  hop sk c body a t = procK (kdf ks Mu) (kdf ks Rho) c body a t.
proof. by rewrite /hop => ->. qed.

(* ---------------------------------------------------------------------- *)
(* The assumptions' games. The KEM and PRF games are the standard
   library's, as in Combiner.ec. *)
clone KeyEncapsulationMechanisms as KEM with
  type pk_t <- pk,
  type sk_t <- sk,
  type key_t <- key,
  type ctxt_t <- ct.

clone KEM.IND as IND with
  op dkeym <- (fun _ => dkey).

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

clone PRF as PRFk with
  type D <- label,
  type R <- key.

clone PRFk.RF as RFk with
  op dR <- (fun _ => dkey)
proof dR_ll by (move=> _; exact/dkey_ll).

clone PRFk.PseudoRF as PRFK with
  type K <- key,
  op dK <- dkey,
  op F <- kdf
proof dK_ll by exact/dkey_ll.

(* The MAC game is the library's chosen-message forgery game: the adversary
   has a tagging oracle and a verification oracle and wins by returning a
   valid tag on a message it never had tagged. *)
clone MAC as MACt with
  type key <- key,
  type message <- ct * pay * ad,
  type tag <- tag.

module HM : MACt.Scheme = {
  proc init() : unit = { }

  proc keygen() : key = {
    var k;

    k <$ dkey;
    return k;
  }

  proc mac(k : key, m : ct * pay * ad) : tag = {
    return mac k m;
  }

  proc verify(k : key, m : ct * pay * ad, t : tag) : bool = {
    return mac k m = t;
  }
}.

(* The PRG game: the stream of a uniform key against a uniform string. The
   library's PRG theory is about stateful generators, so the one-shot game
   is written out here. *)
module type PRG_Adv = {
  proc distinguish(x : pay) : bool
}.

module PRG_Real (D : PRG_Adv) = {
  proc main() : bool = {
    var k, b;

    k <$ dkey;
    b <@ D.distinguish(prg k);
    return b;
  }
}.

module PRG_Ideal (D : PRG_Adv) = {
  proc main() : bool = {
    var x, b;

    x <$ dpay;
    b <@ D.distinguish(x);
    return b;
  }
}.

(* ---------------------------------------------------------------------- *)
(* The adversary. It first sees the hop's public key and chooses the
   payload and associated data of the honest header, without an oracle.
   It is then given the honest header (the associated data it already has)
   and an oracle that processes headers as the hop would. *)
module type HopOracle = {
  proc process(c : ct, body : pay, a : ad, t : tag) : pay option
}.

module type Adv_Hop (O : HopOracle) = {
  proc choose(pk : pk) : pay * ad {}
  proc attack(c : ct, body : pay, t : tag) : bool {O.process}
}.

(* State shared by the games and the reductions that run the hop
   themselves. Only one of them runs at a time. *)
module HV = {
  var sk : sk
  var cs : ct
  var mu : key
  var rho : key
  var hdr : pay * ad * tag
  var win : bool
}.

(* ---------------------------------------------------------------------- *)
(* Integrity. The oracle processes every header exactly as the hop does,
   the sender's own header included. The adversary wins if the hop accepts
   a header that carries the sender's ciphertext and differs from the
   sender's header in the body, the associated data or the tag. *)
module IO : HopOracle = {
  proc process(c : ct, body : pay, a : ad, t : tag) : pay option = {
    var r;

    r <- hop HV.sk c body a t;
    if (c = HV.cs /\ (body, a, t) <> HV.hdr /\ r <> None) {
      HV.win <- true;
    }
    return r;
  }
}.

module INT (A : Adv_Hop) = {
  proc main() : bool = {
    var r, e, m, a, body, t, b;

    r <$ kg;
    e <$ enc r.`1;
    (m, a) <@ A(IO).choose(r.`1);
    body <- pxor m (prg (kdf e.`1 Rho));
    t <- mac (kdf e.`1 Mu) (e.`2, body, a);
    HV.sk <- r.`2;
    HV.cs <- e.`2;
    HV.hdr <- (body, a, t);
    HV.win <- false;
    b <@ A(IO).attack(e.`2, body, t);
    return HV.win;
  }
}.

(* The reduction to the KEM's IND-CCA game. It uses the key it was given
   as the shared secret of the challenge ciphertext, and its decapsulation
   oracle for every other ciphertext. It answers that the adversary won. *)
module BIV = {
  var cs : ct
  var ks : key
  var hdr : pay * ad * tag
  var win : bool
}.

module BIO (O : KEM.Oracles_CCA) : HopOracle = {
  proc process(c : ct, body : pay, a : ad, t : tag) : pay option = {
    var r, o;

    if (c = BIV.cs) {
      r <- procK (kdf BIV.ks Mu) (kdf BIV.ks Rho) c body a t;
    } else {
      o <@ O.decaps(c);
      r <- if o = None then None
           else procK (kdf (oget o) Mu) (kdf (oget o) Rho) c body a t;
    }
    if (c = BIV.cs /\ (body, a, t) <> BIV.hdr /\ r <> None) {
      BIV.win <- true;
    }
    return r;
  }
}.

module BI (A : Adv_Hop) (O : KEM.Oracles_CCA) = {
  proc distinguish(pk : pk, k : key, c : ct) : bool = {
    var m, a, body, t, b;

    (m, a) <@ A(BIO(O)).choose(pk);
    body <- pxor m (prg (kdf k Rho));
    t <- mac (kdf k Mu) (c, body, a);
    BIV.cs <- c;
    BIV.ks <- k;
    BIV.hdr <- (body, a, t);
    BIV.win <- false;
    b <@ A(BIO(O)).attack(c, body, t);
    return BIV.win;
  }
}.

(* The game after the KEM and PRF steps: the challenge ciphertext's two
   keys are uniform and independent. *)
module IdIO : HopOracle = {
  proc process(c : ct, body : pay, a : ad, t : tag) : pay option = {
    var r;

    r <- if c = HV.cs then procK HV.mu HV.rho c body a t
         else hop HV.sk c body a t;
    if (c = HV.cs /\ (body, a, t) <> HV.hdr /\ r <> None) {
      HV.win <- true;
    }
    return r;
  }
}.

module IdI (A : Adv_Hop) = {
  proc main() : bool = {
    var r, e, m, a, body, t, b;

    r <$ kg;
    e <$ enc r.`1;
    HV.mu <$ dkey;
    HV.rho <$ dkey;
    (m, a) <@ A(IdIO).choose(r.`1);
    body <- pxor m (prg HV.rho);
    t <- mac HV.mu (e.`2, body, a);
    HV.sk <- r.`2;
    HV.cs <- e.`2;
    HV.hdr <- (body, a, t);
    HV.win <- false;
    b <@ A(IdIO).attack(e.`2, body, t);
    return HV.win;
  }
}.

(* The reduction to PRF security of the key derivation. It makes the KEM
   keys and the encapsulation itself and asks the PRF oracle for the two
   keys of the challenge ciphertext, once each. *)
module CI (A : Adv_Hop) (O : PRFk.PRF_Oracles) = {
  proc distinguish() : bool = {
    var r, e, m, a, body, t, b;

    r <$ kg;
    e <$ enc r.`1;
    HV.mu <@ O.f(Mu);
    HV.rho <@ O.f(Rho);
    (m, a) <@ A(IdIO).choose(r.`1);
    body <- pxor m (prg HV.rho);
    t <- mac HV.mu (e.`2, body, a);
    HV.sk <- r.`2;
    HV.cs <- e.`2;
    HV.hdr <- (body, a, t);
    HV.win <- false;
    b <@ A(IdIO).attack(e.`2, body, t);
    return HV.win;
  }
}.

(* The reduction to the MAC. It makes everything but mu itself. The honest
   tag comes from the tagging oracle, and a header under the challenge
   ciphertext is checked with the verification oracle. A header that wins
   the integrity game is a forgery, and the reduction returns the last
   one. *)
module DIV = {
  var sk : sk
  var cs : ct
  var rho : key
  var hdr : pay * ad * tag
  var win : bool
  var fm : ct * pay * ad
  var ft : tag
}.

module DIO (O : MACt.Oracles) : HopOracle = {
  proc process(c : ct, body : pay, a : ad, t : tag) : pay option = {
    var r, v;

    if (c = DIV.cs) {
      v <@ O.verify((c, body, a), t);
      r <- if v then Some (pxor body (prg DIV.rho)) else None;
      if ((body, a, t) <> DIV.hdr /\ v) {
        DIV.win <- true;
        DIV.fm <- (c, body, a);
        DIV.ft <- t;
      }
    } else {
      r <- hop DIV.sk c body a t;
    }
    return r;
  }
}.

module DI (A : Adv_Hop) (O : MACt.Oracles) = {
  proc forge() : (ct * pay * ad) * tag = {
    var r, e, m, a, body, t, b;

    r <$ kg;
    e <$ enc r.`1;
    DIV.rho <$ dkey;
    (m, a) <@ A(DIO(O)).choose(r.`1);
    body <- pxor m (prg DIV.rho);
    t <@ O.mac((e.`2, body, a));
    DIV.sk <- r.`2;
    DIV.cs <- e.`2;
    DIV.hdr <- (body, a, t);
    DIV.win <- false;
    DIV.fm <- witness;
    DIV.ft <- witness;
    b <@ A(DIO(O)).attack(e.`2, body, t);
    return (DIV.fm, DIV.ft);
  }
}.

section.

declare module A <: Adv_Hop {
  -HV, -BIV, -DIV, -KEM.O_CCA2_Default, -RFk.RF, -PRFK.PRF, -MACt.Wrap
}.

(* With a uniform shared secret, BI is CI running against the real PRF. *)
lemma int_prf &m :
  Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(true) @ &m : res]
  = Pr[PRFk.IND(PRFK.PRF, CI(A)).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{2} 1 2.
wp.
call (_:
  KEM.O_CCA2_Default.sk{1} = HV.sk{2} /\
  KEM.O_CCA2_Default.c'{1} = HV.cs{2} /\
  BIV.cs{1} = HV.cs{2} /\
  HV.mu{2} = kdf BIV.ks{1} Mu /\
  HV.rho{2} = kdf BIV.ks{1} Rho /\
  BIV.hdr{1} = HV.hdr{2} /\
  BIV.win{1} = HV.win{2}).
+ by proc; inline *; auto => /> /#.
wp.
call (_: true).
by wp; rnd; wp; rnd; wp; rnd; auto.
qed.

(* With a random function for the key derivation, the two keys are two
   uniform samples, since the labels differ. *)
lemma int_rf &m :
  Pr[PRFk.IND(RFk.RF, CI(A)).main() @ &m : res] = Pr[IdI(A).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
rcondt{1} 5; first by auto => />; smt(mem_empty).
rcondt{1} 9; first by auto => />; smt(mem_set mem_empty).
wp.
call (_: ={glob HV}); first by sim.
wp.
call (_: true).
wp; rnd; wp; rnd; wp; rnd; rnd; auto => />.
by move=> *; rewrite !get_setE.
qed.

(* A header that wins against uniform keys is a forgery of the MAC. *)
lemma int_mac &m :
  Pr[IdI(A).main() @ &m : res] <= Pr[MACt.CMA(HM, DI(A)).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{2} [2..3] 2.
wp.
call (_:
  HV.sk{1} = DIV.sk{2} /\ HV.cs{1} = DIV.cs{2} /\ HV.rho{1} = DIV.rho{2} /\
  HV.hdr{1} = DIV.hdr{2} /\ HV.win{1} = DIV.win{2} /\
  HV.mu{1} = MACt.Wrap.k{2} /\
  MACt.Wrap.qs{2} = fset1 (DIV.cs{2}, DIV.hdr{2}.`1, DIV.hdr{2}.`2) /\
  mac HV.mu{1} (HV.cs{1}, HV.hdr{1}.`1, HV.hdr{1}.`2) = HV.hdr{1}.`3 /\
  (DIV.win{2} =>
     mac MACt.Wrap.k{2} DIV.fm{2} = DIV.ft{2} /\
     DIV.fm{2} <> (DIV.cs{2}, DIV.hdr{2}.`1, DIV.hdr{2}.`2))).
+ by proc; inline *; auto => /> /#.
wp.
call (_: true).
wp; rnd; wp; rnd; wp; rnd; rnd; auto => />.
move=> rL _ eL _ muL _ rhoL _ res0; rewrite fset0U /= => fm ft w h hw.
by have [-> ne] := h hw; rewrite in_fset1.
qed.

(* The KEM is perfectly correct. *)
declare axiom dec_correct (pk0 : pk) (sk0 : sk) (s : key) (c : ct) :
  (pk0, sk0) \in kg => (s, c) \in enc pk0 => dec sk0 c = Some s.

(* With the real shared secret, BI is the integrity game exactly. *)
lemma int_kem &m :
  Pr[INT(A).main() @ &m : res]
  = Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m : res].
proof.
byequiv => //; proc; inline *.
wp.
call (_:
  HV.sk{1} = KEM.O_CCA2_Default.sk{2} /\
  HV.cs{1} = BIV.cs{2} /\
  KEM.O_CCA2_Default.c'{2} = BIV.cs{2} /\
  HV.hdr{1} = BIV.hdr{2} /\
  HV.win{1} = BIV.win{2} /\
  dec KEM.O_CCA2_Default.sk{2} BIV.cs{2} = Some BIV.ks{2}).
+ by proc; inline *; auto => />; smt(hop_some).
wp.
call (_: true).
wp; rnd{2}; wp; rnd; wp; rnd; auto => />.
move=> [pk0 sk0] r_in [s c] e_in /=.
by move=> *; exact (dec_correct pk0 sk0 s c).
qed.

(* Integrity of one honest hop. *)
lemma hop_integrity &m :
  Pr[INT(A).main() @ &m : res]
  <=
  `|Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m : res]
    - Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(true) @ &m : res]|
  + `|Pr[PRFk.IND(PRFK.PRF, CI(A)).main() @ &m : res]
    - Pr[PRFk.IND(RFk.RF, CI(A)).main() @ &m : res]|
  + Pr[MACt.CMA(HM, DI(A)).main() @ &m : res].
proof.
have := int_mac &m.
rewrite -(int_rf &m) (int_kem &m) (int_prf &m).
smt().
qed.

end section.

print hop_integrity.

(* Integrity with a decapsulation failure rate in place of perfect
   correctness, for a KEM such as ML-KEM. The price is that the adversary
   must terminate, as in the _delta lemmas of the combiner. *)
section.

declare module A <: Adv_Hop {
  -HV, -BIV, -DIV, -KEM.O_CCA2_Default, -RFk.RF, -PRFK.PRF, -MACt.Wrap
}.

declare axiom A_choose_ll (O <: HopOracle {-A}) : islossless A(O).choose.

declare axiom A_attack_ll (O <: HopOracle {-A}) :
  islossless O.process => islossless A(O).attack.

(* The adversary cannot touch the state the failure event reads. *)
lemma A_pres v1 v2 v3 :
  phoare[A(BIO(KEM.O_CCA2_Default(K))).attack :
    KEM.O_CCA2_Default.sk = v1 /\ BIV.cs = v2 /\ BIV.ks = v3
    ==> KEM.O_CCA2_Default.sk = v1 /\ BIV.cs = v2 /\ BIV.ks = v3] = 1%r.
proof.
proc (KEM.O_CCA2_Default.sk = v1 /\ BIV.cs = v2 /\ BIV.ks = v3) => //.
+ exact A_attack_ll.
by proc; inline *; auto.
qed.

(* As int_kem, except that the two games agree only when the sender's
   ciphertext decapsulates to the secret encapsulated in it. That event is
   fixed before the adversary sees the header. *)
equiv int_upto :
  INT(A).main ~ IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main :
  ={glob A} /\ !b{2}
  ==> dec KEM.O_CCA2_Default.sk{2} BIV.cs{2} = Some BIV.ks{2} => ={res}.
proof.
proc; inline *.
wp.
call (_: dec KEM.O_CCA2_Default.sk BIV.cs <> Some BIV.ks,
  HV.sk{1} = KEM.O_CCA2_Default.sk{2} /\
  HV.cs{1} = BIV.cs{2} /\
  KEM.O_CCA2_Default.c'{2} = BIV.cs{2} /\
  HV.hdr{1} = BIV.hdr{2} /\
  HV.win{1} = BIV.win{2}).
+ exact A_attack_ll.
+ by proc; inline *; auto => />; smt(hop_some).
+ by move=> &2 _; proc; inline *; auto.
+ by move=> &1; proc; inline *; auto.
wp.
call (_: true).
wp; rnd{2}; wp; rnd; wp; rnd; auto => />; smt().
qed.

(* The failure event of the reduction's game is at most as likely as the
   library's correctness game failing. *)
lemma int_bad &m :
  Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m :
       dec KEM.O_CCA2_Default.sk BIV.cs <> Some BIV.ks]
  <= Pr[KEM.Correctness(K).main() @ &m : !res].
proof.
byequiv => //; proc; inline *.
seq 5 8 : (!b{1} /\ (dec sk{1} c{1} <> Some k{1} => !(k'{2} = Some k{2}))).
+ by wp; rnd; wp; rnd; auto.
wp.
exists* sk{1}, c{1}, k{1}; elim* => v1 v2 v3.
call{1} (A_pres v1 v2 v3).
wp.
call{1} (A_choose_ll (BIO(KEM.O_CCA2_Default(K)))).
wp; rnd{1}; auto => />.
qed.

lemma int_close &m :
  Pr[INT(A).main() @ &m : res]
  <= Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m : res]
     + Pr[KEM.Correctness(K).main() @ &m : !res].
proof.
have h0 := int_bad &m.
have h1 : Pr[INT(A).main() @ &m : res]
  <= Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m :
          res \/ dec KEM.O_CCA2_Default.sk BIV.cs <> Some BIV.ks].
+ by byequiv int_upto => /#.
have h2 : Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m :
               res \/ dec KEM.O_CCA2_Default.sk BIV.cs <> Some BIV.ks]
  <= Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m : res]
     + Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m :
            dec KEM.O_CCA2_Default.sk BIV.cs <> Some BIV.ks].
+ rewrite Pr[mu_or].
  have : 0%r <= Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m :
                     res /\ dec KEM.O_CCA2_Default.sk BIV.cs <> Some BIV.ks]
    by rewrite Pr[mu_ge0].
  smt().
smt().
qed.

(* Integrity of one honest hop, without perfect correctness. *)
lemma hop_integrity_delta &m :
  Pr[INT(A).main() @ &m : res]
  <=
  `|Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(false) @ &m : res]
    - Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BI(A)).main(true) @ &m : res]|
  + `|Pr[PRFk.IND(PRFK.PRF, CI(A)).main() @ &m : res]
    - Pr[PRFk.IND(RFk.RF, CI(A)).main() @ &m : res]|
  + Pr[MACt.CMA(HM, DI(A)).main() @ &m : res]
  + Pr[KEM.Correctness(K).main() @ &m : !res].
proof.
have := int_mac A &m.
have := int_close &m.
rewrite -(int_rf A &m) (int_prf A &m).
smt().
qed.

end section.

print hop_integrity_delta.

(* ---------------------------------------------------------------------- *)
(* Payload secrecy. The oracle refuses any header that carries the
   sender's ciphertext and processes every other header as the hop does.
   The adversary is given the sender's header with either the real
   encrypted body or a uniform string in its place, tagged as the sender
   tags it, and must tell which. *)
module SO : HopOracle = {
  proc process(c : ct, body : pay, a : ad, t : tag) : pay option = {
    var r;

    r <- None;
    if (c <> HV.cs) {
      r <- hop HV.sk c body a t;
    }
    return r;
  }
}.

(* How the body of the honest header is made: by the stream cipher, or
   uniformly at random. The games and reductions are written once over
   this choice. *)
module type Body = {
  proc make(m : pay, rho : key) : pay
}.

module RealBody : Body = {
  proc make(m : pay, rho : key) : pay = {
    return pxor m (prg rho);
  }
}.

module RandBody : Body = {
  proc make(m : pay, rho : key) : pay = {
    var x;

    x <$ dpay;
    return x;
  }
}.

module SEC (M : Body) (A : Adv_Hop) = {
  proc main() : bool = {
    var r, e, m, a, body, t, b;

    r <$ kg;
    e <$ enc r.`1;
    (m, a) <@ A(SO).choose(r.`1);
    body <@ M.make(m, kdf e.`1 Rho);
    t <- mac (kdf e.`1 Mu) (e.`2, body, a);
    HV.sk <- r.`2;
    HV.cs <- e.`2;
    b <@ A(SO).attack(e.`2, body, t);
    return b;
  }
}.

(* The reduction to the KEM's IND-CCA game. The oracle it gives the
   adversary refuses the challenge ciphertext, so it never needs the
   challenge's shared secret after the header is built. *)
module BSV = {
  var cs : ct
}.

module BSO (O : KEM.Oracles_CCA) : HopOracle = {
  proc process(c : ct, body : pay, a : ad, t : tag) : pay option = {
    var r, o;

    r <- None;
    if (c <> BSV.cs) {
      o <@ O.decaps(c);
      r <- if o = None then None
           else procK (kdf (oget o) Mu) (kdf (oget o) Rho) c body a t;
    }
    return r;
  }
}.

module BS (M : Body) (A : Adv_Hop) (O : KEM.Oracles_CCA) = {
  proc distinguish(pk : pk, k : key, c : ct) : bool = {
    var m, a, body, t, b;

    (m, a) <@ A(BSO(O)).choose(pk);
    body <@ M.make(m, kdf k Rho);
    t <- mac (kdf k Mu) (c, body, a);
    BSV.cs <- c;
    b <@ A(BSO(O)).attack(c, body, t);
    return b;
  }
}.

(* The game after the KEM and PRF steps. *)
module IdS (M : Body) (A : Adv_Hop) = {
  proc main() : bool = {
    var r, e, m, a, body, t, b;

    r <$ kg;
    e <$ enc r.`1;
    HV.mu <$ dkey;
    HV.rho <$ dkey;
    (m, a) <@ A(SO).choose(r.`1);
    body <@ M.make(m, HV.rho);
    t <- mac HV.mu (e.`2, body, a);
    HV.sk <- r.`2;
    HV.cs <- e.`2;
    b <@ A(SO).attack(e.`2, body, t);
    return b;
  }
}.

(* The reduction to PRF security of the key derivation. *)
module CS (M : Body) (A : Adv_Hop) (O : PRFk.PRF_Oracles) = {
  proc distinguish() : bool = {
    var r, e, m, a, body, t, b;

    r <$ kg;
    e <$ enc r.`1;
    HV.mu <@ O.f(Mu);
    HV.rho <@ O.f(Rho);
    (m, a) <@ A(SO).choose(r.`1);
    body <@ M.make(m, HV.rho);
    t <- mac HV.mu (e.`2, body, a);
    HV.sk <- r.`2;
    HV.cs <- e.`2;
    b <@ A(SO).attack(e.`2, body, t);
    return b;
  }
}.

(* The reduction to the PRG. It is given a string that is either the
   stream of a uniform key or uniform, and uses it as the stream of rho. *)
module DS (A : Adv_Hop) : PRG_Adv = {
  proc distinguish(x : pay) : bool = {
    var r, e, m, a, body, t, b;

    r <$ kg;
    e <$ enc r.`1;
    HV.mu <$ dkey;
    (m, a) <@ A(SO).choose(r.`1);
    body <- pxor m x;
    t <- mac HV.mu (e.`2, body, a);
    HV.sk <- r.`2;
    HV.cs <- e.`2;
    b <@ A(SO).attack(e.`2, body, t);
    return b;
  }
}.

section.

declare module A <: Adv_Hop {
  -HV, -BSV, -KEM.O_CCA2_Default, -RFk.RF, -PRFK.PRF
}.

section Generic.

declare module M <: Body {
  -A, -HV, -BSV, -KEM.O_CCA2_Default, -RFk.RF, -PRFK.PRF
}.

(* With the real shared secret, BS is the secrecy game exactly. No
   correctness is needed: neither side decapsulates the challenge. *)
lemma sec_kem &m :
  Pr[SEC(M, A).main() @ &m : res]
  = Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BS(M, A)).main(false) @ &m : res].
proof.
byequiv => //; proc; inline *.
wp.
call (_:
  HV.sk{1} = KEM.O_CCA2_Default.sk{2} /\
  HV.cs{1} = BSV.cs{2} /\
  KEM.O_CCA2_Default.c'{2} = BSV.cs{2}).
+ by proc; inline *; auto => /> /#.
wp.
call (_: true).
wp.
call (_: true).
by wp; rnd{2}; wp; rnd; wp; rnd; auto.
qed.

(* With a uniform shared secret, BS is CS running against the real PRF. *)
lemma sec_prf &m :
  Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BS(M, A)).main(true) @ &m : res]
  = Pr[PRFk.IND(PRFK.PRF, CS(M, A)).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{2} 1 2.
wp.
call (_:
  KEM.O_CCA2_Default.sk{1} = HV.sk{2} /\
  KEM.O_CCA2_Default.c'{1} = HV.cs{2} /\
  BSV.cs{1} = HV.cs{2}).
+ by proc; inline *; auto => /> /#.
wp.
call (_: true).
wp.
call (_: true).
by wp; rnd; wp; rnd; wp; rnd; auto.
qed.

(* With a random function, the two keys are two uniform samples. *)
lemma sec_rf &m :
  Pr[PRFk.IND(RFk.RF, CS(M, A)).main() @ &m : res] = Pr[IdS(M, A).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
rcondt{1} 5; first by auto => />; smt(mem_empty).
rcondt{1} 9; first by auto => />; smt(mem_set mem_empty).
wp.
call (_: ={HV.sk, HV.cs}); first by sim.
wp.
call (_: true).
wp.
call (_: true).
wp; rnd; wp; rnd; wp; rnd; rnd; auto => />.
by move=> *; rewrite !get_setE.
qed.

end section Generic.

(* With uniform keys and the real body, the game is the PRG game with the
   real stream. *)
lemma sec_prg_real &m :
  Pr[IdS(RealBody, A).main() @ &m : res] = Pr[PRG_Real(DS(A)).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{2} [1..2] 3.
wp.
call (_: ={HV.sk, HV.cs}); first by sim.
wp.
call (_: true).
by wp; rnd; rnd; rnd; rnd; auto.
qed.

(* XOR with a fixed string is an involution, and the uniform distribution
   on bodies gives every string the same weight. Byte strings of one
   length under XOR, with the uniform distribution, meet all three. *)
declare axiom pxorK (x y : pay) : pxor (pxor x y) y = x.

declare axiom pxorC (x y : pay) : pxor x y = pxor y x.

declare axiom dpay_funi : is_funiform dpay.

(* With a uniform string in the place of the stream, the body is uniform,
   which is the game with the random body. *)
lemma sec_prg_ideal &m :
  Pr[PRG_Ideal(DS(A)).main() @ &m : res] = Pr[IdS(RandBody, A).main() @ &m : res].
proof.
byequiv => //; proc; inline *.
swap{1} [1..2] 4.
wp.
call (_: ={HV.sk, HV.cs}); first by sim.
wp.
rnd (fun x => pxor m{1} x) (fun y => pxor m{1} y).
wp.
call (_: true).
wp; rnd{2}; rnd; rnd; rnd; auto => />.
have inv : forall (m x : pay), pxor m (pxor m x) = x.
+ by move=> m x; rewrite pxorC (pxorC m x) pxorK.
move=> *; split; first by move=> x _; rewrite inv.
move=> _; split; first by move=> x _; exact dpay_funi.
move=> _ x x_in; rewrite inv /=.
by move: x_in; rewrite !supportP; smt(dpay_funi).
qed.

(* Payload secrecy of one honest hop. *)
lemma hop_secrecy &m :
  `|Pr[SEC(RealBody, A).main() @ &m : res] - Pr[SEC(RandBody, A).main() @ &m : res]|
  <=
  `|Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BS(RealBody, A)).main(false) @ &m : res]
    - Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BS(RealBody, A)).main(true) @ &m : res]|
  + `|Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BS(RandBody, A)).main(false) @ &m : res]
    - Pr[IND.IND_CCA_P(K, KEM.O_CCA2_Default, BS(RandBody, A)).main(true) @ &m : res]|
  + `|Pr[PRFk.IND(PRFK.PRF, CS(RealBody, A)).main() @ &m : res]
    - Pr[PRFk.IND(RFk.RF, CS(RealBody, A)).main() @ &m : res]|
  + `|Pr[PRFk.IND(PRFK.PRF, CS(RandBody, A)).main() @ &m : res]
    - Pr[PRFk.IND(RFk.RF, CS(RandBody, A)).main() @ &m : res]|
  + `|Pr[PRG_Real(DS(A)).main() @ &m : res] - Pr[PRG_Ideal(DS(A)).main() @ &m : res]|.
proof.
rewrite (sec_kem RealBody &m) (sec_kem RandBody &m).
have := sec_prf RealBody &m.
have := sec_prf RandBody &m.
have := sec_rf RealBody &m.
have := sec_rf RandBody &m.
have := sec_prg_real &m.
have := sec_prg_ideal &m.
smt().
qed.

end section.

print hop_secrecy.
