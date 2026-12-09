import PqGoose.AppendBigSize
import PqGoose.GenerateFiller
import PqGoose.Process

/-!
# Axiom audit

Each theorem of this project must depend on Lean's three standard axioms and
nothing else, so no `sorry` and no added axiom. `#guard_msgs` fails the build
if a printed list changes.
-/

/-- info: 'Perennial.wpBigSizeLen' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpBigSizeLen

/-- info: 'Perennial.wpBigSizeLenCall' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpBigSizeLenCall

/-- info: 'Perennial.wpReadBigSize' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpReadBigSize

/--
info: 'Perennial.encoding.binary.wp_BigEndian_Uint16' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in #print axioms Perennial.encoding.binary.wp_BigEndian_Uint16

/--
info: 'Perennial.github_com.roasbeef.pq_sphinx.wp_initialize'' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in #print axioms Perennial.github_com.roasbeef.pq_sphinx.wp_initialize'

/-- info: 'Perennial.wpAppendBigSize' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpAppendBigSize

/-- info: 'Perennial.wpBigSizeRoundTrip' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpBigSizeRoundTrip

/--
info: 'Perennial.encoding.binary.wp_BigEndian_AppendUint16' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in #print axioms Perennial.encoding.binary.wp_BigEndian_AppendUint16

/--
info: 'Perennial.encoding.binary.wp_BigEndian_AppendUint32' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in #print axioms Perennial.encoding.binary.wp_BigEndian_AppendUint32

/--
info: 'Perennial.encoding.binary.wp_BigEndian_AppendUint64' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in #print axioms Perennial.encoding.binary.wp_BigEndian_AppendUint64

/-- info: 'Perennial.wpFrameSize' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpFrameSize

/-- info: 'Perennial.wpXorBytes' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpXorBytes

/-- info: 'Perennial.wpGenerateFiller' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpGenerateFiller

/--
info: 'Perennial.wpGenerateFiller_model' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in #print axioms Perennial.wpGenerateFiller_model

/-- info: 'PqSphinx.peelGo_eq_peel' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms PqSphinx.peelGo_eq_peel

/-- info: 'Perennial.processGo_eq_model' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.processGo_eq_model

/-- info: 'Perennial.wpProcess_bytes' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpProcess_bytes

/-- info: 'Perennial.wpProcess' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Perennial.wpProcess

/--
info: 'Perennial.github_com.roasbeef.pq_sphinx.kem.wp_initialize'' depends on axioms: [propext, Classical.choice, Quot.sound]
-/
#guard_msgs in #print axioms Perennial.github_com.roasbeef.pq_sphinx.kem.wp_initialize'
