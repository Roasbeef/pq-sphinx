import PqSphinxHybrid.Defs

/-!
# The KEM step for the first half

The hybrid's IND-CCA experiment is rewritten so that the oracle answers
ciphertexts whose first half is the challenge's from the challenge secret
(`hybExp_decaps_boolDist_le`, at the cost of the first KEM's correctness
error). In that form it is the first KEM's real experiment against the
explicit reduction `redB` (`gameB_true_evalDistEq`). The first KEM's
experiment with a uniform secret is `gameB ... false`, which `PrfHop` takes
over.
-/

open OracleSpec OracleComp ENNReal

set_option linter.unusedSectionVars false

namespace PqSphinxHybrid

variable {K₁ K₂ R PK₁ SK₁ C₁ PK₂ SK₂ C₂ : Type}
  [DecidableEq C₁] [DecidableEq C₂] [SampleableType K₁] [SampleableType R]
  (kem₁ : KEMScheme ProbComp K₁ PK₁ SK₁ C₁) (kem₂ : KEMScheme ProbComp K₂ PK₂ SK₂ C₂)
  (W : K₁ → K₂ → C₁ × C₂ → R)


/-- The post-challenge decapsulation oracle of the hybrid, with the first
KEM's decapsulation of the challenge's first half abstracted as `kd`. It
refuses the challenge, uses `kd` when the first half matches the challenge's,
and otherwise decapsulates as the hybrid does. -/
def postO (kd : ProbComp (Option K₁)) (sk₁ : SK₁) (sk₂ : SK₂) (cs c : C₁ × C₂) :
    ProbComp (Option R) :=
  if c = cs then pure none else do
    let k₁ ← if c.1 = cs.1 then kd else kem₁.decaps sk₁ c.1
    let k₂ ← kem₂.decaps sk₂ c.2
    pure (combine W c k₁ k₂)

/-- The hybrid's fixed-bit IND-CCA experiment written out, with `sel` choosing
how the oracle obtains the first secret on the challenge's first half. -/
def hybExp (sel : SK₁ → C₁ → K₁ → ProbComp (Option K₁))
    (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) : ProbComp Bool := do
  let ks₁ ← kem₁.keygen
  let ks₂ ← kem₂.keygen
  let st ← simulateQ (gameImpl ((hybrid kem₁ kem₂ W).decaps (ks₁.2, ks₂.2)))
    (advPre A (ks₁.1, ks₂.1))
  let ck₁ ← kem₁.encaps ks₁.1
  let ck₂ ← kem₂.encaps ks₂.1
  let u ← ($ᵗ R)
  simulateQ (gameImpl (postO kem₁ kem₂ W (sel ks₁.2 ck₁.1 ck₁.2) ks₁.2 ks₂.2 (ck₁.1, ck₂.1)))
    (advPost A st (ck₁.1, ck₂.1) (if b then W ck₁.2 ck₂.2 (ck₁.1, ck₂.1) else u))

/-- With `sel` the real decapsulation, `hybExp` is the hybrid's experiment. -/
theorem ccaExp_hybrid (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) :
    ccaExp (hybrid kem₁ kem₂ W) A b =
      hybExp kem₁ kem₂ W (fun sk c _ => kem₁.decaps sk c) A b := by
  have hpost : ∀ (sk₁ : SK₁) (sk₂ : SK₂) (cs : C₁ × C₂),
      (fun c => if c = cs then pure none else (hybrid kem₁ kem₂ W).decaps (sk₁, sk₂) c) =
        postO kem₁ kem₂ W (kem₁.decaps sk₁ cs.1) sk₁ sk₂ cs := by
    intro sk₁ sk₂ cs
    funext c
    unfold postO
    by_cases h : c = cs
    · simp [h]
    · by_cases h' : c.1 = cs.1
      · simp [h, h', hybrid]
      · simp [h, h', hybrid]
  unfold ccaExp hybExp
  simp only [hpost]
  simp only [hybrid, bind_assoc, pure_bind]

/-- The oracle of the first KEM's game, as the reduction queries it. -/
def decQuery (c₁ : C₁) : OracleComp (unifSpec + (C₁ →ₒ Option K₁)) (Option K₁) :=
  (unifSpec + (C₁ →ₒ Option K₁)).query (Sum.inr c₁)

/-- The oracle the reduction gives the adversary after the challenge: it
holds the candidate secret `k` and asks the first KEM's oracle only for first
halves other than the challenge's. -/
def postB (sk₂ : SK₂) (cs : C₁ × C₂) (k : K₁) (c : C₁ × C₂) :
    OracleComp (unifSpec + (C₁ →ₒ Option K₁)) (Option R) :=
  if c = cs then pure none else do
    let k₁ ← if c.1 = cs.1 then pure (some k) else decQuery c.1
    let k₂ ← (liftM (kem₂.decaps sk₂ c.2) : OracleComp (unifSpec + (C₁ →ₒ Option K₁)) _)
    pure (combine W c k₁ k₂)

/-- The reduction's first phase: generate the second key pair, run the
adversary, and answer its queries with the first KEM's oracle. -/
def redBPre (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (pk₁ : PK₁) :
    OracleComp (unifSpec + (C₁ →ₒ Option K₁)) (SK₂ × PK₂ × A.State) := do
  let ks₂ ← (liftM kem₂.keygen : OracleComp (unifSpec + (C₁ →ₒ Option K₁)) _)
  let st ← simulateQ (decImpl fun c => do
      let k₁ ← decQuery c.1
      let k₂ ← (liftM (kem₂.decaps ks₂.2 c.2) : OracleComp (unifSpec + (C₁ →ₒ Option K₁)) _)
      pure (combine W c k₁ k₂)) (advPre A (pk₁, ks₂.1))
  pure (ks₂.2, ks₂.1, st)

/-- The reduction's second phase: encapsulate to the second key, hand the
adversary the core function of the candidate secret (or a uniform string when
`β` is false), and run it with `postB`. -/
def redBPost (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary)
    (s : SK₂ × PK₂ × A.State) (c₁ : C₁) (k : K₁) :
    OracleComp (unifSpec + (C₁ →ₒ Option K₁)) Bool := do
  let ck₂ ← (liftM (kem₂.encaps s.2.1) : OracleComp (unifSpec + (C₁ →ₒ Option K₁)) _)
  if β then
    simulateQ (decImpl (postB kem₂ W s.1 (c₁, ck₂.1) k))
      (advPost A s.2.2 (c₁, ck₂.1) (W k ck₂.2 (c₁, ck₂.1)))
  else do
    let u ← (liftM ($ᵗ R) : OracleComp (unifSpec + (C₁ →ₒ Option K₁)) _)
    simulateQ (decImpl (postB kem₂ W s.1 (c₁, ck₂.1) k))
      (advPost A s.2.2 (c₁, ck₂.1) u)

/-- **The reduction to the first KEM.** An explicit IND-CCA adversary against
`kem₁` built from an adversary against the hybrid. `β` fixes which hybrid
experiment it simulates. -/
@[reducible] def redB (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) :
    kem₁.IND_CCA_Adversary where
  State := SK₂ × PK₂ × A.State
  preChallenge := redBPre kem₁ kem₂ W A
  postChallenge := redBPost kem₁ kem₂ W β A

/-- The first phase of `redB` is `redBPre`. -/
theorem advPre_redB (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (pk₁ : PK₁) :
    advPre (redB kem₁ kem₂ W β A) pk₁ = redBPre kem₁ kem₂ W A pk₁ := rfl

/-- The second phase of `redB` is `redBPost`. -/
theorem advPost_redB (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary)
    (s : SK₂ × PK₂ × A.State) (c₁ : C₁) (k : K₁) :
    advPost (redB kem₁ kem₂ W β A) s c₁ k = redBPost kem₁ kem₂ W β A s c₁ k := rfl

/-- The first KEM's experiment against `redB`, written out. -/
def gameB (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) :
    ProbComp Bool := do
  let ks₁ ← kem₁.keygen
  let ks₂ ← kem₂.keygen
  let st ← simulateQ (gameImpl ((hybrid kem₁ kem₂ W).decaps (ks₁.2, ks₂.2)))
    (advPre A (ks₁.1, ks₂.1))
  let ck₁ ← kem₁.encaps ks₁.1
  let r ← ($ᵗ K₁)
  let ck₂ ← kem₂.encaps ks₂.1
  if β then
    simulateQ (gameImpl (postO kem₁ kem₂ W (pure (some (if b then ck₁.2 else r)))
        ks₁.2 ks₂.2 (ck₁.1, ck₂.1)))
      (advPost A st (ck₁.1, ck₂.1) (W (if b then ck₁.2 else r) ck₂.2 (ck₁.1, ck₂.1)))
  else do
    let u ← ($ᵗ R)
    simulateQ (gameImpl (postO kem₁ kem₂ W (pure (some (if b then ck₁.2 else r)))
        ks₁.2 ks₂.2 (ck₁.1, ck₂.1)))
      (advPost A st (ck₁.1, ck₂.1) u)

/-- The first KEM's experiment against `redB` is `gameB`. -/
theorem ccaExp_redB (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) :
    ccaExp kem₁ (redB kem₁ kem₂ W β A) b = gameB kem₁ kem₂ W β A b := by
  have hq : ∀ (f : C₁ → ProbComp (Option K₁)) (c₁ : C₁),
      simulateQ (unifSpec.passthrough + (⟨f⟩ : QueryImpl (C₁ →ₒ Option K₁) ProbComp))
        (decQuery c₁) = f c₁ := by
    intro f c₁
    simp [decQuery]
  have hpost : ∀ (sk₁ : SK₁) (sk₂ : SK₂) (c₁ : C₁) (c₂ : C₂) (k : K₁),
      (fun c : C₁ × C₂ => simulateQ (unifSpec.passthrough +
          (⟨fun c' => if c' = c₁ then pure none else kem₁.decaps sk₁ c'⟩ :
            QueryImpl (C₁ →ₒ Option K₁) ProbComp)) (postB kem₂ W sk₂ (c₁, c₂) k c)) =
        postO kem₁ kem₂ W (pure (some k)) sk₁ sk₂ (c₁, c₂) := by
    intro sk₁ sk₂ c₁ c₂ k
    funext c
    unfold postB postO
    by_cases h : c = (c₁, c₂)
    · simp [h]
    · by_cases h' : c.1 = c₁
      · simp only [h, h', ite_true, ite_false, simulateQ_bind, simulateQ_pure,
          simulateQ_passthrough_add_liftM']
      · simp only [h, h', ite_false, simulateQ_bind, simulateQ_pure, hq,
          simulateQ_passthrough_add_liftM']
  unfold ccaExp gameB
  cases β
  all_goals
    simp only [advPre_redB, advPost_redB, redBPre, redBPost, gameImpl, simulateQ_bind, simulateQ_pure,
      simulateQ_passthrough_add_liftM', fuse', bind_assoc, pure_bind, hq, hpost,
      Bool.false_eq_true, ite_true, ite_false, hybrid]

/-- The hybrid experiment up to the first encapsulation. -/
def hybPrefix (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) :
    ProbComp ((PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₁ × K₁)) := do
  let ks₁ ← kem₁.keygen
  let ks₂ ← kem₂.keygen
  let st ← simulateQ (gameImpl ((hybrid kem₁ kem₂ W).decaps (ks₁.2, ks₂.2)))
    (advPre A (ks₁.1, ks₂.1))
  let ck₁ ← kem₁.encaps ks₁.1
  pure (ks₁, ks₂, st, ck₁)

/-- The hybrid experiment from the second encapsulation on. -/
def hybSuffix (sel : SK₁ → C₁ → K₁ → ProbComp (Option K₁))
    (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool)
    (x : (PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₁ × K₁)) : ProbComp Bool := do
  let ck₂ ← kem₂.encaps x.2.1.1
  let u ← ($ᵗ R)
  simulateQ (gameImpl (postO kem₁ kem₂ W (sel x.1.2 x.2.2.2.1 x.2.2.2.2) x.1.2 x.2.1.2
      (x.2.2.2.1, ck₂.1)))
    (advPost A x.2.2.1 (x.2.2.2.1, ck₂.1)
      (if b then W x.2.2.2.2 ck₂.2 (x.2.2.2.1, ck₂.1) else u))

/-- `hybExp` is its prefix followed by its suffix. -/
theorem hybExp_eq_prefix_bind (sel : SK₁ → C₁ → K₁ → ProbComp (Option K₁))
    (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) :
    hybExp kem₁ kem₂ W sel A b =
      hybPrefix kem₁ kem₂ W A >>= hybSuffix kem₁ kem₂ W sel A b := by
  simp only [hybExp, hybPrefix, hybSuffix, bind_assoc, pure_bind]

/-- **The correctness step.** If the first KEM's decapsulation is a function
`dec`, the hybrid experiment changes by at most the first KEM's correctness
error when the oracle answers ciphertexts whose first half is the challenge's
from the challenge secret, without decapsulating. The error is the
probability that VCV-io's correctness experiment for the first KEM fails. -/
theorem hybExp_decaps_boolDist_le [DecidableEq K₁] (dec : SK₁ → C₁ → Option K₁)
    (hdet : ∀ sk c, kem₁.decaps sk c = pure (dec sk c))
    (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) :
    𝒟[hybExp kem₁ kem₂ W (fun sk c _ => kem₁.decaps sk c) A b].boolDist
        𝒟[hybExp kem₁ kem₂ W (fun _ _ k => pure (some k)) A b] ≤
      Pr{let ok ← kem₁.correctnessExperiment}[ok = false] := by
  rw [hybExp_eq_prefix_bind, hybExp_eq_prefix_bind]
  refine boolDist_bind_le_of_disagree _ _ _
    (fun x => dec x.1.2 x.2.2.2.1 ≠ some x.2.2.2.2) (le_of_eq ?_) ?_
  · have h : (hybPrefix kem₁ kem₂ W A >>= fun x =>
          pure (decide (dec x.1.2 x.2.2.2.1 = some x.2.2.2.2))) =ᵈ
        kem₁.correctnessExperiment := by
      simp only [hybPrefix, KEMScheme.correctnessExperiment, hdet, bind_assoc, pure_bind]
      refine EvalDistEq.bind_right _ fun ks₁ => ?_
      have key : ∀ Z : ProbComp Bool, (kem₂.keygen >>= fun ks₂ => simulateQ
          (gameImpl ((hybrid kem₁ kem₂ W).decaps (ks₁.2, ks₂.2))) (advPre A (ks₁.1, ks₂.1)) >>=
            fun _ => Z) =ᵈ Z := fun Z => drop_left₂ _ _ .rfl
      convert key (kem₁.encaps ks₁.1 >>= fun x_2 =>
        pure (decide (dec ks₁.2 x_2.1 = some x_2.2))) using 1
    rw [← h.prEvent_eq]
    simp
  · intro x hx
    simp only [hybSuffix, hdet, not_not.mp hx]

/-- The first KEM's real experiment against `redB` is the hybrid experiment
with the oracle answering from the challenge secret. -/
theorem gameB_true_evalDistEq (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) :
    gameB kem₁ kem₂ W β A true =ᵈ hybExp kem₁ kem₂ W (fun _ _ k => pure (some k)) A β := by
  unfold gameB hybExp
  simp only [ite_true]
  refine EvalDistEq.bind_right _ fun ks₁ => ?_
  refine EvalDistEq.bind_right _ fun ks₂ => ?_
  refine EvalDistEq.bind_right _ fun st => ?_
  refine EvalDistEq.bind_right _ fun ck₁ => ?_
  refine drop_left _ ?_
  refine EvalDistEq.bind_right _ fun ck₂ => ?_
  cases β
  · simp only [Bool.false_eq_true, ite_false]
    exact .rfl
  · simp only [ite_true]
    exact (drop_left ($ᵗ R) .rfl).symm

end PqSphinxHybrid
