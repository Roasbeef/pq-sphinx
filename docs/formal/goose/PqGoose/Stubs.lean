import PqGoose.Code.crypto.hmac
import PqGoose.Code.golang_org.x.crypto.chacha20
import PqGoose.Code.github_com.roasbeef.pq_sphinx.kem
import Perennial.Golang.Theory

/-!
# Packages translated as names only

`Process` calls into `crypto/hmac`, `golang.org/x/crypto/chacha20` and the
`kem` package, none of which Perennial translates. `gen.sh` translates them
with no bodies, so every call into them is a name a proof must take a
contract for. This file gives each the package-initialized state Perennial
requires of an imported package, which is empty (`True`): no proof here reads
their package variables.

The initializers of `chacha20` and `kem` run package variables whose bodies
are not translated (`chacha20`'s `var _ cipher.Stream`, and `kem`'s scheme
values and errors), so their `initialize'.spec` cannot be proved here and is
a hypothesis of the root package's initializer proof. `crypto/hmac` has no
package variables, and its initializer is proved.
-/

set_option linter.unusedSectionVars false

noncomputable section

namespace Perennial

open Iris Iris.BI Iris.ProgramLogic Iris.Std OFE Iris.ProofMode

section wps
variable [GooseExts] [GooseSemantics] [GooseInterp]
variable [go_gctx : GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [sem : go.Semantics]

instance crypto.hmac.isPkgInit_inst : IsPkgInit (IProp GF) pkg_id.crypto.hmac :=
  define_is_pkg_init iprop(True)
instance crypto.hmac.get_isPkgInit_wf_inst : GetIsPkgInitWf (IProp GF) pkg_id.crypto.hmac :=
  build_get_is_pkg_init_wf

instance golang_org.x.crypto.chacha20.isPkgInit_inst :
    IsPkgInit (IProp GF) pkg_id.golang_org.x.crypto.chacha20 :=
  define_is_pkg_init iprop(True)
instance golang_org.x.crypto.chacha20.get_isPkgInit_wf_inst :
    GetIsPkgInitWf (IProp GF) pkg_id.golang_org.x.crypto.chacha20 :=
  build_get_is_pkg_init_wf

instance github_com.roasbeef.pq_sphinx.kem.isPkgInit_inst :
    IsPkgInit (IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem :=
  define_is_pkg_init iprop(True)
instance github_com.roasbeef.pq_sphinx.kem.get_isPkgInit_wf_inst :
    GetIsPkgInitWf (IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem :=
  build_get_is_pkg_init_wf

/-- `crypto/hmac`'s initializer, in the form Perennial states one. -/
abbrev crypto.hmac.initialize'.spec : Prop :=
  ∀ (get_is_pkg_init : GoString → IProp GF),
  GetIsPkgInitProp pkg_id.crypto.hmac get_is_pkg_init →
    {{ ownInitializing get_is_pkg_init }}
      (App (Val crypto.hmac.initialize') (Val #()))
    {{ RET #(); ownInitializing get_is_pkg_init ∗
        isPkgInit (PROP := IProp GF) pkg_id.crypto.hmac }}

/-- `golang.org/x/crypto/chacha20`'s initializer, as a contract. -/
abbrev golang_org.x.crypto.chacha20.initialize'.spec : Prop :=
  ∀ (get_is_pkg_init : GoString → IProp GF),
  GetIsPkgInitProp pkg_id.golang_org.x.crypto.chacha20 get_is_pkg_init →
    {{ ownInitializing get_is_pkg_init }}
      (App (Val golang_org.x.crypto.chacha20.initialize') (Val #()))
    {{ RET #(); ownInitializing get_is_pkg_init ∗
        isPkgInit (PROP := IProp GF) pkg_id.golang_org.x.crypto.chacha20 }}

/-- The `kem` package's initializer, as a contract. -/
abbrev github_com.roasbeef.pq_sphinx.kem.initialize'.spec : Prop :=
  ∀ (get_is_pkg_init : GoString → IProp GF),
  GetIsPkgInitProp pkg_id.github_com.roasbeef.pq_sphinx.kem get_is_pkg_init →
    {{ ownInitializing get_is_pkg_init }}
      (App (Val github_com.roasbeef.pq_sphinx.kem.initialize') (Val #()))
    {{ RET #(); ownInitializing get_is_pkg_init ∗
        isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem }}

/-- `crypto/hmac`'s initializer does nothing. -/
theorem crypto.hmac.wp_initialize' : crypto.hmac.initialize'.spec (GF := GF) (hG := hG) :=
    fun get_is_pkg_init Hinit => by
  wp_start as Hown
  iapply wp_package_init (heq := Hinit.1) $$ [Hown] HΦ
  iframe Hown
  iintro Hown
  wp_auto
  iframe Hown
  is_pkg_init_finish

end wps

end Perennial
