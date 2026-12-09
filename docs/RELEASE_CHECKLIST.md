# Release correspondence

`artifacts/manifest.json` identifies the package version, the source commit
that built it, the hashes of the archive and reference manual, and whether the
bundle is only `prepared` locally or actually `published`. It is the release
identity; a later source-only commit does not rebuild or silently replace those
files.

README and NEWS are package source files. Their marked summaries identify the
**source version** and link the repository manifest and releases page, without
embedding a changing `prepared`/`published` state. The `artifacts/` and `docs/`
directories are excluded from the archive. Publication updates those repository
records; it does not edit the source files or rebuild the checked archive.
Historical releases retain their original summaries and bytes, and the verifier
continues to accept that legacy format.

1. Set the release version in DESCRIPTION and the publication-neutral `Source
   version` summaries in README and NEWS. Finish the release notes and commit
   the source files. Fetch tags before preparation. An explicitly labelled
   `.9000` development checkout may retain the preceding release bundle.
2. Prepare from that clean source commit:

   ```sh
   python3 scripts/prepare_release.py
   ```

   The script builds into temporary staging, verifies archive correspondence
   with source and release identity, runs source validation, and audits
   public content before copying the bundle into `artifacts/`. Source validation
   uses the staged manifest, so the previous committed bundle cannot falsely
   block a new release version. It never rewrites README or NEWS, tags, pushes,
   uploads, or submits. `--dry-run DIR` must point outside the checkout and also
   verifies the staged bundle; `--skip-validation` skips only the source suite,
   never archive integrity or release identity. Existing version tags or a
   published manifest for that version block rebuilding before any build starts,
   except for a declared resubmission (below).
   `--state published` is rejected even for a rehearsal.

   To make the archive in the manifest the very archive the candidate workflow
   checked, run that workflow on the source commit first, download its
   `cran-candidate-checked-<commit>` artifact, and prepare from it:

   ```sh
   python3 scripts/prepare_release.py --from-checked-candidate /path/to/cran-candidate-checked
   ```

   The archive is copied unchanged after its manifest is checked against this
   package, version and commit and its check report is required to record a
   successful R-devel check of those exact bytes; the manual is still built
   here; every other verification runs as before. The manifest records which origin the archive
   had under `archive_provenance`.
   If CRAN refuses a published bundle and the fix keeps the version, which
   CRAN accepts because it never published that version, the version is
   bundled again under a resubmission tag, since the first release's tag and
   assets are immutable:

   ```sh
   python3 scripts/prepare_release.py --from-checked-candidate /path/to/cran-candidate-checked \
     --release-tag v<version>-<suffix> --supersedes-reason "<what CRAN refused>"
   ```

   The manifest records `release_tag` and, under `supersedes`, the first
   bundle's tag, archive SHA-256 and the reason; the identity check requires
   that tag to exist here and to record that digest. Publication then tags and
   releases `v<version>-<suffix>` as in steps 5 and 6, with that tag in place
   of `v<version>`. The first release stays as published, and
   `docs/DEVELOPMENT_STATUS.md` records which bytes CRAN holds.
3. Review the printed source commit, files, hashes and checks. Retain the exact
   archive checked on each platform; a rebuilt candidate has its own identity,
   which is why the previous step can adopt the checked one. If manual building
   fell back to plain `R CMD Rd2pdf`, record whether the overfull-box gate ran.
   The 0.0.6 CRAN submission was returned for README file links; the next
   submission is the archive this checklist prepares, submitted only after
   publication.
4. Commit the checked bundle in `artifacts/` after its recorded source commit.
   The archive's README/NEWS bytes must still equal that source commit. Run the
   relevant artifact installation and release checks before publication.
5. At publication, set `"release_state": "published"` in
   `artifacts/manifest.json`, update `artifacts/README.md`, and commit that
   excluded metadata. Create a **new** version tag on that commit, then verify
   its DESCRIPTION and manifest:

   ```sh
   python3 scripts/check_committed_artifact.py --verify-only \
     --check-release-identity --release-tag v<version>
   ```

   Replace the placeholder with the new version. The manifest requires its tag;
   the short metadata-commit/tag transition is not a completed publication.
6. Future GitHub releases use the enabled immutable-release setting. Create a
   draft, attach the verified archive, manual and manifest, compare their
   hashes and sizes, and publish only after the complete draft is checked.
   Publishing locks the release assets and tag. Do not build or replace files
   during upload. After publication, use `gh release verify v<version>` and
   `gh release verify-asset v<version> <asset-path>` for each asset, alongside
   the manifest comparisons. See [repository policy](REPOSITORY_POLICY.md).

Never move a release tag or replace an existing published asset. The setting
applies to future releases; the existing 0.1.0 release remains unmodified and
was not retroactively made immutable.

## CI and review policy

For a release version whose published `artifacts/` bundle is older, full and
compatibility CI call `scripts/stage_validation_bundle.py`. It prepares a
matching archive and manual outside the checkout, verifies their source
correspondence, and passes that manifest to `run_validation.py`. Both identity
and artifact checks remain enabled. These per-platform rehearsal bundles are
validation evidence; the submission archive is the single candidate built by
`cran-readiness.yml` and checked unchanged by both its R-devel jobs.

The noLD job uses a pinned R-hub container and requires Linux x86-64, R-devel
and `capabilities("long.double") == FALSE`. It checks the candidate's source
commit, size and SHA-256, runs the complete package check with the manual and
vignettes, then runs every installed-package test. Bash pipeline failures are
propagated. Check logs, successful and failed test outputs, platform metadata,
and any captured numerical specimens are uploaded from one workspace-relative
evidence directory, avoiding host/container temporary-directory mismatches.

For 0.4.0 and its replacement 0.4.1 only, the ordinary incoming checks
explicitly record CRAN's request to correct the 0.2.0 noLD ERROR before
2026-10-26. The command-line option
`--cran-requested-maintenance REASON` permits one timing-only incoming NOTE for
a release version. It preserves the NOTE count and reason in the check report
and release provenance; all other substantive findings still fail. The flag is
not passed for future or development versions. A NOTE disposition does not
establish CRAN acceptance.

For 1.0.2 only, the incoming checks record a maintainer's early update: the
version lays out the `Description` field for the reference manual and is
submitted within seven days of the 1.0.1 publication. The option
`--maintainer-early-update REASON` permits the same single timing-only incoming
NOTE under the same conditions and records it under its own policy name, so a
maintainer's decision is never recorded as a CRAN request. The two options
cannot be combined. `scripts/prepare_release.py` takes the same option for its
source validation while that NOTE is reported.

Before submission, download the checked candidate and the noLD evidence from
the same completed workflow run. Compare their candidate hashes and source
commits, inspect all outputs, and preserve the evidence outside expiring CI
storage. Adopt the checked archive with `--from-checked-candidate` and use
`--dry-run` to stage it outside the repository while preserving published
assets. Run `run_validation.py --scope all --release-manifest` against this
final staged manifest. Complete the submission copy of `cran-comments.md`
with the exact hash, environments, results and any timing NOTE from these
reports. The source comments describe the qualification process; they must
not be substituted for the final archive's completed evidence.

The declared branch policy requires eleven contexts, including noLD, the
exact-archive macOS and Windows checks and, from 1.0.1, the Linux arm64 and
valgrind checks of the same candidate. Live enforcement of the first nine was
verified on 2026-10-31; the two added with 1.0.1 were appended on 2026-12-07
UTC, and the verifier then matched all eleven. Repeat the verifier before each release. The
committed policy alone does not change GitHub protection. Do not cancel duplicate push or tag runs
on a release head: GitHub can enforce those results alongside the PR runs.

All main-branch changes, ordinary pull requests, and manual dispatches trigger
candidate readiness, including vignette-, README-, and NEWS-only changes.
External Actions are pinned to reviewed full commit SHAs with their major refs
recorded in comments. Update these deliberately and retain review evidence.
Superseded runs on the same workflow/ref are cancelled to avoid duplicate work.

Before merging statistical changes, review the completed full numerical,
platform compatibility, and exact candidate jobs. Before publishing, review the
artifact and tag checks as well. Branch protection/required-check settings are a
separate repository-admin configuration; this document does not assert that
GitHub enforces them. The numerical and documentation locks pin the R packages
used by the locked validation job, with a drift check preserving the numerical
versions. Pandoc, TeX, the operating system and system libraries remain outside
these locks. The current-R candidate environment is also separate; preserve its
session metadata and the documentation tool versions used for every build.

CRAN upload, maintainer email confirmation, CRAN review, and acceptance are
separate statuses. Publishing a GitHub release establishes none of the latter.
