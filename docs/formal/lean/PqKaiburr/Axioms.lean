import PqKaiburr.Field
import PqKaiburr.Compress
import PqKaiburr.Noise
import PqKaiburr.Pack

/-!
# Axiom report

`#print axioms` for the main theorems, so that `lake build` shows what each
one rests on. Every line should list at most `propext`, `Classical.choice`
and `Quot.sound`, Lean's standard axioms. Any other name in the output, such
as the axiom an unfinished proof or compiled evaluation introduces, would mean
the theorem is not checked by the kernel alone.
-/

open PqKaiburr

#print axioms feReduceOnce_spec
#print axioms barrett_bound
#print axioms feReduce_spec
#print axioms feAdd_noOverflow
#print axioms feAdd_spec
#print axioms feSub_noOverflow
#print axioms feSub_spec
#print axioms feMul_noOverflow
#print axioms feMul_spec
#print axioms feAddMul_noOverflow
#print axioms feAddMul_spec
#print axioms addMulPair_spec
#print axioms accumulate_spec
#print axioms fePow17_spec
#print axioms zeta_gamma_spec
#print axioms bitRev7_involutive
#print axioms zeta_examples
#print axioms seventeen_primitive
#print axioms inv128
#print axioms compress_spec
#print axioms compress_round
#print axioms decompress_spec
#print axioms compress_one_iff
#print axioms compress_one_nearest
#print axioms compress_decompress_one
#print axioms compress_decompress_noise
#print axioms compress_decompress_noise_tight
#print axioms bitAt_spec
#print axioms select_spec
#print axioms kaiburrCoeff_spec
#print axioms kaiburrSample_spec
#print axioms kaiburrFormula_range
#print axioms kaiburr_distribution_4
#print axioms kaiburr_distribution_6
#print axioms kaiburr_distribution_8
#print axioms cbd2Coeff_spec
#print axioms kaiburr4_perm_cbd2
#print axioms packBits_spec
#print axioms unpackBits_spec
#print axioms unpackBits_packBits
#print axioms unpackBits_packBits_256
#print axioms unpackBits_packBits_slice
#print axioms packBits_unmasked
