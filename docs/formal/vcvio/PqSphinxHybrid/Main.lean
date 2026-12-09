import PqSphinxHybrid.PrfHop

open OracleSpec OracleComp ENNReal PRFScheme MeasureTheory

namespace PqSphinxHybrid

variable {K₁ K₂ R PK₁ SK₁ C₁ PK₂ SK₂ C₂ D : Type}
  [DecidableEq C₁] [DecidableEq C₂] [SampleableType K₁] [SampleableType R] [DecidableEq D]
  (kem₁ : KEMScheme ProbComp K₁ PK₁ SK₁ C₁) (kem₂ : KEMScheme ProbComp K₂ PK₂ SK₂ C₂)
  (prf : PRFScheme K₁ D R) (inp : C₁ × C₂ → D) (g : K₂ → C₁ × C₂ → R) (op : R → R → R)

/-- One side of the argument: the hybrid experiment with hidden bit `β` is
within the first KEM's advantage plus the PRF's advantage of the ideal
experiment. -/
theorem boolDist_ccaExp_gameIdeal_le (hkey : prf.UniformKey) (hcorr : DecapsCorrect kem₁)
    (hinj : Function.Injective inp) (hop : ∀ m : R, Function.Bijective fun y => op y m)
    (A : (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)).IND_CCA_Adversary) (β : Bool) :
    𝒟[ccaExp (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)) A β].boolDist
        𝒟[gameIdeal kem₁ kem₂ prf.eval inp g op A] ≤
      kem₁.IND_CCA_Advantage ProbCompRuntime.probComp
          (redB kem₁ kem₂ (coreLeft prf.eval inp g op) β A) +
        prf.prfAdvantage (advD kem₁ kem₂ prf.eval inp g op β A) := by
  have h₁ : 𝒟[ccaExp (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)) A β] =
      𝒟[ccaExp kem₁ (redB kem₁ kem₂ (coreLeft prf.eval inp g op) β A) true] := by
    rw [ccaExp_hybrid, ccaExp_redB]
    exact ((hybExp_decaps_evalDistEq kem₁ kem₂ _ hcorr A β).trans
      (gameB_true_evalDistEq kem₁ kem₂ _ β A).symm).evalDist_eq
  have h₂ : 𝒟[ccaExp kem₁ (redB kem₁ kem₂ (coreLeft prf.eval inp g op) β A) false] =
      𝒟[prf.prfRealExperiment (advD kem₁ kem₂ prf.eval inp g op β A)] := by
    rw [ccaExp_redB]
    exact (real_evalDistEq kem₁ kem₂ inp g op prf hkey β A).symm.evalDist_eq
  have h₃ : 𝒟[prfIdealExperiment (advD kem₁ kem₂ prf.eval inp g op β A)] =
      𝒟[gameIdeal kem₁ kem₂ prf.eval inp g op A] :=
    (ideal_evalDistEq kem₁ kem₂ prf.eval inp g op hinj hop β A).evalDist_eq
  rw [advantage_eq_boolDist, PRFScheme.prfAdvantage, h₁, ← h₂, h₃]
  exact Measure.boolDist_triangle _ _ _

/-- **The hybrid is IND-CCA if its first half is and the core function is a
PRF under the first half's secret.** -/
theorem hybrid_ind_cca_left (hkey : prf.UniformKey) (hcorr : DecapsCorrect kem₁)
    (hinj : Function.Injective inp) (hop : ∀ m : R, Function.Bijective fun y => op y m)
    (A : (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)).IND_CCA_Adversary) :
    (hybrid kem₁ kem₂ (coreLeft prf.eval inp g op)).IND_CCA_Advantage
        ProbCompRuntime.probComp A ≤
      kem₁.IND_CCA_Advantage ProbCompRuntime.probComp
          (redB kem₁ kem₂ (coreLeft prf.eval inp g op) true A) +
        prf.prfAdvantage (advD kem₁ kem₂ prf.eval inp g op true A) +
      (kem₁.IND_CCA_Advantage ProbCompRuntime.probComp
          (redB kem₁ kem₂ (coreLeft prf.eval inp g op) false A) +
        prf.prfAdvantage (advD kem₁ kem₂ prf.eval inp g op false A)) := by
  rw [advantage_eq_boolDist]
  refine (Measure.boolDist_triangle _ 𝒟[gameIdeal kem₁ kem₂ prf.eval inp g op A] _).trans ?_
  refine add_le_add (boolDist_ccaExp_gameIdeal_le kem₁ kem₂ prf inp g op hkey hcorr hinj hop A true)
    ?_
  rw [Measure.boolDist_comm]
  exact boolDist_ccaExp_gameIdeal_le kem₁ kem₂ prf inp g op hkey hcorr hinj hop A false

end PqSphinxHybrid

