import PqSphinxHybrid

/-!
Prints the axioms each headline theorem depends on. `make vcvio` runs this
after the build. A `sorry` anywhere beneath a theorem would show here as
`sorryAx`.
-/

#print axioms PqSphinxHybrid.hybrid_ind_cca_left
