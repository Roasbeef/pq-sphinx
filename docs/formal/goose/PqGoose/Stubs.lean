import PqGoose.Code.crypto.hmac
import PqGoose.Code.golang_org.x.crypto.chacha20
import PqGoose.Code.github_com.roasbeef.pq_sphinx.kem
import Perennial.Proof.errors.Link
import Perennial.Proof.errors.NewVar

/-!
# The three packages translated as types and names

`Process` calls into `crypto/hmac`, `golang.org/x/crypto/chacha20` and the
`kem` package, none of which Perennial translates. `gen.sh` translates their
type definitions and no function bodies, so every call into them is a name a
proof must take a contract for. This file gives each the package-initialized
state Perennial requires of an imported package and proves that each
translated initializer establishes it.

`crypto/hmac` has no package variables. `chacha20` has one, a blank
compile-time interface check, and `kem` has eighteen besides its four errors:
the scheme values and the lattice tables. Those are listed under `skip` in the
Goose configurations, which leaves them out of the translation altogether: a
skipped variable has no Lean name, so nothing here can read it, and its
initializer is not part of the translated one. What is trusted for a skipped
variable is the reason the configuration gives, that running its Go
initializer has no effect a program can see beyond the variable itself.

`kem`'s initialized state keeps its four error variables, each made by
`errors.New` and never written again. `Process` reads `ErrCiphertext`.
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

/-- `crypto/hmac`'s initializer, in the form Perennial states one. -/
abbrev crypto.hmac.initialize'.spec : Prop :=
  ∀ (get_is_pkg_init : GoString → IProp GF),
  GetIsPkgInitProp pkg_id.crypto.hmac get_is_pkg_init →
    {{ ownInitializing get_is_pkg_init }}
      (App (Val crypto.hmac.initialize') (Val #()))
    {{ RET #(); ownInitializing get_is_pkg_init ∗
        isPkgInit (PROP := IProp GF) pkg_id.crypto.hmac }}

/-- `golang.org/x/crypto/chacha20`'s initializer. -/
abbrev golang_org.x.crypto.chacha20.initialize'.spec : Prop :=
  ∀ (get_is_pkg_init : GoString → IProp GF),
  GetIsPkgInitProp pkg_id.golang_org.x.crypto.chacha20 get_is_pkg_init →
    {{ ownInitializing get_is_pkg_init }}
      (App (Val golang_org.x.crypto.chacha20.initialize') (Val #()))
    {{ RET #(); ownInitializing get_is_pkg_init ∗
        isPkgInit (PROP := IProp GF) pkg_id.golang_org.x.crypto.chacha20 }}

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

/-- `chacha20`'s translated initializer does nothing. -/
theorem golang_org.x.crypto.chacha20.wp_initialize' :
    golang_org.x.crypto.chacha20.initialize'.spec (GF := GF) (hG := hG) :=
    fun get_is_pkg_init Hinit => by
  wp_start as Hown
  iapply wp_package_init (heq := Hinit.1) $$ [Hown] HΦ
  iframe Hown
  iintro Hown
  wp_auto
  iframe Hown
  is_pkg_init_finish

namespace github_com.roasbeef.pq_sphinx.kem
variable [package_sem : github_com.roasbeef.pq_sphinx.kem.Assumptions]

/-- The `kem` package's initialized state: each error variable holds its
`errors.New` value. -/
abbrev isInit : IProp GF :=
  iprop(errors.newVar ErrKeyType go!"kem: key belongs to a different scheme" ∗
    errors.newVar ErrSeed go!"kem: invalid seed" ∗
    errors.newVar ErrPublicKey go!"kem: invalid public key" ∗
    errors.newVar ErrCiphertext go!"kem: invalid ciphertext")

instance isPkgInit_inst : IsPkgInit (IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem :=
  define_is_pkg_init isInit
instance get_isPkgInit_wf_inst :
    GetIsPkgInitWf (IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem :=
  build_get_is_pkg_init_wf

theorem isInit_access :
    isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem ⊢ isInit (GF := GF) := by
  with_unfolding_all
    exact isPkgInit_access (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem

/-- `kem.ErrCiphertext` holds `errors.New("kem: invalid ciphertext")`. -/
theorem ErrCiphertext_of_init :
    isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem ⊢
      errors.newVar (GF := GF) ErrCiphertext go!"kem: invalid ciphertext" := by
  iintro Hinit
  ihave Hi := isInit_access $$ Hinit
  icases Hi with ⟨-, -, -, H⟩
  iexact H

/-- The `kem` package's initializer. -/
abbrev initialize'.spec : Prop :=
  ∀ (get_is_pkg_init : GoString → IProp GF),
  GetIsPkgInitProp pkg_id.github_com.roasbeef.pq_sphinx.kem get_is_pkg_init →
    {{ ownInitializing get_is_pkg_init }}
      (App (Val initialize') (Val #()))
    {{ RET #(); ownInitializing get_is_pkg_init ∗
        isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx.kem }}

theorem initialize'.wp_proof
    (wp_errors_initialize : errors.initialize'.spec (GF := GF) (hG := hG)) :
    initialize'.spec (GF := GF) (hG := hG) := fun get_is_pkg_init Hinit => by
  wp_start as Hown
  iapply wp_package_init (heq := Hinit.1) $$ [Hown] HΦ
  iframe Hown
  iintro Hown
  wp_auto
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrCiphertext go.error as H4
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrPublicKey go.error as H3
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrSeed go.error as H2
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrKeyType go.error as H1
  wp_apply wp_errors_initialize _ Hinit.2.1 $$ Hown as ⟨Hown, #Herr⟩
  iapply wp_fupd
  wp_apply errors.wp_New_errorString as %x1 #E1
  wp_apply errors.wp_New_errorString as %x2 #E2
  wp_apply errors.wp_New_errorString as %x3 #E3
  wp_apply errors.wp_New_errorString as %x4 #E4
  ipersist H1
  ipersist H2
  ipersist H3
  ipersist H4
  imodintro
  iframe Hown
  is_pkg_init_finish
  isplitr
  · itrivial
  imodintro
  iunfold isInit
  isplitr
  · iunfold errors.newVar; iexists _; iframe H1 E1
  isplitr
  · iunfold errors.newVar; iexists _; iframe H2 E2
  isplitr
  · iunfold errors.newVar; iexists _; iframe H3 E3
  · iunfold errors.newVar; iexists _; iframe H4 E4

/-- The `kem` initializer's spec, from Perennial's proof of `errors`
initialization. -/
theorem wp_initialize' [HasExt reflectExt] : initialize'.spec (GF := GF) (hG := hG) :=
  initialize'.wp_proof errors.wp_initialize'

end github_com.roasbeef.pq_sphinx.kem

end wps

end Perennial
