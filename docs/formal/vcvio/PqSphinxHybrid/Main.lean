import PqSphinxHybrid.Right

/-!
# The hybrid KEM is IND-CCA if either half is

The two headline theorems, one per half, and their specialization to the
split-key core function of `kem/hybrid.go`. `README.md` in this directory
states them in prose with their assumptions.
-/

open OracleSpec OracleComp ENNReal PRFScheme MeasureTheory

set_option linter.unusedSectionVars false

namespace PqSphinxHybrid

variable {K₁ K₂ R PK₁ SK₁ C₁ PK₂ SK₂ C₂ D : Type}
  [DecidableEq C₁] [DecidableEq C₂] [SampleableType R] [DecidableEq D]
  (kem₁ : KEMScheme ProbComp K₁ PK₁ SK₁ C₁) (kem₂ : KEMScheme ProbComp K₂ PK₂ SK₂ C₂)

/-- The correctness error of a KEM: the probability that VCV-io's correctness
experiment fails, that is, that decapsulating an honest ciphertext under an
honest key does not return the encapsulated secret. -/
noncomputable def corrError {K PK SK C : Type} [DecidableEq K]
    (kem : KEMScheme ProbComp K PK SK C) : ℝ≥0∞ :=
  Pr{let ok ← kem.correctnessExperiment}[ok = false]

section left

variable [SampleableType K₁] [DecidableEq K₁]
  (prf : PRFScheme K₁ D R) (inp : C₁ × C₂ → D) (g : K₂ → C₁ × C₂ → R) (op : R → R → R)

/-- One side of the argument for the first half: the hybrid experiment with
hidden bit `β` is within the first KEM's correctness error, its IND-CCA
advantage and the PRF advantage of the ideal experiment. -/
theorem boolDist_ccaExp_gameIdeal_le (hkey : prf.UniformKey)
    (dec : SK₁ → C₁ → Option K₁) (hdet : ∀ sk c, kem₁.decaps sk c = pure (dec sk c))
    (hinj : Function.Injective inp) (hop : ∀ m : R, Function.Bijective fun y => op y m)
    (A : (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)).IND_CCA_Adversary) (β : Bool) :
    𝒟[ccaExp (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)) A β].boolDist
        𝒟[gameIdeal kem₁ kem₂ prf.eval inp g op A] ≤
      corrError kem₁ +
        (kem₁.IND_CCA_Advantage ProbCompRuntime.probComp
            (redB kem₁ kem₂ (coreLeft prf.eval inp g op) β A) +
          prf.prfAdvantage (advD kem₁ kem₂ prf.eval inp g op β A)) := by
  have h₁ : 𝒟[hybExp kem₁ kem₂ (coreLeft prf.eval inp g op) (fun _ _ k => pure (some k)) A β] =
      𝒟[ccaExp kem₁ (redB kem₁ kem₂ (coreLeft prf.eval inp g op) β A) true] := by
    rw [ccaExp_redB]
    exact (gameB_true_evalDistEq kem₁ kem₂ _ β A).symm.evalDist_eq
  have h₂ : 𝒟[ccaExp kem₁ (redB kem₁ kem₂ (coreLeft prf.eval inp g op) β A) false] =
      𝒟[prf.prfRealExperiment (advD kem₁ kem₂ prf.eval inp g op β A)] := by
    rw [ccaExp_redB]
    exact (real_evalDistEq kem₁ kem₂ inp g op prf hkey β A).symm.evalDist_eq
  have h₃ : 𝒟[prfIdealExperiment (advD kem₁ kem₂ prf.eval inp g op β A)] =
      𝒟[gameIdeal kem₁ kem₂ prf.eval inp g op A] :=
    (ideal_evalDistEq kem₁ kem₂ prf.eval inp g op hinj hop β A).evalDist_eq
  rw [ccaExp_hybrid]
  refine (Measure.boolDist_triangle _ _ _).trans
    (add_le_add (hybExp_decaps_boolDist_le kem₁ kem₂ _ dec hdet A β) ?_)
  rw [advantage_eq_boolDist, PRFScheme.prfAdvantage, h₁, ← h₂, h₃]
  exact Measure.boolDist_triangle _ _ _

/-- **The hybrid is IND-CCA if its first half is and the core function is a
PRF under the first half's secret.** For every adversary `A` against the
hybrid, its advantage is at most the sum, over the two values of the hidden
bit, of: the first KEM's correctness error, the advantage of the explicit
adversary `redB` against the first KEM, and the advantage of the explicit
distinguisher `advD` against the PRF. Nothing is assumed of the second KEM
or of `g`. -/
theorem hybrid_ind_cca_left (hkey : prf.UniformKey)
    (dec : SK₁ → C₁ → Option K₁) (hdet : ∀ sk c, kem₁.decaps sk c = pure (dec sk c))
    (hinj : Function.Injective inp) (hop : ∀ m : R, Function.Bijective fun y => op y m)
    (A : (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)).IND_CCA_Adversary) :
    (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)).IND_CCA_Advantage
        ProbCompRuntime.probComp A ≤
      corrError kem₁ +
        (kem₁.IND_CCA_Advantage ProbCompRuntime.probComp
            (redB kem₁ kem₂ (coreLeft prf.eval inp g op) true A) +
          prf.prfAdvantage (advD kem₁ kem₂ prf.eval inp g op true A)) +
      (corrError kem₁ +
        (kem₁.IND_CCA_Advantage ProbCompRuntime.probComp
            (redB kem₁ kem₂ (coreLeft prf.eval inp g op) false A) +
          prf.prfAdvantage (advD kem₁ kem₂ prf.eval inp g op false A))) := by
  rw [advantage_eq_boolDist]
  refine (Measure.boolDist_triangle _ 𝒟[gameIdeal kem₁ kem₂ prf.eval inp g op A] _).trans ?_
  refine add_le_add
    (boolDist_ccaExp_gameIdeal_le kem₁ kem₂ prf inp g op hkey dec hdet hinj hop A true) ?_
  rw [Measure.boolDist_comm]
  exact boolDist_ccaExp_gameIdeal_le kem₁ kem₂ prf inp g op hkey dec hdet hinj hop A false

end left

section right

variable [SampleableType K₂] [DecidableEq K₂]
  (g : K₁ → C₁ × C₂ → R) (prf : PRFScheme K₂ D R) (inp : C₁ × C₂ → D) (op : R → R → R)

/-- One side of the argument for the second half. -/
theorem boolDist_ccaExp_gameIdealR_le (hkey : prf.UniformKey)
    (dec : SK₂ → C₂ → Option K₂) (hdet : ∀ sk c, kem₂.decaps sk c = pure (dec sk c))
    (hinj : Function.Injective inp) (hop : ∀ m : R, Function.Bijective fun y => op m y)
    (A : (hybrid kem₁ kem₂ (coreRight g prf.eval inp op)).IND_CCA_Adversary) (β : Bool) :
    𝒟[ccaExp (hybrid kem₁ kem₂ (coreRight g prf.eval inp op)) A β].boolDist
        𝒟[gameIdealR kem₁ kem₂ g prf.eval inp op A] ≤
      corrError kem₂ +
        (kem₂.IND_CCA_Advantage ProbCompRuntime.probComp
            (redBR kem₁ kem₂ (coreRight g prf.eval inp op) β A) +
          prf.prfAdvantage (advDR kem₁ kem₂ g prf.eval inp op β A)) := by
  have h₀ : 𝒟[ccaExp (hybrid kem₁ kem₂ (coreRight g prf.eval inp op)) A β] =
      𝒟[hybExpR kem₁ kem₂ (coreRight g prf.eval inp op) (fun sk c _ => kem₂.decaps sk c) A β] :=
    (ccaExp_hybrid_evalDistEq_hybExpR kem₁ kem₂ _ A β).evalDist_eq
  have h₁ : 𝒟[hybExpR kem₁ kem₂ (coreRight g prf.eval inp op)
        (fun _ _ k => pure (some k)) A β] =
      𝒟[ccaExp kem₂ (redBR kem₁ kem₂ (coreRight g prf.eval inp op) β A) true] :=
    ((ccaExp_redBR_evalDistEq kem₁ kem₂ _ β A true).trans
      (gameBR_true_evalDistEq kem₁ kem₂ _ β A)).symm.evalDist_eq
  have h₂ : 𝒟[ccaExp kem₂ (redBR kem₁ kem₂ (coreRight g prf.eval inp op) β A) false] =
      𝒟[prf.prfRealExperiment (advDR kem₁ kem₂ g prf.eval inp op β A)] :=
    ((ccaExp_redBR_evalDistEq kem₁ kem₂ _ β A false).trans
      (realR_evalDistEq kem₁ kem₂ g inp op prf hkey β A).symm).evalDist_eq
  have h₃ : 𝒟[prfIdealExperiment (advDR kem₁ kem₂ g prf.eval inp op β A)] =
      𝒟[gameIdealR kem₁ kem₂ g prf.eval inp op A] :=
    (idealR_evalDistEq kem₁ kem₂ g prf.eval inp op hinj hop β A).evalDist_eq
  rw [h₀]
  refine (Measure.boolDist_triangle _ _ _).trans
    (add_le_add (hybExpR_decaps_boolDist_le kem₁ kem₂ _ dec hdet A β) ?_)
  rw [advantage_eq_boolDist, PRFScheme.prfAdvantage, h₁, ← h₂, h₃]
  exact Measure.boolDist_triangle _ _ _

/-- **The hybrid is IND-CCA if its second half is and the core function is a
PRF under the second half's secret.** The statement is `hybrid_ind_cca_left`
with the halves exchanged. Nothing is assumed of the first KEM or of `g`. -/
theorem hybrid_ind_cca_right (hkey : prf.UniformKey)
    (dec : SK₂ → C₂ → Option K₂) (hdet : ∀ sk c, kem₂.decaps sk c = pure (dec sk c))
    (hinj : Function.Injective inp) (hop : ∀ m : R, Function.Bijective fun y => op m y)
    (A : (hybrid kem₁ kem₂ (coreRight g prf.eval inp op)).IND_CCA_Adversary) :
    (hybrid kem₁ kem₂ (coreRight g prf.eval inp op)).IND_CCA_Advantage
        ProbCompRuntime.probComp A ≤
      corrError kem₂ +
        (kem₂.IND_CCA_Advantage ProbCompRuntime.probComp
            (redBR kem₁ kem₂ (coreRight g prf.eval inp op) true A) +
          prf.prfAdvantage (advDR kem₁ kem₂ g prf.eval inp op true A)) +
      (corrError kem₂ +
        (kem₂.IND_CCA_Advantage ProbCompRuntime.probComp
            (redBR kem₁ kem₂ (coreRight g prf.eval inp op) false A) +
          prf.prfAdvantage (advDR kem₁ kem₂ g prf.eval inp op false A))) := by
  rw [advantage_eq_boolDist]
  refine (Measure.boolDist_triangle _ 𝒟[gameIdealR kem₁ kem₂ g prf.eval inp op A] _).trans ?_
  refine add_le_add
    (boolDist_ccaExp_gameIdealR_le kem₁ kem₂ g prf inp op hkey dec hdet hinj hop A true) ?_
  rw [Measure.boolDist_comm]
  exact boolDist_ccaExp_gameIdealR_le kem₁ kem₂ g prf inp op hkey dec hdet hinj hop A false

end right

section splitKey

variable [SampleableType K₁] [DecidableEq K₁] [SampleableType K₂] [DecidableEq K₂]
  (in₁ in₂ : C₁ × C₂ → D) (op : R → R → R)

/-- **The split-key core of `kem/hybrid.go`, first half.** With the core
function `op (F₁ k₁ (in₁ c)) (F₂ k₂ (in₂ c))`, the hybrid is IND-CCA if the
first KEM is and `F₁` is a PRF. Nothing is assumed of `F₂`, `in₂` or the
second KEM. -/
theorem splitKey_ind_cca_left (prf₁ : PRFScheme K₁ D R) (F₂ : K₂ → D → R)
    (hkey : prf₁.UniformKey)
    (dec : SK₁ → C₁ → Option K₁) (hdet : ∀ sk c, kem₁.decaps sk c = pure (dec sk c))
    (hinj : Function.Injective in₁) (hop : ∀ m : R, Function.Bijective fun y => op y m)
    (A : (hybrid kem₁ kem₂ (splitKey prf₁.eval F₂ in₁ in₂ op)).IND_CCA_Adversary) :
    (hybrid kem₁ kem₂ (splitKey prf₁.eval F₂ in₁ in₂ op)).IND_CCA_Advantage
        ProbCompRuntime.probComp A ≤
      corrError kem₁ +
        (kem₁.IND_CCA_Advantage ProbCompRuntime.probComp
            (redB kem₁ kem₂ (splitKey prf₁.eval F₂ in₁ in₂ op) true A) +
          prf₁.prfAdvantage
            (advD kem₁ kem₂ prf₁.eval in₁ (fun k₂ c => F₂ k₂ (in₂ c)) op true A)) +
      (corrError kem₁ +
        (kem₁.IND_CCA_Advantage ProbCompRuntime.probComp
            (redB kem₁ kem₂ (splitKey prf₁.eval F₂ in₁ in₂ op) false A) +
          prf₁.prfAdvantage
            (advD kem₁ kem₂ prf₁.eval in₁ (fun k₂ c => F₂ k₂ (in₂ c)) op false A))) :=
  hybrid_ind_cca_left kem₁ kem₂ prf₁ in₁ (fun k₂ c => F₂ k₂ (in₂ c)) op hkey dec hdet hinj hop A

/-- **The split-key core of `kem/hybrid.go`, second half.** The same with
the halves exchanged: the second KEM is IND-CCA and `F₂` is a PRF, and
nothing is assumed of `F₁`, `in₁` or the first KEM. -/
theorem splitKey_ind_cca_right (F₁ : K₁ → D → R) (prf₂ : PRFScheme K₂ D R)
    (hkey : prf₂.UniformKey)
    (dec : SK₂ → C₂ → Option K₂) (hdet : ∀ sk c, kem₂.decaps sk c = pure (dec sk c))
    (hinj : Function.Injective in₂) (hop : ∀ m : R, Function.Bijective fun y => op m y)
    (A : (hybrid kem₁ kem₂ (splitKey F₁ prf₂.eval in₁ in₂ op)).IND_CCA_Adversary) :
    (hybrid kem₁ kem₂ (splitKey F₁ prf₂.eval in₁ in₂ op)).IND_CCA_Advantage
        ProbCompRuntime.probComp A ≤
      corrError kem₂ +
        (kem₂.IND_CCA_Advantage ProbCompRuntime.probComp
            (redBR kem₁ kem₂ (splitKey F₁ prf₂.eval in₁ in₂ op) true A) +
          prf₂.prfAdvantage
            (advDR kem₁ kem₂ (fun k₁ c => F₁ k₁ (in₁ c)) prf₂.eval in₂ op true A)) +
      (corrError kem₂ +
        (kem₂.IND_CCA_Advantage ProbCompRuntime.probComp
            (redBR kem₁ kem₂ (splitKey F₁ prf₂.eval in₁ in₂ op) false A) +
          prf₂.prfAdvantage
            (advDR kem₁ kem₂ (fun k₁ c => F₁ k₁ (in₁ c)) prf₂.eval in₂ op false A))) :=
  hybrid_ind_cca_right kem₁ kem₂ (fun k₁ c => F₁ k₁ (in₁ c)) prf₂ in₂ op hkey dec hdet hinj hop A

end splitKey

/-- Bitwise XOR on fixed-length bit strings, the `op` of `kem/hybrid.go`, is a
bijection in each argument, which is all the theorems ask of `op`. -/
theorem xor_bijective_left {n : ℕ} (m : BitVec n) : Function.Bijective fun y => y ^^^ m :=
  Function.Involutive.bijective fun y => by simp [BitVec.xor_assoc]

/-- The other argument of `xor_bijective_left`. -/
theorem xor_bijective_right {n : ℕ} (m : BitVec n) : Function.Bijective fun y => m ^^^ y :=
  Function.Involutive.bijective fun y => by simp

end PqSphinxHybrid
