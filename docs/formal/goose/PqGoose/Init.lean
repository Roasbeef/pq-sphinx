import PqGoose.Code.github_com.roasbeef.pq_sphinx
import Perennial.Proof.encoding.binary.Link
import Perennial.Proof.errors.Link
import Perennial.Proof.errors.NewVar
import Perennial.Proof.fmt.Link
import Perennial.Proof.sync.Link
import PqGoose.Stubs

/-!
# The package's initialized state

Goose models a Go package's variables as globals that the package's
initializer allocates and stores. A spec about a function that reads one of
them takes `isPkgInit` of the package as a precondition, and this file says
what that predicate holds (`isInit`) and proves that the translated
initializer establishes it (`initialize'.wp_proof`). That is how Perennial's
own packages do it (`Perennial/Proof/encoding/binary/initialize.lean`), and
this file follows them.

The package imports `crypto/hmac`, `golang.org/x/crypto/chacha20` and the
`kem` package, which are translated as types and names, and `fmt` and `sync`,
which Perennial translates. The initializer runs all of theirs, and
`PqGoose/Stubs.lean` and Perennial prove each, so `wp_initialize'` has the
hypotheses it had before `Process` was translated.

The ten error variables are made by `errors.New` and never written again, so
`isInit` keeps `errors.newVar` of each: the global holds a fixed
`*errorString` whose `Error()` returns the message.
-/

set_option linter.unusedSectionVars false

noncomputable section

namespace Perennial

open Iris Iris.BI Iris.ProgramLogic Iris.Std OFE Iris.ProofMode

namespace github_com.roasbeef.pq_sphinx

section wps
variable [GooseExts] [GooseSemantics] [GooseInterp]
variable [go_gctx : GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [sem : go.Semantics]
variable [package_sem : github_com.roasbeef.pq_sphinx.Assumptions]

/-- The package-initialized state: each error variable holds its
`errors.New` value. -/
abbrev isInit : IProp GF :=
  iprop(errors.newVar errBigSize go!"pqsphinx: invalid BigSize" ∗
    errors.newVar ErrFailureSize go!"pqsphinx: wrong failure message size" ∗
    errors.newVar ErrFailureOrigin go!"pqsphinx: failure message matches no hop" ∗
    errors.newVar ErrRoute go!"pqsphinx: invalid route" ∗
    errors.newVar ErrPacketSize go!"pqsphinx: wrong packet size" ∗
    errors.newVar ErrVersion go!"pqsphinx: unknown packet version" ∗
    errors.newVar ErrParams go!"pqsphinx: invalid parameters" ∗
    errors.newVar ErrHMAC go!"pqsphinx: packet HMAC mismatch" ∗
    errors.newVar ErrFrame go!"pqsphinx: malformed hop frame" ∗
    errors.newVar ErrReplay go!"pqsphinx: replayed packet")

instance isPkgInit_inst : IsPkgInit (IProp GF) pkg_id.github_com.roasbeef.pq_sphinx :=
  define_is_pkg_init isInit
instance get_isPkgInit_wf_inst :
    GetIsPkgInitWf (IProp GF) pkg_id.github_com.roasbeef.pq_sphinx :=
  build_get_is_pkg_init_wf

theorem isInit_access :
    isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ⊢ isInit (GF := GF) := by
  with_unfolding_all exact isPkgInit_access (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx

/-- `errBigSize` holds `errors.New("pqsphinx: invalid BigSize")`. -/
theorem errBigSize_of_init :
    isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx ⊢
      errors.newVar (GF := GF) errBigSize go!"pqsphinx: invalid BigSize" := by
  iintro Hinit
  ihave Hi := isInit_access $$ Hinit
  icases Hi with ⟨H, -⟩
  iexact H

/-- The initializer's spec, in the form Perennial's packages state it. -/
abbrev initialize'.spec : Prop :=
  ∀ (get_is_pkg_init : GoString → IProp GF),
  GetIsPkgInitProp pkg_id.github_com.roasbeef.pq_sphinx get_is_pkg_init →
    {{ ownInitializing get_is_pkg_init }}
      (App (Val initialize') (Val #()))
    {{ RET #(); ownInitializing get_is_pkg_init ∗
        isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx }}

theorem initialize'.wp_proof
    (wp_hmac_initialize : crypto.hmac.initialize'.spec (GF := GF) (hG := hG))
    (wp_binary_initialize : encoding.binary.initialize'.spec (GF := GF) (hG := hG))
    (wp_errors_initialize : errors.initialize'.spec (GF := GF) (hG := hG))
    (wp_chacha20_initialize : golang_org.x.crypto.chacha20.initialize'.spec (GF := GF) (hG := hG))
    (wp_fmt_initialize : fmt.initialize'.spec (GF := GF) (hG := hG))
    (wp_kem_initialize :
      github_com.roasbeef.pq_sphinx.kem.initialize'.spec (GF := GF) (hG := hG))
    (wp_sync_initialize : sync.initialize'.spec (GF := GF) (hG := hG)) :
    initialize'.spec (GF := GF) (hG := hG) := fun get_is_pkg_init Hinit => by
  wp_start as Hown
  iapply wp_package_init (heq := Hinit.1) $$ [Hown] HΦ
  iframe Hown
  iintro Hown
  wp_auto
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrReplay go.error as H10
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrFrame go.error as H9
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrHMAC go.error as H8
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrParams go.error as H7
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrVersion go.error as H6
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrPacketSize go.error as H5
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrRoute go.error as H4
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrFailureOrigin go.error as H3
  wp_apply wp_GlobalAlloc (V := GoInterface) ErrFailureSize go.error as H2
  wp_apply wp_GlobalAlloc (V := GoInterface) errBigSize go.error as H1
  wp_apply wp_sync_initialize _ Hinit.2.2.2.2.2.2.2.1 $$ Hown as ⟨Hown, #Hsync⟩
  wp_apply wp_kem_initialize _ Hinit.2.2.2.2.2.2.1 $$ Hown as ⟨Hown, #Hkem⟩
  wp_apply wp_fmt_initialize _ Hinit.2.2.2.2.2.1 $$ Hown as ⟨Hown, #Hfmt⟩
  wp_apply wp_chacha20_initialize _ Hinit.2.2.2.2.1 $$ Hown as ⟨Hown, #Hcha⟩
  wp_apply wp_errors_initialize _ Hinit.2.2.2.1 $$ Hown as ⟨Hown, #Herr⟩
  wp_apply wp_binary_initialize _ Hinit.2.2.1 $$ Hown as ⟨Hown, #Hbin⟩
  wp_apply wp_hmac_initialize _ Hinit.2.1 $$ Hown as ⟨Hown, #Hhmac⟩
  iapply wp_fupd
  wp_apply errors.wp_New_errorString as %x1 #E1
  wp_apply errors.wp_New_errorString as %x2 #E2
  wp_apply errors.wp_New_errorString as %x3 #E3
  wp_apply errors.wp_New_errorString as %x4 #E4
  wp_apply errors.wp_New_errorString as %x5 #E5
  wp_apply errors.wp_New_errorString as %x6 #E6
  wp_apply errors.wp_New_errorString as %x7 #E7
  wp_apply errors.wp_New_errorString as %x8 #E8
  wp_apply errors.wp_New_errorString as %x9 #E9
  wp_apply errors.wp_New_errorString as %x10 #E10
  ipersist H1
  ipersist H2
  ipersist H3
  ipersist H4
  ipersist H5
  ipersist H6
  ipersist H7
  ipersist H8
  ipersist H9
  ipersist H10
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
  isplitr
  · iunfold errors.newVar; iexists _; iframe H4 E4
  isplitr
  · iunfold errors.newVar; iexists _; iframe H5 E5
  isplitr
  · iunfold errors.newVar; iexists _; iframe H6 E6
  isplitr
  · iunfold errors.newVar; iexists _; iframe H7 E7
  isplitr
  · iunfold errors.newVar; iexists _; iframe H8 E8
  isplitr
  · iunfold errors.newVar; iexists _; iframe H9 E9
  · iunfold errors.newVar; iexists _; iframe H10 E10

/-- The initializer's spec, from Perennial's proofs of `encoding/binary`,
`errors`, `fmt` and `sync` initialization and the proofs in
`PqGoose/Stubs.lean` for `crypto/hmac`, `chacha20` and `kem`. -/
theorem wp_initialize' [HasExt reflectExt] : initialize'.spec (GF := GF) (hG := hG) :=
  initialize'.wp_proof crypto.hmac.wp_initialize' encoding.binary.wp_initialize'
    errors.wp_initialize' golang_org.x.crypto.chacha20.wp_initialize' fmt.wp_initialize'
    github_com.roasbeef.pq_sphinx.kem.wp_initialize' sync.wp_initialize'

end wps

end github_com.roasbeef.pq_sphinx

end Perennial
