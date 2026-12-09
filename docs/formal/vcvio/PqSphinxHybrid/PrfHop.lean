import PqSphinxHybrid.KemHop

/-!
# The PRF step for the first half

With the first secret uniform and used only as the key of `F`, the experiment
`gameB ... false` is the real PRF experiment against the explicit
distinguisher `advD` (`real_evalDistEq`). In the ideal experiment the secret
handed to the adversary is masked by the random function's value at the
challenge input, a point the oracle never queries again because the input
encoding is injective and the challenge is refused. That makes the ideal
experiment independent of the hidden bit (`ideal_evalDistEq`).
-/

open OracleSpec OracleComp ENNReal PRFScheme

set_option linter.unusedSectionVars false

namespace PqSphinxHybrid

variable {K₁ K₂ R PK₁ SK₁ C₁ PK₂ SK₂ C₂ D : Type}
  [DecidableEq C₁] [DecidableEq C₂] [SampleableType K₁] [SampleableType R] [DecidableEq D]
  (kem₁ : KEMScheme ProbComp K₁ PK₁ SK₁ C₁) (kem₂ : KEMScheme ProbComp K₂ PK₂ SK₂ C₂)
  (F : K₁ → D → R) (inp : C₁ × C₂ → D) (g : K₂ → C₁ × C₂ → R) (op : R → R → R)

/-- A core function whose dependence on the first secret is through a keyed
function `F` of an encoding `inp` of the two ciphertexts, combined by `op`
with an arbitrary function `g` of the second secret and the ciphertexts. -/
def coreLeft : K₁ → K₂ → C₁ × C₂ → R :=
  fun k₁ k₂ c => op (F k₁ (inp c)) (g k₂ c)

/-- A query to the function oracle of the PRF game. -/
def fq (d : D) : OracleComp (unifSpec + (D →ₒ R)) R :=
  (unifSpec + (D →ₒ R)).query (Sum.inr d)

/-- The decapsulation oracle the PRF distinguisher gives the adversary after
the challenge. A ciphertext whose first half is the challenge's is answered
with the function oracle in place of `F` under the first secret. Every other
ciphertext is decapsulated honestly. -/
def postD (sk₁ : SK₁) (sk₂ : SK₂) (cs c : C₁ × C₂) :
    OracleComp (unifSpec + (D →ₒ R)) (Option R) :=
  if c = cs then pure none
  else if c.1 = cs.1 then do
    let y ← fq (inp c)
    let k₂ ← (liftM (kem₂.decaps sk₂ c.2) : OracleComp (unifSpec + (D →ₒ R)) _)
    pure (k₂.map fun k => op y (g k c))
  else (liftM ((hybrid kem₁ kem₂ (coreLeft F inp g op)).decaps (sk₁, sk₂) c) :
    OracleComp (unifSpec + (D →ₒ R)) _)

/-- Everything the distinguisher does before it touches the function oracle:
both key pairs, the adversary's first phase against honest decapsulation,
and both encapsulations. -/
def prefixD (A : (hybrid kem₁ kem₂ (coreLeft F inp g op)).IND_CCA_Adversary) :
    ProbComp ((PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₁ × K₁) × (C₂ × K₂)) := do
  let ks₁ ← kem₁.keygen
  let ks₂ ← kem₂.keygen
  let st ← simulateQ (gameImpl ((hybrid kem₁ kem₂ (coreLeft F inp g op)).decaps (ks₁.2, ks₂.2)))
    (advPre A (ks₁.1, ks₂.1))
  let ck₁ ← kem₁.encaps ks₁.1
  let ck₂ ← kem₂.encaps ks₂.1
  pure (ks₁, ks₂, st, ck₁, ck₂)

/-- The adversary's second phase as the distinguisher runs it, given the
challenge secret `kStar` to hand over. -/
def bodyD (A : (hybrid kem₁ kem₂ (coreLeft F inp g op)).IND_CCA_Adversary)
    (x : (PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₁ × K₁) × (C₂ × K₂)) (kStar : R) :
    OracleComp (unifSpec + (D →ₒ R)) Bool :=
  simulateQ (decImpl (postD kem₁ kem₂ F inp g op x.1.2 x.2.1.2 (x.2.2.2.1.1, x.2.2.2.2.1)))
    (advPost A x.2.2.1 (x.2.2.2.1.1, x.2.2.2.2.1) kStar)

/-- The PRF distinguisher built from a hybrid adversary. With `β` true the
adversary is given the combined secret computed with the function oracle in
place of `F` under the first secret. With `β` false it is given a uniform
secret. -/
def advD (β : Bool) (A : (hybrid kem₁ kem₂ (coreLeft F inp g op)).IND_CCA_Adversary) :
    OracleComp (unifSpec + (D →ₒ R)) Bool := do
  let x ← (liftM (prefixD kem₁ kem₂ F inp g op A) : OracleComp (unifSpec + (D →ₒ R)) _)
  let y ← fq (inp (x.2.2.2.1.1, x.2.2.2.2.1))
  if β then
    bodyD kem₁ kem₂ F inp g op A x (op y (g x.2.2.2.2.2 (x.2.2.2.1.1, x.2.2.2.2.1)))
  else do
    let u ← (liftM ($ᵗ R) : OracleComp (unifSpec + (D →ₒ R)) _)
    bodyD kem₁ kem₂ F inp g op A x u

/-- The real PRF experiment against `advD` is the first KEM's experiment
against `redB` with a uniform secret. -/
theorem real_evalDistEq (prf : PRFScheme K₁ D R) (hkey : prf.UniformKey) (β : Bool)
    (A : (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)).IND_CCA_Adversary) :
    prf.prfRealExperiment (advD kem₁ kem₂ prf.eval inp g op β A) =ᵈ
      gameB kem₁ kem₂ (coreLeft prf.eval inp g op) β A false := by
  have hfq : ∀ (r : K₁) (d : D),
      simulateQ (unifSpec.passthrough +
        (⟨fun d => pure (prf.eval r d)⟩ : QueryImpl (D →ₒ R) ProbComp)) (fq d) =
        pure (prf.eval r d) := by
    intro r d
    simp [fq]
  have hpost : ∀ (r : K₁) (sk₁ : SK₁) (sk₂ : SK₂) (c₁ : C₁) (c₂ : C₂),
      (fun c : C₁ × C₂ => simulateQ (unifSpec.passthrough +
          (⟨fun d => pure (prf.eval r d)⟩ : QueryImpl (D →ₒ R) ProbComp))
          (postD kem₁ kem₂ prf.eval inp g op sk₁ sk₂ (c₁, c₂) c)) =
        postO kem₁ kem₂ (coreLeft prf.eval inp g op) (pure (some r)) sk₁ sk₂ (c₁, c₂) := by
    intro r sk₁ sk₂ c₁ c₂
    funext c
    unfold postD postO
    by_cases h : c = (c₁, c₂)
    · simp [h]
    · by_cases h' : c.1 = c₁
      · simp only [h, h', ite_true, ite_false, simulateQ_bind, simulateQ_pure, hfq,
          simulateQ_passthrough_add_liftM', pure_bind]
        refine bind_congr fun k₂ => ?_
        cases k₂ <;> rfl
      · simp only [h, h', ite_false, simulateQ_passthrough_add_liftM', hybrid]
  unfold PRFScheme.prfRealExperiment gameB advD prefixD bodyD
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
    refine hop _ _ _ _ fun ck₁ => ?_
    exact .rfl

section ideal

variable {α β : Type}

/-- A sampling computation lifted into a PRF distinguisher makes no function
query. -/
theorem allQueriesSatisfy_liftM (oa : ProbComp α) (P : D → Prop) :
    AllQueriesSatisfy (liftM oa : OracleComp (unifSpec + (D →ₒ R)) α)
      (Sum.elim (fun _ => True) P) := by
  induction oa using OracleComp.inductionOn with
  | pure a => exact allQueriesSatisfy_pure _ _
  | query_bind n k ih =>
    rw [liftM_bind]
    exact allQueriesSatisfy_bind ((allQueriesSatisfy_query_iff _ _).2 trivial) ih

/-- In the ideal PRF experiment a lifted sampling computation runs as itself
and leaves the random function's table alone. -/
theorem ideal_liftM_bind (oa : ProbComp α) (f : α → OracleComp (unifSpec + (D →ₒ R)) β)
    (cache : (D →ₒ R).QueryCache) :
    (simulateQ (prfIdealQueryImpl (D := D) (R := R)) (liftM oa >>= f)).run' cache =
      oa >>= fun x => (simulateQ (prfIdealQueryImpl (D := D) (R := R)) (f x)).run' cache := by
  rw [simulateQ_bind, StateT.run'_eq, StateT.run_bind]
  unfold prfIdealQueryImpl
  rw [OracleSpec.simulateQ_romImpl_liftM_run]
  simp [StateT.run'_eq]

/-- In the ideal PRF experiment the first function query returns a fresh
uniform value and records it. -/
theorem ideal_fq_bind (d : D) (f : R → OracleComp (unifSpec + (D →ₒ R)) β) :
    (simulateQ (prfIdealQueryImpl (D := D) (R := R)) (fq d >>= f)).run' ∅ =
      ($ᵗ R) >>= fun y => (simulateQ (prfIdealQueryImpl (D := D) (R := R)) (f y)).run'
        ((∅ : (D →ₒ R).QueryCache).cacheQuery d y) := by
  rw [simulateQ_bind, StateT.run'_eq, StateT.run_bind]
  have h : simulateQ (prfIdealQueryImpl (D := D) (R := R)) (fq d) = (D →ₒ R).randomOracle d :=
    simulateQ_prfIdealQueryImpl_inr d
  rw [h, randomOracle.run_eq]
  simp [StateT.run'_eq]

/-- A program that never queries the function at `d` does not see what the
table holds at `d`. -/
theorem ideal_frame (d : D) (y : R) (oa : OracleComp (unifSpec + (D →ₒ R)) β)
    (h : AllQueriesSatisfy oa (Sum.elim (fun _ => True) (· ≠ d))) :
    (simulateQ (prfIdealQueryImpl (D := D) (R := R)) oa).run'
        ((∅ : (D →ₒ R).QueryCache).cacheQuery d y) =
      (simulateQ (prfIdealQueryImpl (D := D) (R := R)) oa).run' ∅ := by
  rw [StateT.run'_eq, StateT.run'_eq]
  exact OracleSpec.fst_map_run_simulateQ_romImpl_eq_of_allQueriesSatisfy h
    fun t ht => QueryCache.cacheQuery_of_ne _ _ ht

/-- The ideal experiment both distinguishers reduce to: the adversary is
given a uniform secret, and the oracle answers ciphertexts whose first half
is the challenge's with a random function. It does not depend on which of
the two secrets the adversary was meant to receive. -/
def gameIdeal (A : (hybrid kem₁ kem₂ (coreLeft F inp g op)).IND_CCA_Adversary) :
    ProbComp Bool := do
  let x ← prefixD kem₁ kem₂ F inp g op A
  let u ← ($ᵗ R)
  (simulateQ (prfIdealQueryImpl (D := D) (R := R)) (bodyD kem₁ kem₂ F inp g op A x u)).run' ∅

/-- After the challenge the distinguisher never queries the function at the
input of the challenge ciphertext, because the oracle refuses that ciphertext
and the encoding is injective. -/
theorem allQueriesSatisfy_bodyD (hinj : Function.Injective inp)
    (A : (hybrid kem₁ kem₂ (coreLeft F inp g op)).IND_CCA_Adversary)
    (x : (PK₁ × SK₁) × (PK₂ × SK₂) × A.State × (C₁ × K₁) × (C₂ × K₂)) (kStar : R) :
    AllQueriesSatisfy (bodyD kem₁ kem₂ F inp g op A x kStar)
      (Sum.elim (fun _ => True) (· ≠ inp (x.2.2.2.1.1, x.2.2.2.2.1))) := by
  unfold bodyD
  refine AllQueriesSatisfy.simulateQ
    (allQueriesSatisfy_of_forall (P := fun _ => True) (fun _ => trivial) _) fun t _ => ?_
  rcases t with n | c
  · simp only [decImpl, QueryImpl.passthrough_add, QueryImpl.add_apply_inl,
      QueryImpl.liftTarget_apply, QueryImpl.id'_apply]
    exact allQueriesSatisfy_liftM _ _
  · change AllQueriesSatisfy (postD kem₁ kem₂ F inp g op x.1.2 x.2.1.2
      (x.2.2.2.1.1, x.2.2.2.2.1) c) _
    unfold postD
    split_ifs with h h'
    · exact allQueriesSatisfy_pure _ _
    · refine allQueriesSatisfy_bind ?_ fun y => allQueriesSatisfy_bind
        (allQueriesSatisfy_liftM _ _) fun k₂ => allQueriesSatisfy_pure _ _
      exact (allQueriesSatisfy_query_iff _ _).2 fun hc => h (hinj hc)
    · exact allQueriesSatisfy_liftM _ _

/-- **The ideal experiment does not depend on the branch.** With the first
secret's function replaced by a random function, the secret the adversary is
given is uniform and independent of everything else it sees, whether it was
computed from the random function at the challenge input or drawn afresh. -/
theorem ideal_evalDistEq (hinj : Function.Injective inp)
    (hop : ∀ m : R, Function.Bijective fun y => op y m) (β : Bool)
    (A : (hybrid kem₁ kem₂ (coreLeft F inp g op)).IND_CCA_Adversary) :
    prfIdealExperiment (advD kem₁ kem₂ F inp g op β A) =ᵈ
      gameIdeal kem₁ kem₂ F inp g op A := by
  unfold prfIdealExperiment advD gameIdeal
  rw [ideal_liftM_bind]
  refine EvalDistEq.bind_right _ fun x => ?_
  rw [ideal_fq_bind]
  have hf : ∀ (y u : R),
      (simulateQ (prfIdealQueryImpl (D := D) (R := R))
        (bodyD kem₁ kem₂ F inp g op A x u)).run'
          ((∅ : (D →ₒ R).QueryCache).cacheQuery (inp (x.2.2.2.1.1, x.2.2.2.2.1)) y) =
      (simulateQ (prfIdealQueryImpl (D := D) (R := R))
        (bodyD kem₁ kem₂ F inp g op A x u)).run' ∅ :=
    fun y u => ideal_frame _ y _ (allQueriesSatisfy_bodyD kem₁ kem₂ F inp g op hinj A x u)
  cases β
  · simp only [Bool.false_eq_true, ite_false, ideal_liftM_bind, hf]
    exact drop_left _ .rfl
  · simp only [ite_true, hf]
    refine EvalDistEq.trans ?_ ((SampleableType.map_uniformSample_evalDistEq_of_bijective
      (hop (g x.2.2.2.2.2 (x.2.2.2.1.1, x.2.2.2.2.1)))).bind_left _)
    rw [bind_map_left]

end ideal

end PqSphinxHybrid
