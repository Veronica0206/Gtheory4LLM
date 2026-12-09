# Gtheory4LLM 1.0.2 CRAN submission record

This version changes the layout of the `Description` field in `DESCRIPTION`
and nothing else. R's reference manual prints that field line by line, with
every space kept and the right side ragged. The field is now broken by printed
width and padded with spaces between words, so that the first page of the
manual prints the paragraph flush on both sides. The field reads the same as
in 1.0.1 once white space is collapsed. The package code, the tests and the
data are those of 1.0.1.

CRAN published 1.0.1 on December 8, 2026, and this version follows it within
seven days, so R's incoming check reports `Days since last update`. The
package checks record that one NOTE under the maintainer's early-update reason
and fail on any other finding.

## Exact archive

- File: `Gtheory4LLM_1.0.2.tar.gz`
- Size: 812,221 bytes
- SHA-256: `b5fd159cfb57f50e26074261bd5917abad7f2dcd36bd483b66235e68d5395c45`
- Source: `f63e1617a260658ceac36e3c24d3c662e0ae9b20`
- Built with R 4.6.2 and adopted unchanged from the checked candidate in
  <https://github.com/Veronica0206/Gtheory4LLM/actions/runs/48216247018>.

Three of the archive's 156 files differ from the 1.0.1 archive: `DESCRIPTION`,
`NEWS.md` and `README.md`. The other 153, the built vignettes among them, are
byte-identical. The `Description` field in the archive is byte-identical to
the source.

## Checks of those exact bytes

Every job of that run recorded the size, SHA-256 and source commit above.

- Linux x86-64, R-devel 4.7.0 (2026-12-07 r91041), and macOS arm64 and
  Windows with R 4.6.2: `R CMD check --as-cran` reported **0 errors,
  0 warnings and 1 NOTE**, "Days since last update: 1", recorded under the
  early-update reason. The CRAN incoming feasibility check reported nothing
  else. Examples, the 54 installed test files at CRAN size, vignettes, and the
  PDF and HTML manuals passed. The Windows check step took 365 seconds.
- The reference manual built by the R-devel check prints the `Description`
  paragraph in 24 lines on letter paper; the 23 full lines end within 2.5 pt
  of one another.
- Linux R-devel without long double (2026-10-03 r90638): full
  `R CMD check --no-stop-on-test-error` returned `Status: OK`, and all 54
  files passed in the separate installed-test sweep. Reference BLAS probes
  passed before and after testing. This check did not use `--as-cran`.
- Linux arm64 (Ubuntu 26.04, R 4.6.2), in the container of CRAN's arm64
  checks: the 54 installed test files ran at CRAN size and the check returned
  `Status: OK`.
- Valgrind on x86-64, R-devel (2026-12-07 r91041): the two targeted test files
  passed, each with zero Memcheck errors.
- Source runs on the same commit: 79 of 79 full numerical stages, and 47 of 47
  compatibility stages on each of macOS, Windows and minimum-supported R 4.5.0.

Local preparation on macOS arm64 with R 4.5.3 adopted the archive unchanged
and built the reference manual with its overfull-box gate. The source
validation scope passed all 78 stages, including 71 R source tests and a build
and `--as-cran` check of the source with 0 errors, 0 warnings and 1 NOTE,
"Days since last update: 0", recorded under the early-update reason.

## Check time on Windows R-devel

[win-builder](https://win-builder.r-project.org/fB9eL0bDZa0W/)'s Windows
R-devel r90926 check of the selected archive on 2026-12-09 returned
`Status: 1 NOTE`: the incoming check's `Days since last update: 1` and nothing
else. The check took 377 seconds, with 17 seconds reported separately for
installation, and the 54 test files ran in 180 seconds.

## CRAN state and reverse dependencies

Read on December 9, 2026 at 03:37 UTC: CRAN carries 1.0.1. All thirteen
regular check flavors are OK, four of them on 1.0.1 and nine still on 1.0.0,
and the check page lists no additional issues. No CRAN package names
Gtheory4LLM in a dependency field.

# Gtheory4LLM 1.0.1 CRAN submission record

CRAN published 1.0.1 on December 8, 2026 at 17:30:09 UTC. The selected
archive was uploaded through CRAN's submission form at 13:46 UTC that day
and confirmed by the maintainer. CRAN's distributed
`Gtheory4LLM_1.0.1.tar.gz` is 824,019 bytes with SHA-256
`4972b4ab63ce5821bc3660a4d7f5f3e93e453e7786a76a729a94aad1ca209adb`: the
selected archive with `Repository: CRAN` and
`Date/Publication: 2026-12-08 17:30:09 UTC` added to DESCRIPTION and an `MD5`
file added. Every other file is byte-identical, and all 156 MD5 entries verify.

CRAN asked for the "Additional issues" shown on the 1.0.0 check page to be
corrected before 2027-01-11. All thirteen regular check flavors of 1.0.0 are
OK. Both failures occurred in the package's discrete engine. The records below
distinguish the selected archive from the initial 1.0.1 candidate.

## Exact archive

- File: `Gtheory4LLM_1.0.1.tar.gz`
- Size: 812,078 bytes
- SHA-256: `ca8363b61bcd8420d2e2782e00888f1df9e77af612f303fbf5ee05ec79e0726b`
- Source: `0fbeb4b5d04b6682a803a598b5556569fa325a27`
- Built with R 4.6.2 and adopted unchanged from the checked candidate in
  <https://github.com/Veronica0206/Gtheory4LLM/actions/runs/47953175372>.

## Checks of those exact bytes

Every job of that run recorded the size, SHA-256 and source commit above.

- Linux x86-64, R-devel 4.7.0 (2026-12-05 r91033), and macOS arm64 and
  Windows with R 4.6.2: `R CMD check --as-cran` reported **0 errors,
  0 warnings and 0 notes**, including the CRAN incoming feasibility check,
  examples, the 54 installed test files at CRAN size, vignettes, and the PDF
  and HTML manuals. The Windows check took 370 seconds.
- Linux R-devel without long double (2026-10-03 r90638): full
  `R CMD check --no-stop-on-test-error` returned `Status: OK`, including
  vignettes and the PDF manual, and all 54 files passed in the separate
  installed-test sweep, which runs every check with `NOT_CRAN=true`.
  Reference BLAS probes passed before and after testing. This check did not
  use `--as-cran`.
- Linux arm64 (Ubuntu 26.04, R 4.6.2, OpenMx 2.23.3), in the container of
  CRAN's arm64 checks: the [arm64 check](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/47953175372/job/147097619439)
  ran the 54 installed test files at CRAN size and returned `Status: OK`.
  The ordinal smoke fit's tight attempt kept status 52 after 21 usable
  evaluations, with zero parameter movement and objective reduction. The rule
  counted it as complete, the fit was accepted, and its -2 log-likelihood
  agreed with the closed form within 1.42e-14.
- x86-64 valgrind (Memcheck 3.22.0, R-devel r91033): the
  [valgrind job](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/47953175372/job/147097619419)
  measured a relative difference of 2.22e-16 between the parsed literal and
  the installed constant under valgrind, and none natively.
  `tests/package-discrete-backend.R` and `tests/package-discrete-safety.R`
  both passed, each with zero Memcheck errors.

The hosted source runs on the same commit are separate:
[79/79 full numerical stages](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/47953175304)
and [47/47 compatibility stages](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/47953175531)
on each of macOS, Windows and minimum-supported R 4.5.0. The selected archive
is identified above; other workflow builds are not substituted for it.

Local preparation on macOS arm64 with R 4.5.3 adopted the archive unchanged
and built the reference manual with its overfull-box gate. The source
validation scope passed all 78 stages, including 71 R source tests and a build
and `--as-cran` check of the source with 0 errors, 0 warnings and 0 notes.

## CRAN state and reverse dependencies

The official package and check pages and PACKAGES.gz were read on 2026-12-08
at 01:05 UTC. CRAN listed 1.0.0, published 2026-11-01, with all thirteen check
flavors OK and the two additional issues, linux-arm64 and valgrindExtra. The
index contained 25,954 package records; none listed Gtheory4LLM in Depends,
Imports, LinkingTo, Suggests or Enhances.

## The two additional issues and their corrections

- **valgrindExtra** (R-devel r91013, x86-64 Fedora, run of 2026-12-01):
  `tests/package-discrete-backend.R` stopped at an exact comparison of the
  conditional-mode penalty with the literal `1e100`. R's parser accumulates a
  decimal literal in long double. The x86-64 candidate job measured
  `0x1.249ad2594c37dp+332` with a 64-bit significand, the constant of a
  natively installed package, and `0x1.249ad2594c37ep+332` with the 53-bit
  significand valgrind provides, the value the test file's literal takes when
  the file is parsed under valgrind. The test now compares the ratio to one.
  No other shipped test compares a parsed literal of this size exactly, and
  the other 53 test files passed in that valgrind run. The valgrind check
  recorded below for the first 1.0.0 upload ran on aarch64, where long double
  is not the x87 extended type, so it could not show this.
- **linux-arm64** (R 4.6.2, Ubuntu 26.04, run of 2026-11-29):
  `tests/package-smoke.R` required numerical acceptance of an ordinal fit with
  fixed zero covariance, and the fit was refused. The check stopped there, so
  the ten later test files did not run. The mechanism was reproduced with the
  released archive on macOS arm64 by reordering that test's 48 rows: 50 of 300
  binary, 28 of 300 ordinal and 3 of 300 nominal fits were refused, every one
  because a tight L-BFGS-B attempt that started within rounding of the optimum
  ended at its start with status 52 after 21 evaluations, and all 903 fits
  (the three original orders included) matched the closed-form -2
  log-likelihood within 1.1e-13. A tight attempt of this kind now counts as
  complete when every evaluation in it was usable and none lowered the
  objective beyond the attempt's relative-reduction tolerance; NEWS.md states
  the rule and what it leaves unchanged. With the rule, none of the 900
  reordered fits is refused. The Linux arm64 candidate job also reproduced the
  ordinal status 52 at the solution. The hardened rule requires the specific
  abnormal line-search message and a trial beyond the initial evaluation.

## Hosted checks of the initial 1.0.1 candidate

The [candidate workflow](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/47368372768)
tested the source tree of PR head `0fccccea` at merge-test commit `1dc46748`.
Its 794,201-byte tarball had SHA-256
`71d715c6361ebb6a5c2d4277c7c96968fc2dd13f3c8cb7df7867a5faa6bad98b`.

- Linux R-devel, macOS release and Windows release completed
  `R CMD check --as-cran` on that archive with `Status: OK`.
- Linux arm64 ran all 54 installed test files using R 4.6.2 and OpenMx 2.23.3.
  The ordinal tight attempt kept status 52 after 21 usable evaluations, with
  zero parameter movement and objective reduction. The independent restart
  returned status 0, and the deviance agreed with its analytical value within
  1.42e-14. The [arm64 check](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/47368372768/job/145172628907)
  returned `Status: OK`.
- The [x86-64 Valgrind job](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/47368372768/job/145172628943)
  measured a relative difference of 2.22e-16 between the parsed literal and
  the installed constant. The targeted backend and safety tests both passed
  and each reported zero Memcheck errors.

## Local checks of the initial 1.0.1 source, macOS arm64, R 4.5.3

Run on December 4, 2026 on the source of this version, on one core unless
stated. They are checks of the source, not of a submission archive.

- All 54 installed test files passed at CRAN size (`NOT_CRAN` unset) in 98
  seconds.
- None of the 900 reordered smoke fits was refused. The 81 fits that 1.0.0
  refused were accepted with status 52 kept in their records, and the -2
  log-likelihood varied by at most 1.3e-13 across row orders.
- With every conditional negative log-likelihood moved by -1, 0 or +1 unit in
  the last place under six seeds, all 54 installed test files passed under
  each seed (two cores). The released 1.0.0 failed `tests/package-preflight.R`
  under two of those seeds.
- Five weakened variants of the stall rule each made
  `tests/package-discrete-safety.R` fail.
- `R CMD check` of a locally staged `Gtheory4LLM_1.0.1.tar.gz`, with its
  tests excluded because they ran separately as above, ended with
  `Status: OK`.

## Follow-up review fixes

The follow-up commit tightens the status-52 rule and makes a positive Memcheck
count fail the workflow. It also addresses formula-based data retention, outcome
validation, lme4 report provenance and seeded Box-Muller RNG restoration. Four
later commits complete these fixes. The first accepts an outcome column that
holds one value per row under a `dim` attribute, as 1.0.0 did. The second
removes caller data from the call a preflight report records, keeps a quoted
formula call refittable, and restores the caller's generator under the legacy
`Rounding` sampler. The third writes the warm start of a discrete fit's
bootstrap in the covariance coordinates its refit controls select; 1.0.0
passed it on in the fit's own coordinates, which stopped every refit when the
two coordinate systems name their parameters differently. The fourth holds
that start, in log-Cholesky coordinates, at the lower bound the refit controls
declare for the coordinate instead of the default bound. The selected archive
contains all five. The hosted results, archive digest and local checks of the
two preceding sections apply to the initial candidate.

## Check time on Windows R-devel

A candidate archive built from `9ace0fa`, 805,728 bytes with SHA-256
`446c3a840d625a10d192f798f08c93a8449854d2d516dc8a137d0e7801e8fd5c`, passed
[win-builder](https://win-builder.r-project.org/sMFbwIvQ6gDi/)'s Windows
R-devel r90926 check on 2026-12-07 with `Status: OK`. The check took 844
seconds, with 24 seconds reported separately for installation, and all 54 test
files ran in 580 seconds. CRAN allows ten minutes, so that archive is not
submitted. The same service checked the 1.0.0 resubmission in 580 seconds on
2026-11-01, with 398 seconds of tests; each phase of the December check ran
1.2 to 1.7 times slower, and CRAN's own Windows R-devel check of 1.0.0 took
793 seconds when its results page was read on 2026-12-07.

The tests were then reduced at CRAN size. Without `NOT_CRAN=true`, eleven
installed test files announce one skip and stop, `tests/package-bootstrap.R`
runs one five-replicate bootstrap and its repeat, and nine further files skip
their longer comparisons. The other 33 files are unchanged, among them
`tests/package-discrete-backend.R` and `tests/package-discrete-safety.R`,
which hold the checks for the two additional issues. On macOS arm64 with
R 4.5.3 and one core, the 54 files took 42 seconds at CRAN size after the
change and 107 seconds before it. With `NOT_CRAN=true` all 54 files passed and
each file's output was identical to its output before the change. The package
code is unchanged.

The archive selected for submission passed
[win-builder](https://win-builder.r-project.org/3gKUhz20IjZ3/)'s Windows
R-devel r90926 check on 2026-12-08 with `Status: OK`. The check took 512
seconds, with 25 seconds reported separately for installation, and the 54
test files ran in 243 seconds.

# Gtheory4LLM 1.0.0 CRAN resubmission record

## November 1, 2026 — response to the incoming check-time NOTE

CRAN returned the first 1.0.0 upload because the Windows R-devel incoming
check took 15 minutes against a 10-minute limit. Both the Windows and Debian
check logs ended with `Status: OK`. The Windows test phase accounted for
12 minutes. The revised package runs all 54 installed test files in its
ordinary check. Seven files reserve longer comparisons for `NOT_CRAN=true`,
which the package's full validation and Linux no-long-double jobs set.

The selected `Gtheory4LLM_1.0.0.tar.gz` for [`v1.0.0-resubmission`](https://github.com/Veronica0206/Gtheory4LLM/releases/tag/v1.0.0-resubmission)
is 789,922 bytes. Its SHA-256 is
`3ddcee65f3a06450429112fc3753edb64778745668f9bc728b37a3969a8d345a`.
The [candidate workflow](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/41340031849)
built it from commit `93f01d8d028c4b51d0681117246657872a2b1a37`.
The merged source at `ed865dd` has the same Git tree.

- Windows R-devel r90820 via [win-builder](https://win-builder.r-project.org/Ab8p4GqjtRO9/)
  returned `Status: OK`. The check took 580 seconds, with 14 seconds reported
  separately for installation. All 54 test files ran in 398 seconds.
- Linux R-devel, Windows R 4.6.2 and macOS R 4.6.2 each passed
  `R CMD check --as-cran` on this archive with zero errors, warnings or
  notes. On Linux R-devel without long double, the full-mode package check
  passed and the separate installed-test sweep passed 54/54 files.
- After both fixes merged, a fresh local macOS arm64 R 4.5.3
  `R CMD check --as-cran --timings` on the saved archive passed all 54
  test files with zero errors, warnings or notes.

The selected archive also protects both dimension attributes in
`gt_selected_contractions()` and skips the forked two-core bootstrap
comparison when valgrind's preload library is present. The instrumented
rchk and valgrind records below identify the earlier archive and patched
library on which those checks ran.

CRAN published 1.0.0 on November 1, 2026 at 23:20:21 UTC, about thirty minutes
after the selected archive was uploaded. CRAN's distributed
`Gtheory4LLM_1.0.0.tar.gz` is 799,884 bytes with SHA-256
`5ea7dad7b1bedb209488875bd0986f0aedf88f429ad6e9c6f2ca63daa7a44f51`: the
selected archive with `Repository: CRAN` and
`Date/Publication: 2026-11-01 23:20:21 UTC` added to DESCRIPTION and an `MD5`
file added. Every other file is byte-identical, and all 152 MD5 entries verify.

## Historical record of the first 1.0.0 upload

The October 31 GitHub release `v1.0.0` supplied the archive for the first
CRAN upload on November 1. The records below describe that archive.

### First upload archive

- File: `Gtheory4LLM_1.0.0.tar.gz`
- Size: 787,881 bytes
- SHA-256: `d1328dac216d664c3c9ce4577ef26f354e88d1d6a4edf3e6a9c75d483929083c`
- Source: `c9276e0ea21a740b88bbbac3bd1442e6b1731050`
- Built with R 4.6.2 and adopted unchanged from the checked candidate in
  <https://github.com/Veronica0206/Gtheory4LLM/actions/runs/41164084964>.

### Checks of the first upload

All checks below reported **0 errors, 0 warnings and 0 notes**:

- Linux, R-devel 4.7.0: `R CMD check --as-cran`, including remote CRAN
  incoming checks, examples, all 54 installed tests, vignettes, PDF and HTML manuals.
- macOS and Windows, R 4.6.2: the same `--as-cran` archive check and manuals.
- Local macOS, R 4.5.3: the same `--as-cran` archive check and manuals.
- Linux R-devel without long double (2026-10-03 r90638): full
  `R CMD check --no-stop-on-test-error`, including vignettes and PDF manual,
  followed by a separate 54/54 installed-test sweep. Reference BLAS probes
  passed before and after testing. This check did not use `--as-cran`.

The hosted source runs are separate: 79/79 full numerical stages, including
71 R source tests, and 47/47 compatibility stages on each of macOS, Windows
and minimum-supported R 4.5.0. They passed on the PR #117 test tree, which
is identical to the recorded source commit. The selected archive is identified
above; other workflow builds are not substituted for it. No separate external
system-clock verification is claimed.

### Memory checks of the first upload

Run on 2026-10-31 and 2026-11-01 on the archive above (SHA-256
`d1328dac216d664c3c9ce4577ef26f354e88d1d6a4edf3e6a9c75d483929083c`), unchanged.
The full record (environment, scripts, logs and .Rout files) is kept with the
release records outside the repository.

- rchk (kalibera/rchk, R-devel r89293, LLVM 14; bcheck, maacheck, fficheck):
  fficheck and maacheck report no issue. bcheck reports one `[UP]` in
  `gt_selected_contractions` (`src/gt_selected_inverse.c:218`): the dim attribute
  of the `.Call` argument `ids` is held unprotected across a second
  `Rf_getAttrib(, R_DimSymbol)`. The argument is protected by the evaluator for
  the duration of the call and the dim lookup does not allocate, so the object
  cannot be collected; the flag is conservative. A separately patched library
  protected both dim lookups and read the design width before unprotecting,
  with the same checks and messages. bcheck reported no package finding on
  that patched library.
- valgrind (memcheck 3.22.0; R 4.5.2 built with
  `--with-valgrind-instrumentation=2`, aarch64 Ubuntu 24.04, one numerical
  thread; `--leak-check=full --track-origins=yes`): `R CMD check --use-valgrind`
  on the archive, Status OK with all 54 tests, the examples and both vignettes,
  plus the tangled vignette code run separately under valgrind. No error block
  or leak record in any output has a frame in `Gtheory4LLM.so`. The records
  present are the memcpy overlap in R's PORT routines (`dl7itv_`, `portsrc.f`,
  reached through `nlminb`), one CHOLMOD allocation inside the Matrix package,
  and the glibc start-up blocks (setenv, loader and thread-local storage) that
  every process reports as possibly lost when `__libc_freeres` is not run.
- Valgrind caveat: with valgrind's default `--run-libc-freeres=yes`,
  `tests/package-bootstrap.R` stops with a parse error after its forked
  two-core comparison (`parallel::mclapply`, `cores = 2`). Valgrind runs glibc's
  `__libc_freeres` at each forked child's exit; its stream cleanup rewinds the
  file offset the children share with the parent on the script that
  `R CMD BATCH` is reading, and the parent parses spliced text. Valgrind's
  summary for the parent process reports 0 errors at that point. The test
  passes natively and under valgrind with `--run-libc-freeres=no`, which the
  Status OK run above used.

### Changes and review corrections before the first upload

Since CRAN 0.5.0, this release adds the formula interface and conventional
model methods, a bounded lme4 Gaussian route, sparse categorical fitting,
optional analytic Laplace gradients, conditional-information intervals,
object-bootstrap percentile/BCa intervals, and categorical simulation/planning.
The compiled component is one registered C source file, without C++, Fortran,
OpenMP or external system libraries. R >= 4.5.0 is required.

Submission review corrected bootstrap data/model association, nominal-gradient
tail arithmetic, and the exact numeric identifier representation used to verify
bootstrap data. Identity format 2 is independent of display options. Fits that
retained observations can derive the new identity; older digest-only fits must
be refitted, and format-1 bootstrap objects must be regenerated. The workflow
inventory also handles comment-only YAML lines without omitting required jobs.
All nine live branch-protection contexts remain enforced.

Discrete fitting remains first-order Laplace. Conditional intervals omit
uncertainty in held matrices and their selection. Historical bootstrap pilots
showed undercoverage; no general coverage claim is made. The scoped native
examples are two ordinal drug efficacy/safety outcomes and three binary
mental-health groups. Four accepted full-data fits on October 29 belong to
the withdrawn `403aa86` archive, not the corrected archive above. The numerical
solvers and C source are unchanged by these identity/bootstrap repairs, but no
fresh full-data replay of the corrected archive is claimed. Broader four-aspect
and six-flag joint models remain outside the qualified examples.

### CRAN state and reverse dependencies before the first upload

The official package/check pages and PACKAGES.gz were read on 2026-10-31 at
02:35 UTC. CRAN listed 0.5.0, published 2026-10-11, with all thirteen check
flavors OK and no Additional issues section. The index contained 25,621 package
records; none listed Gtheory4LLM in Depends, Imports, LinkingTo, Suggests or
Enhances. This describes the listed version and does not assert CRAN acceptance
of 1.0.0 or administrative closure of previous correspondence.

## Historical records

The following source and submission records are preserved as dated historical
evidence. Their versions, scope and checks do not describe the 1.0.0 candidate.

## Compiled code, for the next submission draft

Development since 0.6.0 adds the package's first compiled code. These facts
describe the source; they are not check results, and the next submission draft
records its own evidence.

- One C file, `src/gt_selected_inverse.c`, with no C++, Fortran, OpenMP or
  external library; it includes R's headers and the standard C headers
  `float.h`, `math.h`, `string.h` and `stdint.h`.
- Five routines are registered through `R_registerRoutines()` and reached
  only by `.Call` symbols; `R_useDynamicSymbols(FALSE)` and
  `R_forceSymbols(TRUE)` are set, and `NAMESPACE` uses
  `useDynLib(Gtheory4LLM, .registration = TRUE)`.
- Every input is validated in C (types, lengths, a lower-triangular sparse
  factor with sorted row indices, positive finite pivots), and declared caps on
  dimension, fill, recurrence work, queries, observations, local width, latent
  dimension and contraction work are checked before any allocation. Errors go
  through `Rf_error()`; no routine exits or prints.
- Accumulation uses `long double` where the platform provides it and is
  correct in double where it does not: the R-devel job without long double
  runs the compiled tests, and the macOS (53-bit) and aarch64 Linux (113-bit)
  results agree within 1e-11 on the native fixed-point checks.
- During development the compiled tests also ran under
  `-fsanitize=undefined -fno-sanitize-recover=all` on Linux without a report.

## Gtheory4LLM 0.6.0 — submission draft, not submitted

This draft records qualification as of 2026-10-20 21:00 America/New_York
(2026-10-21 01:00 UTC), before publication or CRAN submission, for the integrated
Model Interface source
`352468d11ee7d09d7b0fba3e97cdf167dd6a75e7`. It adds formula-based fitting and
preflight, conventional model classes/methods, an independently checked lme4
Gaussian engine, and fixed-parameter Laplace approximation checks. NEWS.md
describes the changes and documented limits. Public sparse categorical fitting, categorical
uncertainty, and expanded categorical planning remain future work.

### Selected archive and completed checks

- Archive: `Gtheory4LLM_0.6.0.tar.gz`, 570,725 bytes.
- SHA-256: `d9a592b7b40b73dab9b6d051b4abbe2eff5cf54b1a22d15c58c7ec1d46aef5bd`.
- [Candidate workflow](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/39521861542):
  built with R 4.6.1; ordinary Linux R-devel 4.7.0 (2026-10-18 r90707)
  `R CMD check --as-cran` completed with **0 errors, 0 warnings, 0 notes**, with
  the PDF manual and all 33 packaged tests checked. The archive is adopted
  unchanged.
- The same candidate run's Linux x86-64/Ubuntu 22.04 noLD job used R-devel
  (2026-10-03 r90638), with long double verified absent and reference
  BLAS/LAPACK on AMD EPYC 7763. `R CMD check --no-stop-on-test-error` of the
  **same archive** completed with **0 errors, 0 warnings, 0 notes**, the PDF
  manual and all **33 packaged tests** passed, and the separate installed-test
  loop passed **33/33**. Reference-library probes at setup, with dependencies
  loaded, and after all tests each passed **80/80 native solves**. Retained
  identity records match the source commit, size, and SHA-256 above.
- [Full locked validation](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/39521861801):
  **32/32 stages** at the integrated source.
- [Compatibility](https://github.com/Veronica0206/Gtheory4LLM/actions/runs/39521861768):
  **20/20 stages per platform** on Windows/R release, macOS/R release, and
  Ubuntu 22.04/R 4.5.0. These are source qualification with per-platform bundles.
- Local macOS arm64/R 4.5.3 full locked validation passed **32/32 stages**.
  The locally rebuilt source archive's `--no-manual --as-cran` check reported
  **0 errors, 0 warnings, 0 notes**; the manual was checked separately. The
  selected archive also passed fresh-library installation/smoke and source
  correspondence checks. Local remote incoming and external system-clock
  checks were disabled (`_R_CHECK_CRAN_INCOMING_REMOTE_=false`,
  `_R_CHECK_SYSTEM_CLOCK_=false`). Hosted ordinary R-devel provides remote
  incoming evidence for the selected archive. No external-clock verification
  is claimed.

### Pending before submission

The ordinary/noLD evidence for the selected archive has been independently
audited. Earlier PR evidence belongs to synthetic merge
`9f7ff6239bfd7a2f7958869ce97f50cf2dcb6a92` and remains a distinct historical
candidate; it is not substituted for the source/archive above.

At the dated qualification checkpoint, publication metadata/tag checks and
immutable GitHub delivery remained pending. Refresh those statuses and the
submission date before using this draft for an actual CRAN submission.
No 0.6.0 CRAN submission, maintainer confirmation, or acceptance is claimed.
Refresh the CRAN status and reverse-dependency survey before an actual
submission; the 2026-10-10 survey below is historical. See
[the 0.6.0 qualification record](docs/DEVELOPMENT_STATUS.md#detailed-060-qualification-record).

## Historical 0.5.0 submission comments

The following text is preserved from the preceding submission record. Its
relative timing, status, dependency counts, and first-submission statements
refer to that historical checkpoint, not to the 0.6.0 draft above.

### Gtheory4LLM 0.5.0

This submission contains the correction CRAN requested before 2026-10-26 for the
0.2.0 ERROR in CRAN's additional noLD check, together with the development since
0.2.0 described in NEWS.md. 0.4.0 and 0.4.1 were tagged on GitHub but never
submitted to CRAN; 0.5.0 is the first CRAN submission after 0.2.0.

#### Correction of the reported noLD ERROR

Two tests were corrected, both only in how they report a refused fit.
`tests/package-discrete-safety.R` required numerical acceptance of an ordinal
boundary fit that the optimizer's safeguards correctly refuse on R built without
long double; it now requires accepted fits to reproduce the reference values and
refused fits to be refused by exactly the stationarity or restart-stability
safeguards. `tests/package-characterization.R` reports the one ordinal case
observed to stall as that platform's outcome under the same conditions. The
production optimizer and acceptance thresholds are unchanged; the optimizer
limitation remains tracked in issue #59.

#### New functionality since 0.2.0

Batch declarations with a preflight audit and a shared call effect for Gaussian
fits of equal fixed batches; fixed-layout batch projections, bounded cost-aware
allocation comparisons and Gaussian pilot-precision simulation, with unambiguous
item keys for numeric item identifiers; staged numerical diagnostics, portable
HTML reports and base-graphics figures; specimen capture for refused discrete
solves. Details are in NEWS.md.

#### Exact archive checked

- Archive: Gtheory4LLM_0.5.0.tar.gz
- Size: 534,035 bytes
- SHA-256: 10d501afc114335d6e5f1ddd4f933673726db50979b973549f1d1c893a873cc8
- Source commit: 854e5e792b5dfcbacc88c2a32c0c9792b2d3772d
- Ordinary R-devel and noLD workflow run:
  <https://github.com/Veronica0206/Gtheory4LLM/actions/runs/38014263622>

The archive was built with R 4.6.1 from that commit, the head of `main` once
the 0.5.0 source was integrated, and adopted unchanged from the checked
candidate. The candidate manifest and the noLD evidence record the same bytes,
SHA-256 and source commit.

#### Check environments and results (2026-10-10 and 2026-10-11 UTC)

- Linux x86-64 (Ubuntu 24.04), R-devel 4.7.0 (2026-10-09 r90655),
  `R CMD check --as-cran`: 0 errors, 0 warnings, 0 notes. All 30 package test
  files, examples, both vignettes and the PDF and HTML manuals passed for the
  exact archive above. An earlier attempt of the same job on 2026-10-10
  reported one NOTE, "Days since last update: 6", and nothing else.
- Linux x86-64 (Ubuntu 22.04), R-devel (2026-10-03 r90638) configured without
  long double (`capabilities("long.double") == FALSE`, sizeof long double 0),
  with verified reference BLAS/LAPACK before, during and after the check: full
  `R CMD check --no-stop-on-test-error` of the same archive, 0 errors,
  0 warnings, 0 notes. All 30 package test files, vignettes and the PDF manual
  passed, and a separate installed-package test run completed all 30 files
  with zero failures. On that runner the ordinal boundary diagnostic was
  refused by the stationarity and restart/tolerance stability safeguards,
  while the characterization baseline reproduced all ten canonical cases.
- Ubuntu 22.04, R 4.5.0 with verified reference BLAS/LAPACK; Windows Server
  2022, R 4.6.1 (ucrt); macOS arm64, R 4.6.1: all three compatibility suites
  passed 20 of 20 stages, with 0 errors, 0 warnings and 0 notes in their
  package checks, which did not use `--as-cran`.
- Full locked numerical validation (R 4.5.3, Ubuntu 24.04) passed all 32
  stages at the source commit, including the independent OpenMx, lme4 and
  ordinal comparisons and the rehearsal-bundle artifact stage; its source
  package check under `--as-cran` reported 0 notes. The 186 Python
  regressions include one platform-specific skip per platform.
- Local preparation on macOS arm64 with R 4.5.3 adopted the checked archive
  unchanged, built the manual above and passed the source validation scope
  with 0 errors, 0 warnings and 0 notes; a local full validation of the
  staged bundle then passed all 32 stages, including the fresh-library
  install and smoke test of the archive. Both local runs disabled R's remote
  incoming lookups (`_R_CHECK_CRAN_INCOMING_REMOTE_=false`) because github.com
  answered HTTP 503 to this machine's link checks after repeated runs; the
  hosted R-devel check above performed the full remote incoming check,
  including every README link, on the same bytes.

R's external system-clock check (`_R_CHECK_SYSTEM_CLOCK_`) was disabled in
every environment above: the hosted runners set it to FALSE through
`r-lib/actions/setup-r`, the noLD check does not run it, and locally it was
disabled because both of R's time services are unreachable from that machine.
No check reported here verified the system clock against an external service;
the file-timestamp check itself passed everywhere.

#### Known limitations that this release does not claim to fix

Two numerical limitations remain tracked separately and are unchanged by this
release: the discrete optimizer can report completion without reaching a
stationary point on some machines, which the engine refuses rather than
accepts (issue #59), and a native backward substitution under OpenBLAS 0.3.20
on one Intel CPU model returned an incorrect Newton step, which the package's
backward-error bound rejects before any fit is returned (issue #66). The noLD
results above were obtained with verified reference BLAS/LAPACK.

#### CRAN status and reverse dependencies

CRAN's package index retrieved on 2026-10-10 lists 0.2.0 as the current
version. No reverse dependencies on Gtheory4LLM were found in Depends,
Imports, LinkingTo, Suggests or Enhances among the 25,366 package records.
