import PqGoose.ReadBigSize

/-!
# Axiom audit

Each theorem of this project must depend on Lean's three standard axioms and
nothing else, so no `sorry` and no added axiom. `#guard_msgs` fails the build
if the printed list changes.
-/

/-- info: 'Perennial.wpBigSizeLen' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpBigSizeLen

/-- info: 'Perennial.wpBigSizeLenCall' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpBigSizeLenCall

/-- info: 'Perennial.wpReadBigSize' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpReadBigSize
