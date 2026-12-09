import PqSphinx.Bytes

/-!
# The KEM as a structure with laws

`KEM` is the Lean counterpart of the Go interface `kem.Scheme`: key
derivation from a seed, encapsulation from a seed, and decapsulation. Unlike
the Go interface it carries a proof as a field. `encaps_ct` says every
ciphertext has the scheme's size, so a value of type `KEM` cannot be built
from an implementation whose ciphertexts vary in length.

Correctness is kept apart from the structure, in two forms.

* `KEM.RoundTrips` is correctness of one encapsulation: under this key pair
  and this seed, decapsulation returns the secret encapsulation produced.
* `CorrectKEM` extends `KEM` with the law that every encapsulation to a
  derived key pair round trips.

The split is deliberate. ML-KEM and Kaiburr are specified with a nonzero
decapsulation failure rate, which FIPS 203 gives as about `2^-164.8` for
ML-KEM-768, so no proof of the `correct` field is known for them and they
are not offered as `CorrectKEM` values. The packet theorems are therefore
stated over a plain `KEM` with a `RoundTrips` hypothesis for each hop, which
is the event a probability argument covers, and specialized to `CorrectKEM`
where no hypothesis is needed. `KemDH.lean` shows a Diffie-Hellman KEM over
an abstract group is a `CorrectKEM`.

Every hybrid the Go code defines pairs a Diffie-Hellman KEM with ML-KEM, so
none of them is a `CorrectKEM`. They are covered by `hybrid_roundTrips` and
the conditional packet theorem, not by `hybridCorrect`.

Nothing here is about security. These are functional laws.
-/

namespace PqSphinx

/-- A key encapsulation mechanism, as `kem.Scheme` presents one. Every
operation is a deterministic function of its seed, as in the Go code, and
returns `none` where the Go code returns an error. -/
structure KEM where
  /-- Parsed encapsulation keys. -/
  PublicKey : Type
  /-- Decapsulation keys. -/
  SecretKey : Type
  /-- `CiphertextSize`. -/
  ctSize : Nat
  /-- `KeySeedSize`. -/
  keySeedSize : Nat
  /-- `EncapSeedSize`. -/
  encSeedSize : Nat
  /-- `DeriveKeyPair`. -/
  keygen : Bytes → Option (PublicKey × SecretKey)
  /-- `Encapsulate`: the ciphertext and the shared secret. -/
  encaps : PublicKey → Bytes → Option (Bytes × Bytes)
  /-- `Decapsulate`. -/
  decaps : SecretKey → Bytes → Option Bytes
  /-- Every ciphertext has the scheme's size. -/
  encaps_ct : ∀ pk seed ct ss, encaps pk seed = some (ct, ss) → ct.length = ctSize

/-- One encapsulation round trips: if encapsulating to `pk` under `seed`
succeeds, decapsulating the ciphertext with `sk` returns the same secret. -/
def KEM.RoundTrips (K : KEM) (pk : K.PublicKey) (sk : K.SecretKey)
    (seed : Bytes) : Prop :=
  ∀ ct ss, K.encaps pk seed = some (ct, ss) → K.decaps sk ct = some ss

/-- A perfectly correct KEM: every encapsulation to a derived key pair round
trips, for every key seed and every encapsulation seed. -/
structure CorrectKEM extends KEM where
  /-- Decapsulation inverts encapsulation for every derived key pair. -/
  correct : ∀ keySeed pk sk, keygen keySeed = some (pk, sk) →
    ∀ seed, toKEM.RoundTrips pk sk seed

/-- Bytewise XOR of two strings, truncated to the shorter. -/
def xorBytes (a b : Bytes) : Bytes :=
  List.zipWith (· ^^^ ·) a b

/-- The split-key PRF combiner of `kem/hybrid.go`, over an arbitrary keyed
function `prf key msg`. Each half's secret keys the PRF over a label, an
index byte and both ciphertexts, and the two outputs are XORed. In the Go
code `prf` is HMAC-SHA256 and `label` is `"pq-sphinx/hybrid/"` followed by
the scheme name. -/
def splitKey (prf : Bytes → Bytes → Bytes) (label : Bytes)
    (ss1 ss2 ct : Bytes) : Bytes :=
  xorBytes (prf ss1 (label ++ [1] ++ ct)) (prf ss2 (label ++ [2] ++ ct))

/-- The hybrid of two KEMs, as `kem.NewHybrid` builds it: keys, seeds and
ciphertexts are the first scheme's followed by the second's, and the secret
is `comb ss1 ss2 ct` for the joint ciphertext `ct`. The combiner is a
parameter, so everything proven of `hybrid` holds for any combiner, the
split-key PRF included. -/
def hybrid (A B : KEM) (comb : Bytes → Bytes → Bytes → Bytes) : KEM where
  PublicKey := A.PublicKey × B.PublicKey
  SecretKey := A.SecretKey × B.SecretKey
  ctSize := A.ctSize + B.ctSize
  keySeedSize := A.keySeedSize + B.keySeedSize
  encSeedSize := A.encSeedSize + B.encSeedSize
  keygen seed :=
    if seed.length ≠ A.keySeedSize + B.keySeedSize then none
    else
      match A.keygen (seed.take A.keySeedSize), B.keygen (seed.drop A.keySeedSize) with
      | some (pa, sa), some (pb, sb) => some ((pa, pb), (sa, sb))
      | _, _ => none
  encaps pk seed :=
    if seed.length ≠ A.encSeedSize + B.encSeedSize then none
    else
      match A.encaps pk.1 (seed.take A.encSeedSize),
          B.encaps pk.2 (seed.drop A.encSeedSize) with
      | some (c1, s1), some (c2, s2) => some (c1 ++ c2, comb s1 s2 (c1 ++ c2))
      | _, _ => none
  decaps sk ct :=
    if ct.length ≠ A.ctSize + B.ctSize then none
    else
      match A.decaps sk.1 (ct.take A.ctSize), B.decaps sk.2 (ct.drop A.ctSize) with
      | some s1, some s2 => some (comb s1 s2 ct)
      | _, _ => none
  encaps_ct := by
    intro pk seed ct ss h
    split at h
    · contradiction
    · split at h
      · rename_i c1 s1 c2 s2 h1 h2
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rw [← h.1, List.length_append, A.encaps_ct _ _ _ _ h1, B.encaps_ct _ _ _ _ h2]
      · contradiction

/-- What a successful hybrid encapsulation is made of: one successful
encapsulation per half, on that half's share of the seed. -/
theorem hybrid_encaps_eq {A B : KEM} {comb : Bytes → Bytes → Bytes → Bytes}
    {pk : (hybrid A B comb).PublicKey} {seed ct ss : Bytes}
    (h : (hybrid A B comb).encaps pk seed = some (ct, ss)) :
    ∃ c1 s1 c2 s2,
      A.encaps pk.1 (seed.take A.encSeedSize) = some (c1, s1) ∧
      B.encaps pk.2 (seed.drop A.encSeedSize) = some (c2, s2) ∧
      ct = c1 ++ c2 ∧ ss = comb s1 s2 (c1 ++ c2) := by
  simp only [hybrid] at h
  split at h
  · contradiction
  · split at h
    · rename_i c1 s1 c2 s2 h1 h2
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      exact ⟨c1, s1, c2, s2, h1, h2, h.1.symm, h.2.symm⟩
    · contradiction

/-- **Hybrid round trip.** If each half round trips on its share of the
encapsulation seed, the hybrid round trips on the whole seed, whatever the
combiner. -/
theorem hybrid_roundTrips {A B : KEM} (comb : Bytes → Bytes → Bytes → Bytes)
    {pa : A.PublicKey} {sa : A.SecretKey} {pb : B.PublicKey} {sb : B.SecretKey}
    {seed : Bytes}
    (hA : A.RoundTrips pa sa (seed.take A.encSeedSize))
    (hB : B.RoundTrips pb sb (seed.drop A.encSeedSize)) :
    (hybrid A B comb).RoundTrips (pa, pb) (sa, sb) seed := by
  intro ct ss h
  obtain ⟨c1, s1, c2, s2, h1, h2, hct, hss⟩ := hybrid_encaps_eq h
  have l1 := A.encaps_ct _ _ _ _ h1
  have l2 := B.encaps_ct _ _ _ _ h2
  have d1 := hA c1 s1 h1
  have d2 := hB c2 s2 h2
  subst hct hss
  simp only [hybrid]
  have hlen : (c1 ++ c2).length = A.ctSize + B.ctSize := by simp [l1, l2]
  simp only [hlen, ne_eq, not_true_eq_false, ↓reduceIte, List.take_left' l1,
    List.drop_left' l1, d1, d2]

/-- **The hybrid of two perfectly correct KEMs is perfectly correct**, for
any combiner. Since the result is again a `CorrectKEM`, it can be an argument
to `hybridCorrect` in turn, so a nested three-way hybrid is correct with no
further proof. -/
def hybridCorrect (A B : CorrectKEM) (comb : Bytes → Bytes → Bytes → Bytes) :
    CorrectKEM where
  toKEM := hybrid A.toKEM B.toKEM comb
  correct := by
    intro keySeed pk sk hk seed
    simp only [hybrid] at hk
    split at hk
    · contradiction
    · split at hk
      · rename_i pa sa pb sb ha hb
        simp only [Option.some.injEq] at hk
        obtain ⟨rfl, rfl⟩ := hk
        exact hybrid_roundTrips comb (A.correct _ _ _ ha _) (B.correct _ _ _ hb _)
      · contradiction

end PqSphinx
