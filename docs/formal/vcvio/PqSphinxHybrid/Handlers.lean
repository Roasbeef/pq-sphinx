import VCVio.CryptoFoundations.KeyEncapMech
import VCVio.CryptoFoundations.PRF

/-!
# Decapsulation handlers and their composition

An adversary against a KEM is a computation with two oracles: uniform
sampling and decapsulation. A reduction runs that adversary and answers its
decapsulation queries with a program of its own, which in turn has uniform
sampling and one further oracle `X`: the decapsulation oracle of a component
KEM, or the function oracle of a PRF game. `decImpl dec` is that handler.

The game then runs the reduction against its own handler for `X`. `fuse`
says the two layers collapse into one handler for the adversary, whose
decapsulation answer is the reduction's program run against the game's
handler. Every game equality in this development starts with it.
-/

open OracleSpec OracleComp

set_option linter.unusedSectionVars false

namespace PqSphinxHybrid

variable {ι : Type} {X : OracleSpec ι} {C R α : Type}

/-- The handler a reduction gives the adversary it runs: sampling queries
are passed through, and a decapsulation query `c` is answered by the program
`dec c`, which may sample and may query the reduction's own oracle `X`. -/
def decImpl (dec : C → OracleComp (unifSpec + X) (Option R)) :
    QueryImpl (unifSpec + (C →ₒ Option R)) (OracleComp (unifSpec + X)) :=
  unifSpec.passthrough + (⟨dec⟩ : QueryImpl (C →ₒ Option R) (OracleComp (unifSpec + X)))

/-- The handler of a game played directly in `ProbComp`: sampling queries are
passed through and a decapsulation query `c` is answered by `dec c`. -/
def gameImpl (dec : C → ProbComp (Option R)) :
    QueryImpl (unifSpec + (C →ₒ Option R)) ProbComp :=
  unifSpec.passthrough + (⟨dec⟩ : QueryImpl (C →ₒ Option R) ProbComp)

variable {m : Type → Type} [Monad m] [LawfulMonad m] [MonadLiftT ProbComp m]
  [LawfulMonadLiftT ProbComp m]

/-- A sampling computation lifted into a reduction is run by the game as
itself. -/
theorem simulateQ_passthrough_add_liftM (o : QueryImpl X m) (oa : ProbComp α) :
    simulateQ (unifSpec.passthrough + o) (liftM oa : OracleComp (unifSpec + X) α) =
      liftM oa := by
  simp [QueryImpl.simulateQ_add_liftM_left]

/-- The case of `simulateQ_passthrough_add_liftM` where the game is itself in
`ProbComp`. -/
theorem simulateQ_passthrough_add_liftM' (o : QueryImpl X ProbComp) (oa : ProbComp α) :
    simulateQ (unifSpec.passthrough + o) (liftM oa : OracleComp (unifSpec + X) α) = oa := by
  simp [QueryImpl.simulateQ_add_liftM_left]

/-- A query to the reduction's own oracle is answered by the game's handler
for it. -/
theorem simulateQ_passthrough_add_query (o : QueryImpl X m) (t : ι) :
    simulateQ (unifSpec.passthrough + o)
      (liftM ((unifSpec + X).query (Sum.inr t)) : OracleComp (unifSpec + X) _) = o t := by
  simp

/-- **Two layers of simulation are one.** Running a reduction's simulation of
the adversary against the game's handler for the reduction's oracle is
running the adversary against the handler that answers each decapsulation
query with the reduction's program, run against the game's handler. -/
theorem fuse (o : QueryImpl X m) (dec : C → OracleComp (unifSpec + X) (Option R))
    (oa : OracleComp (unifSpec + (C →ₒ Option R)) α) :
    simulateQ (unifSpec.passthrough + o) (simulateQ (decImpl dec) oa) =
      simulateQ (unifSpec.passthrough +
        (⟨fun c => simulateQ (unifSpec.passthrough + o) (dec c)⟩ :
          QueryImpl (C →ₒ Option R) m)) oa := by
  refine QueryImpl.simulateQ_simulateQ_eq_of_apply (fun t => ?_) oa
  rcases t with n | c
  · simp [decImpl, QueryImpl.simulateQ_add_liftM_left]
  · rfl

/-- `fuse` for a game in `ProbComp`. -/
theorem fuse' (o : QueryImpl X ProbComp) (dec : C → OracleComp (unifSpec + X) (Option R))
    (oa : OracleComp (unifSpec + (C →ₒ Option R)) α) :
    simulateQ (unifSpec.passthrough + o) (simulateQ (decImpl dec) oa) =
      simulateQ (gameImpl fun c => simulateQ (unifSpec.passthrough + o) (dec c)) oa :=
  fuse o dec oa

end PqSphinxHybrid
