import PqSphinxHybrid.PrfHop

/-!
# The same argument with the second half as the secure one

This file mirrors `KemHop.lean` and `PrfHop.lean` with the roles of the two
KEMs exchanged. The hybrid itself is not symmetric: it generates, encapsulates
and decapsulates first half first. So the mirrored games differ from the
originals in the order of two independent draws, and two steps that were
equalities of programs on the left are equalities of distributions here.
-/

open OracleSpec OracleComp ENNReal PRFScheme

set_option linter.unusedSectionVars false

namespace PqSphinxHybrid

variable {K₁ K₂ R PK₁ SK₁ C₁ PK₂ SK₂ C₂ D : Type}
  [DecidableEq C₁] [DecidableEq C₂] [SampleableType K₂] [SampleableType R]
  (kem₁ : KEMScheme ProbComp K₁ PK₁ SK₁ C₁) (kem₂ : KEMScheme ProbComp K₂ PK₂ SK₂ C₂)

section kem

variable (W : K₁ → K₂ → C₁ × C₂ → R)

/-- The hybrid's decapsulation oracle after the challenge `cs`, with the
second half's result on the challenge's second ciphertext replaced by `kd`. -/
def postOR (kd : ProbComp (Option K₂)) (sk₁ : SK₁) (sk₂ : SK₂) (cs c : C₁ × C₂) :
    ProbComp (Option R) :=
  if c = cs then pure none else do
    let k₁ ← kem₁.decaps sk₁ c.1
    let k₂ ← if c.2 = cs.2 then kd else kem₂.decaps sk₂ c.2
    pure (combine W c k₁ k₂)

/-- The hybrid experiment with the second encapsulation drawn before the
first, and with the oracle's answer on the challenge's second ciphertext
chosen by `sel`. -/
def hybExpR (sel : SK₂ → C₂ → K₂ → ProbComp (Option K₂))
    (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) : ProbComp Bool := do
  let ks₁ ← kem₁.keygen
  let ks₂ ← kem₂.keygen
  let st ← simulateQ (gameImpl ((hybrid kem₁ kem₂ W).decaps (ks₁.2, ks₂.2)))
    (advPre A (ks₁.1, ks₂.1))
  let ck₂ ← kem₂.encaps ks₂.1
  let ck₁ ← kem₁.encaps ks₁.1
  let u ← ($ᵗ R)
  simulateQ (gameImpl (postOR kem₁ kem₂ W (sel ks₂.2 ck₂.1 ck₂.2) ks₁.2 ks₂.2 (ck₁.1, ck₂.1)))
    (advPost A st (ck₁.1, ck₂.1) (if b then W ck₁.2 ck₂.2 (ck₁.1, ck₂.1) else u))

/-- The fixed-bit experiment of the hybrid is `hybExpR` with honest
decapsulation, up to the order of the two encapsulations. -/
theorem ccaExp_hybrid_evalDistEq_hybExpR (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary)
    (b : Bool) :
    ccaExp (hybrid kem₁ kem₂ W) A b =ᵈ
      hybExpR kem₁ kem₂ W (fun sk c _ => kem₂.decaps sk c) A b := by
  have hpost : ∀ (sk₁ : SK₁) (sk₂ : SK₂) (cs : C₁ × C₂),
      (fun c => if c = cs then pure none else (hybrid kem₁ kem₂ W).decaps (sk₁, sk₂) c) =
        postOR kem₁ kem₂ W (kem₂.decaps sk₂ cs.2) sk₁ sk₂ cs := by
    intro sk₁ sk₂ cs
    funext c
    unfold postOR
    by_cases h : c = cs
    · simp [h]
    · by_cases h' : c.2 = cs.2
      · simp [h, h', hybrid]
      · simp [h, h', hybrid]
  unfold ccaExp hybExpR
  simp only [hpost]
  simp only [hybrid, bind_assoc, pure_bind]
  refine EvalDistEq.bind_right _ fun ks₁ => ?_
  refine EvalDistEq.bind_right _ fun ks₂ => ?_
  refine EvalDistEq.bind_right _ fun st => ?_
  exact OracleComp.EvalDistEq.bind_bind_swap _ _ _

/-- The decapsulation oracle the reduction to the second KEM gives the
adversary after the challenge. -/
def postBR (sk₁ : SK₁) (cs : C₁ × C₂) (k : K₂) (c : C₁ × C₂) :
    OracleComp (unifSpec + (C₂ →ₒ Option K₂)) (Option R) :=
  if c = cs then pure none else do
    let k₁ ← (liftM (kem₁.decaps sk₁ c.1) : OracleComp (unifSpec + (C₂ →ₒ Option K₂)) _)
    let k₂ ← if c.2 = cs.2 then pure (some k) else decQuery c.2
    pure (combine W c k₁ k₂)

/-- First phase of the reduction to the second KEM. -/
def redBRPre (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (pk₂ : PK₂) :
    OracleComp (unifSpec + (C₂ →ₒ Option K₂)) (SK₁ × PK₁ × A.State) := do
  let ks₁ ← (liftM kem₁.keygen : OracleComp (unifSpec + (C₂ →ₒ Option K₂)) _)
  let st ← simulateQ (decImpl fun c => do
      let k₁ ← (liftM (kem₁.decaps ks₁.2 c.1) : OracleComp (unifSpec + (C₂ →ₒ Option K₂)) _)
      let k₂ ← decQuery c.2
      pure (combine W c k₁ k₂)) (advPre A (ks₁.1, pk₂))
  pure (ks₁.2, ks₁.1, st)

/-- Second phase of the reduction to the second KEM. -/
def redBRPost (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary)
    (s : SK₁ × PK₁ × A.State) (c₂ : C₂) (k : K₂) :
    OracleComp (unifSpec + (C₂ →ₒ Option K₂)) Bool := do
  let ck₁ ← (liftM (kem₁.encaps s.2.1) : OracleComp (unifSpec + (C₂ →ₒ Option K₂)) _)
  if β then
    simulateQ (decImpl (postBR kem₁ W s.1 (ck₁.1, c₂) k))
      (advPost A s.2.2 (ck₁.1, c₂) (W ck₁.2 k (ck₁.1, c₂)))
  else do
    let u ← (liftM ($ᵗ R) : OracleComp (unifSpec + (C₂ →ₒ Option K₂)) _)
    simulateQ (decImpl (postBR kem₁ W s.1 (ck₁.1, c₂) k))
      (advPost A s.2.2 (ck₁.1, c₂) u)

/-- **The reduction to the second KEM.** It is `redB` with the halves
exchanged. -/
@[reducible] def redBR (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) :
    kem₂.IND_CCA_Adversary where
  State := SK₁ × PK₁ × A.State
  preChallenge := redBRPre kem₁ kem₂ W A
  postChallenge := redBRPost kem₁ kem₂ W β A

/-- The first phase of `redBR` is `redBRPre`. -/
theorem advPre_redBR (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (pk₂ : PK₂) :
    advPre (redBR kem₁ kem₂ W β A) pk₂ = redBRPre kem₁ kem₂ W A pk₂ := rfl

/-- The second phase of `redBR` is `redBRPost`. -/
theorem advPost_redBR (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary)
    (s : SK₁ × PK₁ × A.State) (c₂ : C₂) (k : K₂) :
    advPost (redBR kem₁ kem₂ W β A) s c₂ k = redBRPost kem₁ kem₂ W β A s c₂ k := rfl

/-- The second KEM's experiment against `redBR`, with the first key pair
drawn first as the hybrid draws it. -/
def gameBR (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) :
    ProbComp Bool := do
  let ks₁ ← kem₁.keygen
  let ks₂ ← kem₂.keygen
  let st ← simulateQ (gameImpl ((hybrid kem₁ kem₂ W).decaps (ks₁.2, ks₂.2)))
    (advPre A (ks₁.1, ks₂.1))
  let ck₂ ← kem₂.encaps ks₂.1
  let r ← ($ᵗ K₂)
  let ck₁ ← kem₁.encaps ks₁.1
  if β then
    simulateQ (gameImpl (postOR kem₁ kem₂ W (pure (some (if b then ck₂.2 else r)))
        ks₁.2 ks₂.2 (ck₁.1, ck₂.1)))
      (advPost A st (ck₁.1, ck₂.1) (W ck₁.2 (if b then ck₂.2 else r) (ck₁.1, ck₂.1)))
  else do
    let u ← ($ᵗ R)
    simulateQ (gameImpl (postOR kem₁ kem₂ W (pure (some (if b then ck₂.2 else r)))
        ks₁.2 ks₂.2 (ck₁.1, ck₂.1)))
      (advPost A st (ck₁.1, ck₂.1) u)

/-- The second KEM's experiment against `redBR` is `gameBR`, up to the order
of the two key generations. -/
theorem ccaExp_redBR_evalDistEq (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary)
    (b : Bool) :
    ccaExp kem₂ (redBR kem₁ kem₂ W β A) b =ᵈ gameBR kem₁ kem₂ W β A b := by
  have hq : ∀ (f : C₂ → ProbComp (Option K₂)) (c₂ : C₂),
      simulateQ (unifSpec.passthrough + (⟨f⟩ : QueryImpl (C₂ →ₒ Option K₂) ProbComp))
        (decQuery c₂) = f c₂ := by
    intro f c₂
    simp [decQuery]
  have hpost : ∀ (sk₁ : SK₁) (sk₂ : SK₂) (c₁ : C₁) (c₂ : C₂) (k : K₂),
      (fun c : C₁ × C₂ => simulateQ (unifSpec.passthrough +
          (⟨fun c' => if c' = c₂ then pure none else kem₂.decaps sk₂ c'⟩ :
            QueryImpl (C₂ →ₒ Option K₂) ProbComp)) (postBR kem₁ W sk₁ (c₁, c₂) k c)) =
        postOR kem₁ kem₂ W (pure (some k)) sk₁ sk₂ (c₁, c₂) := by
    intro sk₁ sk₂ c₁ c₂ k
    funext c
    unfold postBR postOR
    by_cases h : c = (c₁, c₂)
    · simp [h]
    · by_cases h' : c.2 = c₂
      · simp only [h, h', ite_true, ite_false, simulateQ_bind, simulateQ_pure,
          simulateQ_passthrough_add_liftM']
      · simp only [h, h', ite_false, simulateQ_bind, simulateQ_pure, hq,
          simulateQ_passthrough_add_liftM']
  unfold ccaExp gameBR
  simp only [advPre_redBR, advPost_redBR]
  cases β
  all_goals
    simp only [redBRPre, redBRPost, gameImpl, simulateQ_bind,
      simulateQ_pure, simulateQ_passthrough_add_liftM', fuse', bind_assoc, pure_bind, hq,
      hpost, Bool.false_eq_true, ite_true, ite_false, hybrid]
    exact OracleComp.EvalDistEq.bind_bind_swap _ _ _

/-- `hybExpR` up to the second half's encapsulation. -/
def hybPrefixR (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) :
    ProbComp ((PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₂ × K₂)) := do
  let ks₁ ← kem₁.keygen
  let ks₂ ← kem₂.keygen
  let st ← simulateQ (gameImpl ((hybrid kem₁ kem₂ W).decaps (ks₁.2, ks₂.2)))
    (advPre A (ks₁.1, ks₂.1))
  let ck₂ ← kem₂.encaps ks₂.1
  pure (ks₁, ks₂, st, ck₂)

/-- `hybExpR` from the first half's encapsulation on. -/
def hybSuffixR (sel : SK₂ → C₂ → K₂ → ProbComp (Option K₂))
    (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool)
    (x : (PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₂ × K₂)) : ProbComp Bool := do
  let ck₁ ← kem₁.encaps x.1.1
  let u ← ($ᵗ R)
  simulateQ (gameImpl (postOR kem₁ kem₂ W (sel x.2.1.2 x.2.2.2.1 x.2.2.2.2) x.1.2 x.2.1.2
      (ck₁.1, x.2.2.2.1)))
    (advPost A x.2.2.1 (ck₁.1, x.2.2.2.1)
      (if b then W ck₁.2 x.2.2.2.2 (ck₁.1, x.2.2.2.1) else u))

/-- `hybExpR` is its prefix followed by its suffix. -/
theorem hybExpR_eq_prefix_bind (sel : SK₂ → C₂ → K₂ → ProbComp (Option K₂))
    (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) :
    hybExpR kem₁ kem₂ W sel A b =
      hybPrefixR kem₁ kem₂ W A >>= hybSuffixR kem₁ kem₂ W sel A b := by
  simp only [hybExpR, hybPrefixR, hybSuffixR, bind_assoc, pure_bind]

/-- **The correctness step for the second half.** It costs the second KEM's
correctness error. -/
theorem hybExpR_decaps_boolDist_le [DecidableEq K₂] (dec : SK₂ → C₂ → Option K₂)
    (hdet : ∀ sk c, kem₂.decaps sk c = pure (dec sk c))
    (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) (b : Bool) :
    𝒟[hybExpR kem₁ kem₂ W (fun sk c _ => kem₂.decaps sk c) A b].boolDist
        𝒟[hybExpR kem₁ kem₂ W (fun _ _ k => pure (some k)) A b] ≤
      Pr{let ok ← kem₂.correctnessExperiment}[ok = false] := by
  rw [hybExpR_eq_prefix_bind, hybExpR_eq_prefix_bind]
  refine boolDist_bind_le_of_disagree _ _ _
    (fun x => dec x.2.1.2 x.2.2.2.1 ≠ some x.2.2.2.2) (le_of_eq ?_) ?_
  · have h : (hybPrefixR kem₁ kem₂ W A >>= fun x =>
          pure (decide (dec x.2.1.2 x.2.2.2.1 = some x.2.2.2.2))) =ᵈ
        kem₂.correctnessExperiment := by
      simp only [hybPrefixR, KEMScheme.correctnessExperiment, hdet, bind_assoc, pure_bind]
      refine hop _ _ _ _ fun ks₂ => ?_
      have key : ∀ Z : ProbComp Bool, (kem₁.keygen >>= fun ks₁ => simulateQ
          (gameImpl ((hybrid kem₁ kem₂ W).decaps (ks₁.2, ks₂.2))) (advPre A (ks₁.1, ks₂.1)) >>=
            fun _ => Z) =ᵈ Z := fun Z => drop_left₂ _ _ .rfl
      convert key (kem₂.encaps ks₂.1 >>= fun x_2 =>
        pure (decide (dec ks₂.2 x_2.1 = some x_2.2))) using 1
    rw [← h.prEvent_eq]
    simp
  · intro x hx
    simp only [hybSuffixR, hdet, not_not.mp hx]

/-- The second KEM's real experiment against `redBR` is the hybrid experiment
with the oracle answering from the challenge secret. -/
theorem gameBR_true_evalDistEq (β : Bool) (A : (hybrid kem₁ kem₂ W).IND_CCA_Adversary) :
    gameBR kem₁ kem₂ W β A true =ᵈ hybExpR kem₁ kem₂ W (fun _ _ k => pure (some k)) A β := by
  unfold gameBR hybExpR
  simp only [ite_true]
  refine EvalDistEq.bind_right _ fun ks₁ => ?_
  refine EvalDistEq.bind_right _ fun ks₂ => ?_
  refine EvalDistEq.bind_right _ fun st => ?_
  refine EvalDistEq.bind_right _ fun ck₂ => ?_
  refine drop_left _ ?_
  refine EvalDistEq.bind_right _ fun ck₁ => ?_
  cases β
  · simp only [Bool.false_eq_true, ite_false]
    exact .rfl
  · exact (drop_left ($ᵗ R) .rfl).symm

end kem

section prf

variable [DecidableEq D]
  (g : K₁ → C₁ × C₂ → R) (F : K₂ → D → R) (inp : C₁ × C₂ → D) (op : R → R → R)

/-- A core function whose dependence on the second secret is through a keyed
function `F` of an encoding `inp` of the two ciphertexts, combined by `op`
with an arbitrary function `g` of the first secret and the ciphertexts. -/
def coreRight : K₁ → K₂ → C₁ × C₂ → R :=
  fun k₁ k₂ c => op (g k₁ c) (F k₂ (inp c))

/-- The decapsulation oracle the PRF distinguisher gives the adversary after
the challenge, with the function oracle in place of `F` under the second
secret on ciphertexts whose second half is the challenge's. -/
def postDR (sk₁ : SK₁) (sk₂ : SK₂) (cs c : C₁ × C₂) :
    OracleComp (unifSpec + (D →ₒ R)) (Option R) :=
  if c = cs then pure none
  else if c.2 = cs.2 then do
    let k₁ ← (liftM (kem₁.decaps sk₁ c.1) : OracleComp (unifSpec + (D →ₒ R)) _)
    let y ← fq (inp c)
    pure (k₁.map fun k => op (g k c) y)
  else (liftM ((hybrid kem₁ kem₂ (coreRight g F inp op)).decaps (sk₁, sk₂) c) :
    OracleComp (unifSpec + (D →ₒ R)) _)

/-- Everything the distinguisher does before it touches the function oracle. -/
def prefixDR (A : (hybrid kem₁ kem₂ (coreRight g F inp op)).IND_CCA_Adversary) :
    ProbComp ((PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₁ × K₁) × (C₂ × K₂)) := do
  let ks₁ ← kem₁.keygen
  let ks₂ ← kem₂.keygen
  let st ← simulateQ (gameImpl ((hybrid kem₁ kem₂ (coreRight g F inp op)).decaps (ks₁.2, ks₂.2)))
    (advPre A (ks₁.1, ks₂.1))
  let ck₂ ← kem₂.encaps ks₂.1
  let ck₁ ← kem₁.encaps ks₁.1
  pure (ks₁, ks₂, st, ck₁, ck₂)

/-- The adversary's second phase as the distinguisher runs it. -/
def bodyDR (A : (hybrid kem₁ kem₂ (coreRight g F inp op)).IND_CCA_Adversary)
    (x : (PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₁ × K₁) × (C₂ × K₂)) (kStar : R) :
    OracleComp (unifSpec + (D →ₒ R)) Bool :=
  simulateQ (decImpl (postDR kem₁ kem₂ g F inp op x.1.2 x.2.1.2 (x.2.2.2.1.1, x.2.2.2.2.1)))
    (advPost A x.2.2.1 (x.2.2.2.1.1, x.2.2.2.2.1) kStar)

/-- **The PRF distinguisher for the second half.** It is `advD` with the
halves exchanged. -/
def advDR (β : Bool) (A : (hybrid kem₁ kem₂ (coreRight g F inp op)).IND_CCA_Adversary) :
    OracleComp (unifSpec + (D →ₒ R)) Bool := do
  let x ← (liftM (prefixDR kem₁ kem₂ g F inp op A) : OracleComp (unifSpec + (D →ₒ R)) _)
  let y ← fq (inp (x.2.2.2.1.1, x.2.2.2.2.1))
  if β then
    bodyDR kem₁ kem₂ g F inp op A x (op (g x.2.2.2.1.2 (x.2.2.2.1.1, x.2.2.2.2.1)) y)
  else do
    let u ← (liftM ($ᵗ R) : OracleComp (unifSpec + (D →ₒ R)) _)
    bodyDR kem₁ kem₂ g F inp op A x u

/-- The real PRF experiment against `advDR` is the second KEM's experiment
against `redBR` with a uniform secret. -/
theorem realR_evalDistEq (prf : PRFScheme K₂ D R) (hkey : prf.UniformKey) (β : Bool)
    (A : (hybrid kem₁ kem₂ (coreRight g prf.eval inp op)).IND_CCA_Adversary) :
    prf.prfRealExperiment (advDR kem₁ kem₂ g prf.eval inp op β A) =ᵈ
      gameBR kem₁ kem₂ (coreRight g prf.eval inp op) β A false := by
  have hfq : ∀ (r : K₂) (d : D),
      simulateQ (unifSpec.passthrough +
        (⟨fun d => pure (prf.eval r d)⟩ : QueryImpl (D →ₒ R) ProbComp)) (fq d) =
        pure (prf.eval r d) := by
    intro r d
    simp [fq]
  have hpost : ∀ (r : K₂) (sk₁ : SK₁) (sk₂ : SK₂) (c₁ : C₁) (c₂ : C₂),
      (fun c : C₁ × C₂ => simulateQ (unifSpec.passthrough +
          (⟨fun d => pure (prf.eval r d)⟩ : QueryImpl (D →ₒ R) ProbComp))
          (postDR kem₁ kem₂ g prf.eval inp op sk₁ sk₂ (c₁, c₂) c)) =
        postOR kem₁ kem₂ (coreRight g prf.eval inp op) (pure (some r)) sk₁ sk₂ (c₁, c₂) := by
    intro r sk₁ sk₂ c₁ c₂
    funext c
    unfold postDR postOR
    by_cases h : c = (c₁, c₂)
    · simp [h]
    · by_cases h' : c.2 = c₂
      · simp only [h, h', ite_true, ite_false, simulateQ_bind, simulateQ_pure, hfq,
          simulateQ_passthrough_add_liftM', pure_bind]
        refine bind_congr fun k₁ => ?_
        cases k₁ <;> rfl
      · simp only [h, h', ite_false, simulateQ_passthrough_add_liftM', hybrid]
  unfold PRFScheme.prfRealExperiment gameBR advDR prefixDR bodyDR
  rw [hkey]
  cases β
  all_goals
    simp only [PRFScheme.prfRealQueryImpl, simulateQ_bind,
      simulateQ_passthrough_add_liftM', fuse', bind_assoc, pure_bind, hfq, hpost,
      Bool.false_eq_true, ite_true, ite_false]
  all_goals
    refine hop _ _ _ _ fun ks₁ => ?_
    refine hop _ _ _ _ fun ks₂ => ?_
    refine hop _ _ _ _ fun st => ?_
    refine hop _ _ _ _ fun ck₂ => ?_
    exact .rfl

/-- The ideal experiment both distinguishers for the second half reduce to. -/
def gameIdealR (A : (hybrid kem₁ kem₂ (coreRight g F inp op)).IND_CCA_Adversary) :
    ProbComp Bool := do
  let x ← prefixDR kem₁ kem₂ g F inp op A
  let u ← ($ᵗ R)
  (simulateQ (prfIdealQueryImpl (D := D) (R := R)) (bodyDR kem₁ kem₂ g F inp op A x u)).run' ∅

/-- After the challenge the distinguisher never queries the function at the
input of the challenge ciphertext. -/
theorem allQueriesSatisfy_bodyDR (hinj : Function.Injective inp)
    (A : (hybrid kem₁ kem₂ (coreRight g F inp op)).IND_CCA_Adversary)
    (x : (PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₁ × K₁) × (C₂ × K₂)) (kStar : R) :
    AllQueriesSatisfy (bodyDR kem₁ kem₂ g F inp op A x kStar)
      (Sum.elim (fun _ => True) (· ≠ inp (x.2.2.2.1.1, x.2.2.2.2.1))) := by
  unfold bodyDR
  refine AllQueriesSatisfy.simulateQ
    (allQueriesSatisfy_of_forall (P := fun _ => True) (fun _ => trivial) _) fun t _ => ?_
  rcases t with n | c
  · simp only [decImpl, QueryImpl.passthrough_add, QueryImpl.add_apply_inl,
      QueryImpl.liftTarget_apply, QueryImpl.id'_apply]
    exact allQueriesSatisfy_liftM _ _
  · change AllQueriesSatisfy (postDR kem₁ kem₂ g F inp op x.1.2 x.2.1.2
      (x.2.2.2.1.1, x.2.2.2.2.1) c) _
    unfold postDR
    split_ifs with h h'
    · exact allQueriesSatisfy_pure _ _
    · refine allQueriesSatisfy_bind (allQueriesSatisfy_liftM _ _) fun k₁ =>
        allQueriesSatisfy_bind ?_ fun y => allQueriesSatisfy_pure _ _
      exact (allQueriesSatisfy_query_iff _ _).2 fun hc => h (hinj hc)
    · exact allQueriesSatisfy_liftM _ _

/-- The ideal experiment for the second half does not depend on the branch. -/
theorem idealR_evalDistEq (hinj : Function.Injective inp)
    (hop : ∀ m : R, Function.Bijective fun y => op m y) (β : Bool)
    (A : (hybrid kem₁ kem₂ (coreRight g F inp op)).IND_CCA_Adversary) :
    prfIdealExperiment (advDR kem₁ kem₂ g F inp op β A) =ᵈ
      gameIdealR kem₁ kem₂ g F inp op A := by
  unfold prfIdealExperiment advDR gameIdealR
  rw [ideal_liftM_bind]
  refine EvalDistEq.bind_right _ fun x => ?_
  rw [ideal_fq_bind]
  have hf : ∀ (y u : R),
      (simulateQ (prfIdealQueryImpl (D := D) (R := R))
        (bodyDR kem₁ kem₂ g F inp op A x u)).run'
          ((∅ : (D →ₒ R).QueryCache).cacheQuery (inp (x.2.2.2.1.1, x.2.2.2.2.1)) y) =
      (simulateQ (prfIdealQueryImpl (D := D) (R := R))
        (bodyDR kem₁ kem₂ g F inp op A x u)).run' ∅ :=
    fun y u => ideal_frame _ y _ (allQueriesSatisfy_bodyDR kem₁ kem₂ g F inp op hinj A x u)
  cases β
  · simp only [Bool.false_eq_true, ite_false, ideal_liftM_bind, hf]
    exact drop_left _ .rfl
  · simp only [ite_true, hf]
    refine EvalDistEq.trans ?_ ((SampleableType.map_uniformSample_evalDistEq_of_bijective
      (hop (g x.2.2.2.1.2 (x.2.2.2.1.1, x.2.2.2.2.1)))).bind_left _)
    rw [bind_map_left]

end prf

end PqSphinxHybrid
