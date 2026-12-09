import PqSphinxHybrid.Handlers
import VCVio.EvalDist.Monad.Disagreement.Measure

/-!
# The hybrid KEM and the fixed-branch IND-CCA experiment

`hybrid kem₁ kem₂ W` is the parallel combination of two KEMs with core
function `W`, the shape of `kem/hybrid.go`: key pairs and ciphertexts are
pairs, and the secret is `W k₁ k₂ (c₁, c₂)`. `splitKey` is the core function
the Go code uses, the XOR of two keyed functions each applied to an encoding
of both ciphertexts.

The KEM, its IND-CCA game and its advantage are VCV-io's own
(`KEMScheme`, `KEMScheme.IND_CCA_Game`, `KEMScheme.IND_CCA_Advantage`).
`ccaExp` is that game with the hidden bit fixed, and
`advantage_eq_boolDist` says the advantage is the distance between the two
fixed-bit experiments.
-/

open OracleSpec OracleComp ENNReal

set_option linter.unusedSectionVars false

namespace PqSphinxHybrid

variable {K₁ K₂ R PK₁ SK₁ C₁ PK₂ SK₂ C₂ D : Type}

/-- The secret a decapsulation returns from the two halves' results: the core
function of both secrets if both halves succeed, and a rejection if either
rejects. -/
def combine (W : K₁ → K₂ → C₁ × C₂ → R) (c : C₁ × C₂) :
    Option K₁ → Option K₂ → Option R
  | some k₁, some k₂ => some (W k₁ k₂ c)
  | _, _ => none

/-- The hybrid of two KEMs with core function `W`. -/
def hybrid (kem₁ : KEMScheme ProbComp K₁ PK₁ SK₁ C₁) (kem₂ : KEMScheme ProbComp K₂ PK₂ SK₂ C₂)
    (W : K₁ → K₂ → C₁ × C₂ → R) :
    KEMScheme ProbComp R (PK₁ × PK₂) (SK₁ × SK₂) (C₁ × C₂) where
  keygen := do
    let ks₁ ← kem₁.keygen
    let ks₂ ← kem₂.keygen
    return ((ks₁.1, ks₂.1), (ks₁.2, ks₂.2))
  encaps pk := do
    let ck₁ ← kem₁.encaps pk.1
    let ck₂ ← kem₂.encaps pk.2
    return ((ck₁.1, ck₂.1), W ck₁.2 ck₂.2 (ck₁.1, ck₂.1))
  decaps sk c := do
    let k₁ ← kem₁.decaps sk.1 c.1
    let k₂ ← kem₂.decaps sk.2 c.2
    return combine W c k₁ k₂

/-- The split-key core function of `kem/hybrid.go`: each half's secret keys a
function over an encoding of both ciphertexts, and the two outputs are
combined with `op`. In the Go code `F₁` and `F₂` are both HMAC-SHA256, `in₁ c`
is `label ++ [1] ++ c₁ ++ c₂`, `in₂ c` is `label ++ [2] ++ c₁ ++ c₂`, and `op`
is bytewise XOR. -/
def splitKey (F₁ : K₁ → D → R) (F₂ : K₂ → D → R) (in₁ in₂ : C₁ × C₂ → D) (op : R → R → R) :
    K₁ → K₂ → C₁ × C₂ → R :=
  fun k₁ k₂ c => op (F₁ k₁ (in₁ c)) (F₂ k₂ (in₂ c))

section sampling

variable {α β γ : Type}

/-- A draw nobody reads can be dropped. -/
theorem drop_left (mx : ProbComp α) {my mz : ProbComp β} (h : my =ᵈ mz) :
    (mx >>= fun _ => my) =ᵈ mz :=
  (OracleComp.EvalDistEq.bind_const mx my).trans h

/-- An independent draw can be moved past the next one. -/
theorem hop (mx : ProbComp α) (my : ProbComp β) (f : α → β → ProbComp γ)
    (g : β → ProbComp γ) (h : ∀ b, (mx >>= fun a => f a b) =ᵈ g b) :
    (mx >>= fun a => my >>= fun b => f a b) =ᵈ my >>= g :=
  (OracleComp.EvalDistEq.bind_bind_swap mx my f).trans (EvalDistEq.bind_right my h)

/-- Two draws nobody reads, the second depending on the first, can be
dropped. -/
theorem drop_left₂ (mx : ProbComp α) (my : α → ProbComp γ) {mz mw : ProbComp β}
    (h : mz =ᵈ mw) : (mx >>= fun a => my a >>= fun _ => mz) =ᵈ mw :=
  (EvalDistEq.bind_right mx fun a => drop_left (my a) .rfl).trans (drop_left mx h)

open MeasureTheory in
/-- **Identical until bad.** Two experiments that share a first stage and
continue identically unless the first stage's output is bad are within the
probability of a bad output of one another. -/
theorem boolDist_bind_le_of_disagree (mx : ProbComp α) (f g : α → ProbComp Bool)
    (bad : α → Prop) {ε : ℝ≥0∞} (hbad : Pr{let x ← mx}[bad x] ≤ ε)
    (h : ∀ x, ¬ bad x → f x = g x) :
    𝒟[mx >>= f].boolDist 𝒟[mx >>= g] ≤ ε := by
  refine Measure.boolDist_le_of_apply_le _ _ fun b => ?_
  rw [← prEvent_eq_evalDist_singleton, ← prEvent_eq_evalDist_singleton]
  have := prEvent_bind_le_add_of_disagree (mx := mx) (my := f) (oc := g)
    (q := fun y => y = b) (D := bad) (ε₂ := 0) hbad
    (fun x _ hx => by rw [h x hx, add_zero])
  simpa using this

end sampling

section experiment

variable {K PK SK C : Type} [DecidableEq C] [SampleableType K]

/-- The adversary's first phase, typed over the sum of the sampling oracle
and the decapsulation oracle. `KEMScheme.IND_CCA_oracleSpec` is a definition
that unfolds to that sum, and rewriting needs the sum itself in the type. -/
def advPre {kem : KEMScheme ProbComp K PK SK C} (A : kem.IND_CCA_Adversary) (pk : PK) :
    OracleComp (unifSpec + (C →ₒ Option K)) A.State :=
  A.preChallenge pk

/-- The adversary's second phase, typed as `advPre` is. -/
def advPost {kem : KEMScheme ProbComp K PK SK C} (A : kem.IND_CCA_Adversary)
    (st : A.State) (c : C) (k : K) : OracleComp (unifSpec + (C →ₒ Option K)) Bool :=
  A.postChallenge st c k

/-- VCV-io's IND-CCA game for a KEM with the hidden bit fixed to `b`: the
adversary receives the encapsulated secret if `b` is true and a uniform one
otherwise, and returns its guess. The decapsulation oracle refuses the
challenge ciphertext after the challenge. -/
def ccaExp (kem : KEMScheme ProbComp K PK SK C) (A : kem.IND_CCA_Adversary) (b : Bool) :
    ProbComp Bool := do
  let ks ← kem.keygen
  let st ← simulateQ (gameImpl (kem.decaps ks.2)) (advPre A ks.1)
  let ck ← kem.encaps ks.1
  let kRand ← ($ᵗ K)
  simulateQ (gameImpl fun c => if c = ck.1 then pure none else kem.decaps ks.2 c)
    (advPost A st ck.1 (if b then ck.2 else kRand))

/-- The IND-CCA advantage of VCV-io is the distance between the two
fixed-bit experiments. -/
theorem advantage_eq_boolDist (kem : KEMScheme ProbComp K PK SK C)
    (A : kem.IND_CCA_Adversary) :
    kem.IND_CCA_Advantage ProbCompRuntime.probComp A =
      𝒟[ccaExp kem A true].boolDist 𝒟[ccaExp kem A false] := by
  rw [KEMScheme.IND_CCA_Advantage, ProbCompRuntime.probComp_evalDist,
    ← evalDist_boolBias_bind_uniformBool]
  congr 1
  refine EvalDistEq.evalDist_eq ?_
  unfold KEMScheme.IND_CCA_Game
  refine (EvalDistEq.bind_right _ fun ks =>
    OracleComp.EvalDistEq.bind_bind_swap _ ($ᵗ Bool) _).trans ?_
  refine (OracleComp.EvalDistEq.bind_bind_swap _ ($ᵗ Bool) _).trans ?_
  refine EvalDistEq.bind_right _ fun b => ?_
  cases b
  all_goals
    simp only [ccaExp, advPre, advPost, bind_assoc, Bool.false_eq_true, ite_true, ite_false]
    exact EvalDistEq.refl _

end experiment

end PqSphinxHybrid
