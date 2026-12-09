# EasyCrypt proofs: the combiner, many challenges, one honest hop

Step 4 of the [formal plan](../plan.md). This directory holds three pieces
of game-based proof in EasyCrypt, all against classical adversaries:

1. **The combiner (P9).** The hybrid KEM of `kem/hybrid.go` is IND-CCA if
   either half is, for one key pair and one challenge ciphertext.
2. **Many challenges.** For any KEM, the IND-CCA advantage against `q`
   challenges under one key is exactly `q` times the advantage of one
   reduction against one challenge. Applied to the hybrid, this carries
   the combiner result to `q` challenges.
3. **One honest hop (toward P4 and P5).** For a single hop and a single
   honest packet, a header that reuses the sender's KEM ciphertext is
   accepted only if it is the sender's header (integrity), and the
   sender's encrypted body is indistinguishable from a uniform string
   (payload secrecy). Both are bounded by the advantages against the KEM,
   the key derivation as a PRF, the MAC and the stream as a PRG.

None of this proves the packet format secure. Part 3 is about one hop in
isolation. It says nothing about a route of several hops, about
unlinkability (P6), or about replay, and [its section](#one-honest-hop)
lists what the model leaves out. Every lemma takes its cryptographic
assumptions as advantage terms in the bound and its other hypotheses as
premises; there is no global axiom and no `admit` in any file.

The combiner part is described first, as it was written. Its lemmas and
their statements are unchanged by the later parts.

## Running

```bash
make easycrypt
```

That runs `run.sh`. For each `.ec` file it:

- checks the file with `easycrypt compile -no-eco`, so nothing comes from EasyCrypt's cache;
- fails the file if it contains `admit`, `admitted` or a global `axiom`;
- compares the statements the file prints with the file of the same name in `expected/`.

The expected files hold the theorems exactly as EasyCrypt states them,
hypotheses included, so a change that weakens a statement shows up as a
diff. `run.sh --update` rewrites them; read the diff before committing one.
Two runs of all nine files took 23.29 and 22.08 seconds on the development
machine (`time -p make easycrypt`, 2026-12-08). `make check` does not run
it.

A file that requires another prints that file's statements too, so
`expected/HybridMulti.txt` and `expected/HopHybrid.txt` repeat the
statements of the files they build on. The statements of `Combiner.ec`,
`HybridFirst.ec`, `HybridSecond.ec` and `XorAttack.ec` in `expected/` are
byte for byte what they were before the later parts were added.

## Files

| File | Contents |
|---|---|
| `Combiner.ec` | The component KEMs, the PRF and its input functions `in1` and `in2`, the combiner, the hybrid KEM, and clones of the standard library's KEM and PRF theories. It also holds the lemmas that the Go and cross inputs separate and that the own-ciphertext input does not, plus the two game lemmas both proofs share. |
| `HybridFirst.ec` | The reductions `B1` and `C1`, the game hops, `hybrid_cca_first` and `hybrid_cca_first_delta`. |
| `HybridSecond.ec` | The same with the halves' roles exchanged: `B2`, `C2`, `hybrid_cca_second` and `hybrid_cca_second_delta`. |
| `XorAttack.ec` | The negative control `xor_attack`. |
| `MultiChal.ec` | A theory over any KEM: the multi-challenge game `MC`, the hybrid games `Hyb`, the reduction `B`, and `mc_from_single`. |
| `HybridMulti.ec` | The hybrid's key generation and encapsulation as distributions, the proof that they are the code of the hybrid module (`bridge`), and `hybrid_mc_first`, `hybrid_mc_second` and their `_delta` forms. |
| `Hop.ec` | A theory over any KEM: the model of one hop, the games `INT` and `SEC`, the reductions, and `hop_integrity`, `hop_integrity_delta` and `hop_secrecy`. |
| `HopAttack.ec` | Negative controls for the two hop games: `int_attack`, `sec_attack_real` and `sec_attack_rand`. |
| `HopHybrid.ec` | The hop theory cloned for the hybrid KEM, with the combiner lemmas applied: `hop_integrity_hybrid_first`, `hop_integrity_hybrid_second`, `hop_secrecy_hybrid_first` and `hop_secrecy_hybrid_second`. |
| `run.sh`, `expected/` | The runner and the statements it checks against. |

## Tool versions

Recorded on 2026-12-08 from `easycrypt config` and from the provers.

| Component | Version |
|---|---|
| EasyCrypt | git hash `r2026.10-27-g95e489c`, opam switch `pq-formal` |
| OCaml | 5.2.1. EasyCrypt warns that OCaml 5.0 to 5.3 have a garbage collector regression; nothing here came near it. |
| Why3 | 1.9.0 |
| Alt-Ergo | 2.4.3 |
| Z3 | from Homebrew; `z3 --version` reports `Z3 version 5.4.2 - 64 bit` |

`easycrypt config` lists the known provers as Alt-Ergo@2.4.3,
Alt-Ergo[FPA]@2.4.3, Z3@5.4.2, Z3[counterexamples]@5.4.2 and Z3[noBV]@5.4.2.
Each of the nine files was also checked with one prover at a time
(`easycrypt compile -no-eco -p Alt-Ergo` and `-p Z3`) on the tree as
committed, and every file passed with either prover alone. Whether `-p`
also restricts the provers used for a file's dependencies was not
determined; each file was the main file of one such run per prover. An
earlier version of the combiner proof had one `smt` call that only
Alt-Ergo could close; it was replaced by a manual proof. Six solver calls
in the later files failed under one prover alone (three in `MultiChal.ec`,
three in `Hop.ec`); each was replaced by manual steps or given a helper
lemma.

The combiner proofs use `smt` in 29 places: 13 in each proof file and 3 in
`XorAttack.ec`. The later files call the solvers as counted by `grep -o`
on the committed files:

| File | `smt(` | `/#` |
|---|---|---|
| `MultiChal.ec` | 1 | 18 |
| `HybridMulti.ec` | 4 | 7 |
| `Hop.ec` | 13 | 5 |
| `HopAttack.ec` | 0 | 0 |
| `HopHybrid.ec` | 4 | 1 |

Those calls close case splits over the definitions of the combiner, of
hybrid decapsulation and of the hop's processing, side conditions about
map lookups, list membership, loop counters and distributions, and the
final arithmetic over probabilities. None of them carries a cryptographic
step.

## The combiner

`hybrid_cca_first` bounds the hybrid's IND-CCA advantage by the first KEM's
IND-CCA advantage plus the PRF advantage of the combiner's keyed function,
each against an explicit reduction, assuming the first KEM is perfectly
correct. `hybrid_cca_second` does the same for the second KEM. The `_delta`
variants drop perfect correctness, add twice the KEM's decapsulation
failure probability to the bound, and assume the adversary terminates. All
four hold for any PRF input in which the secure half's PRF sees the other
half's ciphertext. The Go combiner meets that condition, and so does the
two-KEM combiner in Stainton's paper. `xor_attack` shows that combiners
which fail it are broken. Every hypothesis is a premise of the lemma that
uses it.

The lemmas take three things as given: the component KEM is IND-CCA,
HMAC-SHA256 is a PRF, and the adversary is classical. The classical half
(the DHKEM) has no IND-CCA proof in this repository, so `hybrid_cca_first`
depends on a claim nobody has proven.

**Scope: one user, one challenge.** The game of these four lemmas has one
hybrid key pair and one challenge ciphertext. Sphinx does not look like
that: a node's key receives an encapsulation for every packet routed
through it. [Many challenges](#many-challenges) below supplies the hybrid
argument from one challenge to `q`, at a factor of `q` in the bound. It is
still one key pair: there is no multi-user notion here.

### The model

**KEMs.** A component KEM is three operators:

- a key-generation distribution;
- an encapsulation distribution for each public key;
- a decapsulation function `sk -> ct -> key option`.

The distributions may be sub-distributions. A key generation or
encapsulation that fails, as the Go DHKEM's does on a seed that is zero or
not below the group order, is a run that produces nothing. Every lemma
except `xor_attack` holds without assuming any KEM distribution is
lossless. ML-KEM and the hashed ElGamal DHKEM of `kem/dhkem.go` both fit
this model: neither keeps state, and both decapsulate deterministically.

Nothing in the proofs assumes what decapsulation does with a ciphertext it
did not produce. ML-KEM returns a pseudorandom key (implicit rejection); the
DHKEM returns an error on a point that does not parse. Both are covered.

**The security notions.** The KEM games come from the standard library's
`KeyEncapsulationMechanisms` theory. The game is `IND_CCA_P` with the
provided bit: the modern single-stage IND-CCA game with one key pair and
one challenge. Its decapsulation oracle, `O_CCA2_Default`, refuses exactly
the challenge ciphertext. Advantage is `|Pr[main(false)] - Pr[main(true)]|`,
with the random key uniform on 256-bit words. The PRF game is the library's
`PRF` theory: the keyed function against a lazily sampled random function,
with the key uniform on 256-bit words.

**The combiner.** Shared secrets are 256-bit words (`SharedSecretSize` is
32). The combiner is

```text
comb ss1 ss2 c = F ss1 (in1 c) XOR F ss2 (in2 c)
```

where `F` is the PRF and `in1` and `in2` are arbitrary functions from the
joint ciphertext to the PRF's input type, `int * (ct1 * ct2)`. Hybrid
decapsulation fails if either half fails, as `Decapsulate` does.

The lemma for the first half assumes only `in1_sep`: two ciphertexts with
the same first half but different second halves get different `in1`.
`in2_sep` is the same condition for the second half. Combiner.ec defines
two instances and proves they meet both conditions:

- `go_in1 c = (1, c)` and `go_in2 c = (2, c)`. This is the Go combiner: both ciphertexts in both PRF inputs, with an index. Proven by `go_in1_sep` and `go_in2_sep`.
- `cross_in1 c = (1, (_, c2))` and `cross_in2 c = (2, (c1, _))`. This is Stainton's form, where each PRF sees only the other half's ciphertext. Proven by `cross_in1_sep` and `cross_in2_sep`.

As with `F` standing for HMAC, reading a lemma as a statement about the Go
combiner means substituting a concrete function for the abstract operator.
That substitution was not carried out as an EasyCrypt clone.

**What is abstracted.** The label `"pq-sphinx/hybrid/" || name` is a
constant prefix of every PRF input, so it is folded into `F`. The PRF
assumption is therefore about the function `HMAC-SHA256(k, label || .)`,
which is what the code computes.

The code's joint ciphertext is the byte string `ct1 || ct2`; the model uses
a pair. Each half has a fixed length, and `Decapsulate` rejects any other
total length before it touches a key, so the string and the pair determine
each other. That is argued from the code, not modelled.

Public keys are honest pairs; parsing is not modelled.

### What is proven

| Lemma | File | Hypotheses | Bound on the hybrid's IND-CCA advantage |
|---|---|---|---|
| `hybrid_cca_first` | `HybridFirst.ec` | `in1_sep`; `dec1_correct`: the first KEM is perfectly correct | `Adv_cca(K1, B1(RealKey, A)) + Adv_cca(K1, B1(RandKey, A)) + Adv_prf(C1(RealKey, A)) + Adv_prf(C1(RandKey, A))` |
| `hybrid_cca_first_delta` | `HybridFirst.ec` | `in1_sep`; `A_ll`: the adversary terminates when its oracle does | the same plus `2 * Pr[Correctness(K1) fails]` |
| `hybrid_cca_second` | `HybridSecond.ec` | `in2_sep`; `dec2_correct` | the same four terms with `K2`, `B2`, `C2` |
| `hybrid_cca_second_delta` | `HybridSecond.ec` | `in2_sep`; `A_ll` | the same plus `2 * Pr[Correctness(K2) fails]` |
| `xor_attack` | `XorAttack.ec` | see the negative controls below | advantage exactly `1 - 1/2^256` for one adversary |

Every lemma also carries the usual memory restriction: the adversary
cannot read or write the global variables of the games or the reductions.
`Correctness(K)` is the library's correctness game: generate keys,
encapsulate, decapsulate, and fail if the key does not come back.

The proofs of the `_delta` lemmas use a hypothesis `M_ll`: the mode that
hands the adversary its key terminates. It lives inside an inner section,
so it is not a premise of any lemma above. The `_delta` proofs discharge it
for both modes (`real_ll` and `rand_ll`).

The statement of `hybrid_cca_first`, as EasyCrypt prints it, is in
`expected/HybridFirst.txt`; the others are beside it.

**How the proof goes.** Each direction is a chain of exact game equalities
with two assumption steps. `M` is either mode of handing the adversary its
key: `RealKey` returns the real key and `RandKey` a fresh uniform one. With
the first half as the secure one:

| Lemma | Step | How |
|---|---|---|
| `Hyb_real`, `Hyb_rand` | The library's game with bit `b` is the game `HG(M)`. | Reordering samples. |
| `hop_kem` | `HG(M)` is the first KEM's game with the real key, against `B1(M)`. | `B1` makes the second half itself and asks its own oracle for the first. At the challenge's first ciphertext, which its oracle refuses, it uses the key it was given. That is exact only if this key decapsulates back to itself, which is `dec1_correct`. |
| `hop_prf` | The first KEM's game with a random key, against `B1(M)`, is the real PRF game against `C1(M)`. | `C1` makes both halves and asks the PRF oracle wherever the first secret is the challenge's. |
| `hop_rf` | With a random function, `RealKey` and `RandKey` give the same game. | The challenge key is the random function at `in1 c*` XORed with a value the reduction computes. A query `c` reaches the function only when `c` shares the first half with `c*`. The oracle refuses `c*` itself, and `in1_sep` makes `in1 c` differ from `in1 c*`, so the challenge point is never read again and the key is uniform. |
| `kem1_upto`, `bad1_corr`, `kem1_close` | `hop_kem` with a failure rate. | An up-to-bad step. The games agree unless the challenge's first ciphertext fails to decapsulate to its key. That event is fixed before the adversary runs. Its probability is at most the correctness game's, through `CorrX1`: the correctness game followed by the second half's sampling, which can only lose runs (`corrX1_le`). |

The reductions' resources are read off their code; EasyCrypt checks
nothing about them here. Each reduction runs the adversary once. `B1`
answers each decapsulation query with at most one query to its own oracle.
`C1` makes one PRF query for the challenge and at most one per
decapsulation query.

### Findings about the instantiation

**Stainton's combiner is secure too.** His Algorithm 16 feeds each PRF the
other half's ciphertext only. Its input functions meet `in1_sep` and
`in2_sep` (`cross_in1_sep`, `cross_in2_sep`), so all four target lemmas
cover it under the same assumptions as the Go combiner. What matters is
that the secure half's PRF sees the other half's ciphertext; its own
ciphertext is not needed. Without the other half's ciphertext the
combiner is broken (`xor_attack`).

**The split-key PRF notion is not needed.** The plan was to prove, or take
as a named axiom, that `F(k1, 1 || x) XOR F(k2, 2 || x)` is a split-key PRF
in the sense of Giacon, Heuer and Poettering, and then apply their theorem.
The proof does neither: it reduces the hybrid directly to the plain PRF
security of `F` under one uniform key.

That route is shorter, and it avoids a trap. Suppose a split-key PRF game
lets the adversary choose the other key afresh for each query. Then the
XOR of two PRF calls fails it: two queries on the same `x`, with other
keys `k2` and `k2'`, return values whose XOR is
`F(k2, 2 || x) XOR F(k2', 2 || x)`, and the adversary can compute that. In
the KEM game this cannot happen, because the other half's key is a
function of the ciphertext. Whether the paper's definition is the one that
fails was not checked, because the paper could not be fetched (see below).

**Index byte and label.** The proof in this model uses neither. The lemmas
hold for any `in1` and `in2` meeting the separation conditions, including
`in1 = in2`, so the index never enters. The label is a constant prefix
folded into `F`.

That is a statement about this model only. The model has two independent
key pairs whose halves have distinct types. It says nothing about:

- related keys;
- the same KEM used on both sides with a reused key;
- keys chosen by the adversary.

Whether the index or the label matters in any of those settings was not
examined.

**Implicit rejection.** ML-KEM's pseudorandom key on an invalid ciphertext
is covered, because no step assumes decapsulation fails. The second half's
secret at a mauled second ciphertext is whatever `dec2` returns. The
reduction computes it itself, or gets it from its own oracle.

**Decapsulation failure.** ML-KEM is not perfectly correct, and it is the
second half of every hybrid `kem/hybrid.go` defines. So `hybrid_cca_second`
with `dec2_correct` does not apply to those hybrids as they are;
`hybrid_cca_second_delta` does, with an extra term of twice ML-KEM's failure
probability.

For the first half, a DHKEM, perfect correctness holds given the group
laws. `KemDH.lean` in the [Lean model](../lean/README.md) proves that for
hashed ElGamal over an abstract group, which is what `dec1_correct` asks
for.

**Seed rejection.** The Go DHKEM's `DeriveKeyPair` and `Encapsulate` reject
some seeds, so its key generation and encapsulation are sub-distributions.
The `_delta` lemmas assume nothing about losslessness, so they cover this
directly; a rejected seed is a run that ends without output. ML-KEM's
distributions do not fail. The two perfect-correctness lemmas never
assumed losslessness.

**The classical half.** `hybrid_cca_first` reduces the hybrid to the DHKEM's
IND-CCA security, and that security is not proven anywhere in this
repository; the [hybrids page](../../wiki/concepts/hybrid-kems.md) says so.
Suppose a classical adversary breaks ML-KEM. Then the claim that the hybrid
still resists that adversary is exactly as strong as the unproven claim
that the hashed ElGamal DHKEM is IND-CCA.

**Classical adversaries only.** EasyCrypt reasons about classical
probabilistic programs, so every lemma here is about classical adversaries.
Issue <https://github.com/Roasbeef/pq-sphinx/issues/1> asks whether the
combiner's proof holds in the quantum random oracle model.

The proof here uses no random oracle at all. HMAC-SHA256 is assumed to be a
PRF, which is a standard-model assumption. The only random function is the
one the PRF game introduces, and only the reductions query it.

What follows is argued, not checked. A version for quantum adversaries
would need:

1. The component KEM's IND-CCA security against quantum adversaries. For ML-KEM that is itself a quantum random oracle model result about its hashes.
2. HMAC-SHA256 to be a PRF against quantum adversaries that make classical queries. The PRF key is secret, so the adversary never evaluates the function itself.
3. The reductions to stay valid. That is plausible: each runs the adversary once, straight through, without rewinding, and answers classical decapsulation queries.

Checking this would need a tool with a quantum program logic, such as qRHL
or EasyPQC. EasyCrypt cannot do it.

### Negative controls

`xor_attack` in `XorAttack.ec` replaces the combiner with
`p1(ss1, ct1) XOR p2(ss2, ct2)`, for arbitrary functions `p1` and `p2` of
one secret and that half's own ciphertext. Three combiners are instances:

- plain `ss1 XOR ss2`;
- the Go combiner with the ciphertext removed from the PRF input;
- each PRF seeing only its own half's ciphertext, `F(ss1, c1) XOR F(ss2, c2)`.

None of them meets `in1_sep`; `own_in1_not_sep` in `Combiner.ec` shows this
for the third.

The lemma exhibits an adversary whose IND-CCA advantage is exactly
`1 - 1/2^256`. Its hypotheses are:

- the second KEM's key is a public function `g` of its ciphertext (`dec2_pub`, `enc2_pub`);
- some `flip` gives a different second ciphertext (`flip_ne`);
- the first KEM is perfectly correct (`dec1_correct`);
- all four KEM distributions are lossless.

Nothing is assumed about the first KEM's security. The first KEM can be
IND-CCA secure, and the hybrid is still broken.

The hypotheses can all hold at once. Take a second KEM whose ciphertexts
are uniformly chosen bits, with `g` any function of the bit and `flip`
negation, and a first KEM that is perfectly correct, such as hashed
ElGamal. That instance is argued here, not built in EasyCrypt.

**How the attack works.** The adversary asks to decapsulate the challenge
with only its second half changed, `(c1*, flip c2*)`. That is a different
ciphertext, so the oracle answers. The answer is
`p1(ss1*, c1*) XOR p2(g(c2'), c2')`, from which the adversary recovers
`p1(ss1*, c1*)` and then the real key.

This is where the positive proof breaks. In `hop_rf` the same query
reaches the random function at `in1 (c1*, c2')`, which `in1_sep` makes a
fresh point. Without the second ciphertext in the first input, the query
reaches the challenge's own point, and the step that makes the challenge
key uniform no longer holds.

### The paper

The brief asked for the Giacon, Heuer and Poettering paper ("KEM
Combiners", ePrint 2018/024) to be read for three things: its split-key PRF
definition, its theorem, and the lemma about the XOR of PRFs. On
2026-12-08 the ePrint PDF returned a bot-check page instead of the paper,
and the publisher's copy redirected to a sign-in page, so the paper was not
read.

No theorem or lemma number from it is cited here, and nothing in this
development depends on it. The proof is direct, and its assumptions are
the IND-CCA security of one component KEM and the PRF security of `F`. The
ePrint abstract did load. It describes black-box combiners that are CCA
secure if at least one ingredient KEM is, some of them under standard
assumptions.

### Revisions

These changes followed an independent audit:

- The PRF inputs became the abstract `in1` and `in2` with separation hypotheses, which covers Stainton's combiner.
- The `_delta` lemmas lost their losslessness hypotheses (`kg1_ll`, `enc1_ll`, `kg2_ll`, `enc2_ll`). Their bounds are unchanged.
- `xor_attack` was generalised to own-ciphertext combiners.

Every target lemma gained `in1_sep` or `in2_sep` as a premise. For the Go
combiner these are proven (`go_in1_sep`, `go_in2_sep`).

## Many challenges

`MultiChal.ec` is a theory over a KEM given by three operators, in the
same shape as the components of the combiner: a key generation
distribution, an encapsulation distribution for each public key, and a
deterministic decapsulation. None of the distributions is assumed
lossless.

**The game.** `MC(A).main(b)` generates one key pair and makes `q`
encapsulations under the public key. The adversary receives the public key
and the list of all `q` challenges at once. Each challenge is a ciphertext
with, if `b` is false, the key encapsulated in it, and if `b` is true, a
fresh key from the same distribution the library's game uses. The
adversary has a decapsulation oracle that refuses each of the `q`
challenge ciphertexts and answers every other query. The advantage is
`|Pr[MC(A).main(false)] - Pr[MC(A).main(true)]|`. All `q` keys are real or
all are random; there is no per-challenge bit.

This is the `q`-fold version of the library's single-stage game, in which
the adversary gets its one challenge before it can ask anything. It is not
the game in which the adversary asks for challenges one at a time, between
decapsulation queries. In that game a query made before a ciphertext
becomes a challenge would be answered, and here it is refused from the
start. The two differ only when the adversary submits a ciphertext that an
honest encapsulation later produces. That difference was not bounded here.
The adaptive game cannot be reduced to the library's single-stage game
without such a bound, because the reduction's own oracle refuses its
challenge from the start.

**The result.**

| Lemma | File | Hypotheses | Statement |
|---|---|---|---|
| `mc_from_single` | `MultiChal.ec` | `0 < q` | `Adv_mc(A) = q * Adv_cca(K, B(A))`, an equality |
| `hybrid_mc_first` | `HybridMulti.ec` | `0 < q`; `in1_sep`; `dec1_correct` | `Adv_mc(H, A) <= q * (bound of hybrid_cca_first for B(A))` |
| `hybrid_mc_second` | `HybridMulti.ec` | `0 < q`; `in2_sep`; `dec2_correct` | the same with `hybrid_cca_second` |
| `hybrid_mc_first_delta` | `HybridMulti.ec` | `0 < q`; `in1_sep`; `enc1_ll`, `enc2_ll`: both encapsulation distributions are lossless; `A_ll`: the adversary terminates when its oracle does | `Adv_mc(H, A) <= q * (bound of hybrid_cca_first_delta for B(A))`, so the failure term is `2 * q * Pr[Correctness(K1) fails]` |
| `hybrid_mc_second_delta` | `HybridMulti.ec` | the same with `in2_sep` | the same with `hybrid_cca_second_delta` and `K2` |

The statements as EasyCrypt prints them are in `expected/MultiChal.txt` and
`expected/HybridMulti.txt`.

**The reduction.** `B(A)` draws a position `i` uniformly from `0` to
`q - 1`. It puts the challenge it was given at position `i`, makes the `i`
challenges before it itself with fresh keys, and makes the `q - i - 1`
after it itself with their real keys. It answers a decapsulation query
through its own oracle unless the query is one of the `q` ciphertexts. Its
resources, read off its code and not checked by EasyCrypt: it runs the
adversary once, makes `q - 1` encapsulations, and forwards each
decapsulation query at most once.

**How the proof goes.**

| Lemma | Step | How |
|---|---|---|
| `MC_false`, `MC_true` | `MC` with `b` false is hybrid game 0, and with `b` true is hybrid game `q`. | In hybrid game `i` the first `i` challenges carry fresh keys. |
| `hop_f`, `hop_t` | The library's game with the real key against the reduction at position `i` is hybrid game `i`; with a random key it is hybrid game `i + 1`. | The loop of the hybrid game is split at `i`, and the encapsulation at position `i` is moved to the front, where the library's game makes it. The oracles agree because the one ciphertext the library's oracle refuses is on the refused list (`dec_hop`). |
| `rand_f`, `rand_t` | The library's game against `B` is the game against the reduction at a uniform position. | The position sample is moved to the front. |
| `mc_from_single` | The equality. | The standard library's `telescoping_sum` over the hybrid games and its total probability lemma for a uniform integer, `TotalProb.TotalRange.total_prob_drange`. |

The standard library's `GlobalHybrid` theory was read and not used. Its
`hybrid_gen` gives a sum of `q` absolute values, one per position, which is
weaker than one reduction with a factor of `q`. Its `Param.hybrid_param`
gives the equality but wants the two sides as one oracle with an `init` and
a single procedure, and the library's KEM game would have had to be
wrapped in that shape. The proof here uses the same two library lemmas
that `hybrid_param` is proven with.

**Carrying it to the hybrid.** The hybrid module `H` of `Combiner.ec` draws
two samples in key generation and two in encapsulation. `HybridMulti.ec`
defines the distributions `hkg` and `henc` as the product of the halves'
distributions with the results arranged as `H` arranges them, proves that
`H`'s procedures have exactly those output distributions (`kg_eq`,
`enc_eq`), and concludes that the single-challenge game of the cloned
theory is the library game for `H` that the combiner lemmas are stated in
(`bridge`). The four `hybrid_mc_` lemmas then apply a combiner lemma to the
adversary `B(A)`.

**What the `_delta` forms cost.** The combiner's `_delta` lemmas need their
adversary to terminate. Here that adversary is `B(A)`, which makes
encapsulations, so the `_delta` forms assume both encapsulation
distributions are lossless. The single-challenge `_delta` lemmas did not
need that, and it matters: the Go DHKEM's `Encapsulate` rejects some seeds,
so as a distribution over seeds it is not lossless. A caller that draws a
new seed on rejection samples from the lossless conditional distribution.
That reading is argued here and is not modelled. `hybrid_mc_first` and
`hybrid_mc_second` assume nothing about losslessness.

## One honest hop

`Hop.ec` is a theory over a KEM given by three operators. It models one
hop of [the spec](../../spec/pq-onion-routing.md) and one honest sender.

**The model.**

| Object | In the model | In the spec |
|---|---|---|
| Header | A KEM ciphertext `c`, a body, associated data `a` and a tag `t`. | `version`, `kem_ciphertext`, `routing_info`, `hmac`, with `ad` supplied alongside. |
| Key derivation | `kdf ss label`, an abstract function, with labels `Rho`, `Mu`, `Um`, `Ammag`, `Replay`. Only `Mu` and `Rho` are used. | `HMAC(key = key_type, message = ss)`. |
| Stream | `prg rho`, an abstract function from a key to a body-sized string. | The ChaCha20 keystream under `rho` with a zero nonce, cut to `R` bytes. |
| MAC | `mac mu (c, body, a)`, an abstract function; verification recomputes and compares. | `HMAC(mu, version \|\| kem_ciphertext \|\| routing_info \|\| ad)`, compared in constant time. The version is a constant prefix and is folded into `mac`. |
| Processing | `hop sk c body a t`: decapsulate; reject if that fails; derive `mu` and `rho`; reject if the tag differs; otherwise return `body XOR prg rho`. | Steps 2 to 4 of "Onion decryption". |
| Sender | One encapsulation to the hop's key; `body = m XOR prg rho`; `t = mac mu (c, body, a)`. | Step 2 of "Packet construction" and sub-steps 3 and 5 of its step 5, for one hop, without the frame, the shift or the filler. |

Bodies are an abstract type with an abstract XOR and an abstract uniform
distribution. `hop_secrecy` assumes that XOR with a fixed string is an
involution, that XOR commutes, and that the distribution gives every
string the same weight. It does not assume the distribution is lossless,
so the statement also holds, and says little, for a distribution that
gives every string weight zero. Byte strings of one length with the
uniform distribution meet all three; that instance is not built in
EasyCrypt.

**The adversary.** It runs in two steps. First it sees the hop's public
key and chooses the payload `m` and the associated data `a` of the honest
header, with no oracle. Then it is given the honest header and an oracle
that processes headers. On acceptance the oracle returns the whole
decrypted body. A real hop shows the decrypted bytes only in the packet it
forwards, but it also shows something the oracle does not: the forwarded
packet ends with stream bytes `R` through `R + s - 1` of `rho`, beyond the
`R` bytes the model's `prg` stands for. So the oracle is neither more nor
less than a real hop.

**Integrity, in plain terms.** The game `INT` generates the hop's key
pair, makes the sender's encapsulation, lets the adversary choose `m` and
`a`, builds the sender's header and hands it over. The oracle processes
every header exactly as the hop would, the sender's own header included.
The adversary wins if the hop ever accepts a header whose KEM ciphertext is
the sender's and whose body, associated data or tag differs from the
sender's. Headers under any other ciphertext do not count: anyone can make
those, since senders are not authenticated. So the statement is that an
honest packet cannot be altered and still be accepted under the same
encapsulation, which is the part of P4 that one hop can express.

**Payload secrecy, in plain terms.** The game `SEC` runs the same way,
except that the header the adversary is given has either the real
encrypted body or a uniform string in its place. In both cases the tag is
computed honestly over whatever body is in the header. The adversary must
tell which. Its oracle refuses every header that carries the sender's KEM
ciphertext, as the library's decapsulation oracle refuses the challenge,
and processes every other header. The advantage is the difference between
the two probabilities of answering `true`.

**The results.**

| Lemma | File | Hypotheses | Bound |
|---|---|---|---|
| `hop_integrity` | `Hop.ec` | `dec_correct`: the KEM is perfectly correct | `Pr[INT wins] <= Adv_cca(K, BI(A)) + Adv_prf(kdf, CI(A)) + Pr[CMA(mac, DI(A)) forges]` |
| `hop_integrity_delta` | `Hop.ec` | `A_choose_ll`, `A_attack_ll`: the adversary terminates | the same plus `Pr[Correctness(K) fails]` |
| `hop_secrecy` | `Hop.ec` | `pxorK`, `pxorC`, `dpay_funi`: the three facts about bodies above | `Adv_sec(A) <= Adv_cca(K, BS(RealBody, A)) + Adv_cca(K, BS(RandBody, A)) + Adv_prf(kdf, CS(RealBody, A)) + Adv_prf(kdf, CS(RandBody, A)) + Adv_prg(DS(A))` |
| `hop_integrity_hybrid_first` | `HopHybrid.ec` | `in1_sep`; `dec1_correct`; the adversary terminates | the bound of `hop_integrity_delta` with the hybrid's IND-CCA term replaced by the bound of `hybrid_cca_first`; the failure term is `Pr[Correctness(H) fails]` for the hybrid as a whole |
| `hop_integrity_hybrid_second` | `HopHybrid.ec` | `in2_sep`; the adversary terminates | the same with `hybrid_cca_second_delta`, so `2 * Pr[Correctness(K2) fails]` is added |
| `hop_secrecy_hybrid_first` | `HopHybrid.ec` | `in1_sep`; `dec1_correct`; the three facts about bodies | the bound of `hop_secrecy` with each of its two IND-CCA terms replaced by the bound of `hybrid_cca_first` |
| `hop_secrecy_hybrid_second` | `HopHybrid.ec` | `in2_sep`; the three facts about bodies; `dpay_ll`: the body distribution is lossless; the adversary terminates | the same with `hybrid_cca_second_delta`, so `4 * Pr[Correctness(K2) fails]` is added |

The KEM and PRF games are the standard library's, as in the combiner. The
MAC game is the library's `MAC.CMA`: the adversary has a tagging oracle
and a verification oracle and wins by returning a valid tag on a message
it never had tagged. The PRG game is written out in `Hop.ec`, because the
library's PRG theory is about stateful generators: the adversary is given
either `prg k` for a uniform key or a uniform string. The statements as
EasyCrypt prints them are in `expected/Hop.txt` and
`expected/HopHybrid.txt`.

Payload secrecy has no MAC term, and integrity has no PRG term. Secrecy
needs no correctness hypothesis, since neither the game nor the reduction
ever decapsulates the sender's ciphertext.

**How the proofs go.**

| Lemma | Step | How |
|---|---|---|
| `int_kem` | `INT` is the KEM's game with the real key, against `BI`. | `BI` uses the key it was given as the secret of the sender's ciphertext and its decapsulation oracle for any other. Exact only if the sender's ciphertext decapsulates to its secret, which is `dec_correct`. |
| `int_upto`, `int_bad`, `int_close` | `int_kem` with a failure rate. | An up-to-bad step, as `kem1_close` in the combiner proof. |
| `int_prf` | The KEM's game with a random key, against `BI`, is the real PRF game against `CI`. | `CI` asks the PRF oracle for `mu` and `rho` of the sender's ciphertext, once each. |
| `int_rf` | With a random function, `mu` and `rho` are two independent uniform keys. | The labels differ, so the two queries are to fresh points. |
| `int_mac` | A win against uniform keys is a forgery. | `DI` gets the sender's tag from the tagging oracle and checks headers under the sender's ciphertext with the verification oracle. A header that is accepted and differs from the sender's has a different MAC input, because the tag is a function of the input. So it is a message never tagged. |
| `sec_kem`, `sec_prf`, `sec_rf` | The same three steps for `SEC`, written once for either body. | As above, without correctness. |
| `sec_prg_real`, `sec_prg_ideal` | With uniform keys, the real body is the PRG game with the real stream, and the PRG game with a uniform string is the random body. | `DS` uses the string it is given as the stream. XOR of the payload with a uniform string is uniform. |

The reductions' resources are read off their code. Each runs the adversary
once. `BI` and `BS` make at most one decapsulation query per oracle query.
`CI` and `CS` make two PRF queries. `DI` makes one tagging query and at
most one verification query per oracle query.

**What the hop model leaves out.**

- **More than one hop.** There is one hop and one layer of encryption.
  Nothing here composes hops into a route, and the body the hop decrypts
  is not parsed into a frame, a next ciphertext and a next tag. The filler
  and the shift of `routing_info` are absent, and so are the stream bytes
  past `R` that the hop appends when it forwards. The PRG assumption here
  is about the first `R` bytes of the stream only.
- **More than one honest packet.** The sender encapsulates once. A node key
  that receives `q` honest packets needs the hop games with `q` honest
  headers. `MultiChal.ec` gives the KEM notion that such a proof would
  reduce to, and the two were not put together.
- **Unlinkability (P6).** Not stated and not approached.
- **Replay.** The hop keeps no replay log. In `INT` the sender's own header
  is processed as often as the adversary submits it. In `SEC` every header
  under the sender's ciphertext is refused, which is what a hop with the
  spec's replay log does once it has accepted the sender's packet, but that
  correspondence is argued and the log is not modelled.
- **Altered headers in the secrecy game.** Because `SEC`'s oracle refuses
  the sender's ciphertext outright, `hop_secrecy` says nothing about what
  the hop reveals when it processes an altered header under that
  ciphertext. `hop_integrity` says such a header is rejected except with
  its bound. A single secrecy game whose oracle refuses only the sender's
  exact header, with a bound that adds the MAC term, was not proven.
- **An oracle while choosing.** The adversary chooses the payload and the
  associated data before it has any oracle.
- **The other keys.** `um`, `ammag` and the replay tag are derived from the
  same secret and are never given to the adversary here. Failure messages
  are not modelled.
- **Parsing and lengths.** Headers are tuples. The version byte, the fixed
  lengths and the rejection of a malformed frame are not modelled.
- **Quantum adversaries.** As for the combiner.

**What the assumptions are.** Three of the four are about concrete
functions that the model keeps abstract, and substituting the concrete
function is not carried out in EasyCrypt.

- The key derivation `kdf ss label` is assumed to be a PRF keyed by `ss`.
  In the spec that is `HMAC(key = label, message = ss)`: the secret is the
  message and the label is the key. So this is the assumption that HMAC is
  a PRF when keyed through its message input, which is a different
  assumption from the one the combiner makes about HMAC keyed through its
  key input.
- The stream is assumed to be a PRG on a uniform key: ChaCha20 with a
  fixed nonce, used once per key.
- The MAC is assumed unforgeable under chosen messages with a uniform key.
- The KEM is assumed IND-CCA in the library's single-challenge game.

**Negative controls.** `HopAttack.ec` shows each game is won when the
primitive it should depend on is broken.

| Lemma | Broken primitive | Result |
|---|---|---|
| `int_attack` | `mac_no_body`: the tag does not depend on the body. | An adversary that changes the body of the sender's header wins `INT` with probability 1. |
| `sec_attack_real`, `sec_attack_rand` | `prg_const`: the stream is the same for every key. | An adversary that tests the body against the payload XORed with that stream answers `true` with probability 1 on the real header, and with the weight of one string under the body distribution on the random one. |

Both attacks assume key generation and encapsulation are lossless, and
`int_attack` assumes perfect correctness and a function `flip` that changes
every body.

## Mutations

Each of these changes was made to a copy of the files in a scratch
directory on 2026-12-08, and the file was checked again. Every one stopped
the check, with exit status 1, in the lemma named.

| Change | File | Fails in |
|---|---|---|
| The multi-challenge oracle refuses only the first challenge ciphertext. | `MultiChal.ec` | `dec_hop` |
| The reduction gives the challenges after its own fresh keys in place of their real ones. | `MultiChal.ec` | `hop_f` |
| Hybrid game `i` gives fresh keys to the first `i + 1` challenges. | `MultiChal.ec` | `MC_false` |
| A win in `INT` is any accepted header that differs from the sender's, under any ciphertext. | `Hop.ec` | `int_kem` |
| The game with uniform keys encrypts the body with the stream of `mu`. | `Hop.ec` | `int_prf` |
| The oracle of `SEC` processes headers under the sender's ciphertext. | `Hop.ec` | `sec_kem` |
| The real body is the payload in clear. | `Hop.ec` | `sec_prg_real` |
| The MAC reduction computes the sender's tag under a fixed key and does not ask its oracle. | `Hop.ec` | `int_mac` |

These show that the proofs depend on the lines changed. The first, fourth
and sixth change a game into one that is trivially won, and the check
fails because the reduction no longer matches it.

## Not done

- **A multi-user notion.** Everything here has one key pair.
- **The adaptive multi-challenge game.** See [Many challenges](#many-challenges).
- **The hop games with many honest packets, and everything else the hop model leaves out.** See [One honest hop](#one-honest-hop).
- **The hybrid's failure probability in terms of its halves.** The hybrid integrity lemmas carry `Pr[Correctness(H) fails]` as it is.
- **Resource accounting in EasyCrypt.** The query counts above are read off the code.
- **The DHKEM's IND-CCA security and a bound on ML-KEM's failure probability.** Both are inputs to the lemmas, not results.
- **The Go and cross instances as EasyCrypt clones.** The instances are substitutions for abstract operators, argued and not mechanized. The same holds for HMAC and ChaCha20 in the hop model.
- **Nesting.** The hybrid is itself a KEM of the kind modelled, so a nested hybrid is in principle an instance of these lemmas. That instantiation was not carried out.
- **Quantum adversaries.** See above.
