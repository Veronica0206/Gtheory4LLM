"""Validate public sources and the separately committed release artifact.

The default --scope all performs both checks. Use --scope source while preparing
new sources, or --scope artifact to check the committed bundle without rebuilding
it. Exact R/dependency versions are mandatory unless --compatibility explicitly
requests a cross-platform/current-dependency check. No private research archive is
required. Python >= 3.10 is required; no third-party Python packages are needed.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
REQUIRED = ("OpenMx", "lme4", "ordinal")
COMPACT_TESTS = {"test_design.R", "test_examples.R", "test_gaussian_review.R",
                 # The call effect is the newest path through the exact engine,
                 # and its agreement with lme4 should hold on every platform.
                 "test_gaussian_call_effect.R",
                 "test_discrete.R",
                 # The frozen fixed-parameter targets are the contract a sparse
                 # backend will be judged against, so whether they reproduce off
                 # Linux has to be measured rather than assumed.
                 # The dense solve-validity invariant guards against a native
                 # factorization that reports success and returns a factor which
                 # does not solve its own system. That is a platform-dependent
                 # failure by nature, so it has to run on every platform rather
                 # than only on Linux.
                 "test_discrete_solve_validity.R",
                 # The sparse twin of that invariant, for the same reason: a
                 # CHOLMOD factor that reports success and does not solve its
                 # own system is a platform-dependent failure by nature.
                 "test_discrete_sparse_validity.R",
                 # A specimen written on one platform is read on another, and
                 # the CHOLMOD factor it carries must survive that trip.
                 "test_specimen_replay.R",
                 # The equivalence freeze is a contract about the study's
                 # inputs, so it must hold on every platform the study will
                 # later be executed on.
                 "test_discrete_equivalence_freeze.R",
                 "test_discrete_reference.R",
                 # The sparse mode solver runs the inner conditional solve, and
                 # a platform-dependent inner solve is the open question in #14.
                 # Comparing it against dense and against the frozen targets is
                 # only informative off Linux if it actually runs there.
                 "test_discrete_sparse_mode.R",
                 # The sparse factorization is where CHOLMOD's fill-reducing
                 # permutation enters, and permutation behaviour is the part of
                 # the sparse path most likely to differ by platform.
                 "test_discrete_sparse_factor.R",
                 # The fitted contract is only worth freezing if it is known to
                 # hold on every supported platform. Exercising it off Linux
                 # before a sparse backend exists is what keeps a platform
                 # failure from later being blamed on that backend.
                 "test_discrete_fitted_smoke.R",
                 # The sparse fitted path is the thing being qualified, and a
                 # platform-specific disagreement is exactly what it must not
                 # have. Running it only on Linux would leave that untested.
                 "test_discrete_fitted_sparse.R",
                 # Public development routes need the same portability
                 # evidence as their conditional-solve building blocks.
                 "test_discrete_sparse_public.R",
                 "test_discrete_sparse_joint_calls.R",
                 "test_discrete_sparse_roundoff.R",
                 "test_discrete_dense_roundoff.R",
                 "test_discrete_full_panel_roundoff.R",
                 "test_discrete_information.R",
                 "test_discrete_information_reference.R",
                 "test_information_public.R",
                 "test_gaussian_observed.R",
                 "test_gaussian_projection.R",
                 "test_gaussian_lme4_restart.R",
                 "test_preflight_development.R",
                 "test_discrete_simulation.R",
                 "test_discrete_pilot.R",
                 "test_categorical_pilot_targets.R",
                 "test_categorical_resources.R",
                 "test_laplace_check_development.R",
                 "test_batch_complete_scope.R",
                 "test_categorical_targets.R",
                 "test_categorical_planning.R",
                 "test_discrete_sparse_warm_start.R", "test_discrete_sparse_warm_policy.R",
                 "test_laplace_check_retained_data.R",
                 "test_discrete_attempt_names.R", "test_discrete_domain.R",
                 "test_discrete_scaling.R",
                 "test_laplace_check_resources.R"}


MANUAL_TOOLS = ("pdflatex", "makeindex")


def missing_tex_tools() -> list[str]:
    """TeX tools the manual build needs that are not on PATH.

    Both are required: pdflatex typesets the manual and makeindex builds its
    index. A machine with one and not the other cannot render the manual, and
    reporting that as a failed gate rather than a skipped one would be wrong.
    """
    return [tool for tool in MANUAL_TOOLS if shutil.which(tool) is None]


def tex_available() -> bool:
    """Whether the reference manual can be rendered here.

    R CMD check runs with --no-manual so the package check does not require TeX
    on every platform, and R CMD check would accept overfull boxes in any case.
    scripts/build_manual.R is the only gate that rejects them, so it runs here
    wherever it can rather than only by hand at release time.
    """
    return not missing_tex_tools()


def manual_stage(root: Path, rscript: str) -> tuple[str, list[str]]:
    directory = os.environ.get("GTHEORY_MANUAL_CHECK_DIR")
    target = Path(directory) if directory else Path(tempfile.mkdtemp(prefix="gtheory-manual-"))
    return ("reference_manual", [rscript, "--vanilla", str(root / "scripts/build_manual.R"),
                                 str(target / "Gtheory4LLM-manual.pdf"), str(target / "work")])


def preflight_code(lock: dict, allow_version_drift: bool) -> str:
    required = ",".join(json.dumps(p) for p in REQUIRED)
    expected = ",".join(f"{json.dumps(p)}={json.dumps(info['Version'])}"
                        for p, info in sorted(lock["Packages"].items()))
    strict = "FALSE" if allow_version_drift else "TRUE"
    return f'''
required <- c({required})
cat("R dependency preflight started: ", R.version.string, "\\n", sep="")
flush.console()
if (getRversion() < "4.5.0") stop("Compatibility validation requires R >= 4.5.0")
missing <- required[!vapply(required, requireNamespace, logical(1), quietly=TRUE)]
if (length(missing)) stop("Full validation requires: ", paste(missing, collapse=", "))
expected <- c({expected})
actual <- vapply(names(expected), function(p) {{
  if (!requireNamespace(p, quietly=TRUE)) return(NA_character_)
  packageDescription(p, fields="Version")
}}, character(1))
wrong <- is.na(actual) | actual != expected
strict <- {strict}
if (strict && as.character(getRversion()) != {json.dumps(lock['R']['Version'])})
  stop("R version does not match renv.lock")
if (strict && any(wrong)) {{
  print(data.frame(package=names(expected)[wrong], expected=expected[wrong], actual=actual[wrong]), row.names=FALSE)
  stop("Dependency versions do not match renv.lock")
}}
if (!strict) cat("Compatibility mode: installed versions are reported; this is not the locked-environment gate.\\n")
cat("Required independent comparisons: ", paste(required, collapse=", "), "\\n", sep="")
print(sessionInfo())
'''


def commands(root: Path, rscript: str, lock: dict, allow_version_drift: bool,
             scope: str = "all", compact: bool = False, as_cran: bool = False,
             release_manifest: Path | None = None,
             cran_requested_maintenance: str | None = None,
             release_manifest_staged: bool = False,
             maintainer_early_update: str | None = None) -> list[tuple[str, list[str]]]:
    if cran_requested_maintenance is not None and (not as_cran or scope == "artifact" or
            not isinstance(cran_requested_maintenance, str) or not cran_requested_maintenance.strip() or
            any(c in cran_requested_maintenance for c in "\r\n\x00")):
        raise ValueError("CRAN-requested maintenance needs a nonempty single-line reason, --as-cran, and source scope.")
    if maintainer_early_update is not None and (cran_requested_maintenance is not None or
            not as_cran or scope == "artifact" or
            not isinstance(maintainer_early_update, str) or not maintainer_early_update.strip() or
            any(c in maintainer_early_update for c in "\r\n\x00")):
        raise ValueError("An early maintainer update needs a nonempty single-line reason, --as-cran, source scope, "
                         "and no CRAN-requested maintenance.")
    result = [("dependency_preflight", [rscript, "--vanilla", "-e", preflight_code(lock, allow_version_drift)])]
    if scope in {"source", "all"}:
        result.append(("release_identity", [sys.executable, str(root / "scripts/check_committed_artifact.py"),
                      "--verify-only", "--check-release-identity"]))
        result.append(("source_style", [sys.executable, str(root / "scripts/check_style.py")]))
        result.append(("python_regressions", [sys.executable, "-m", "unittest", "discover", "-s", "tests", "-p", "test_*.py", "-v"]))
        r_tests = sorted((root / "tests").glob("test_*.R"))
        if compact:
            r_tests = [path for path in r_tests if path.name in COMPACT_TESTS]
        if not r_tests:
            raise ValueError("No public R regression tests found")
        result.extend((str(p.relative_to(root)), [rscript, "--vanilla", str(p)]) for p in r_tests)
        if not compact:
            result.append(("standalone_example", [rscript, "--vanilla", str(root / "examples/standalone_usage.R")]))
        # Rendered documentation is source, so it is gated with the sources. The
        # stage is omitted rather than faked where no LaTeX engine exists; the
        # report says which happened so a skipped run is not read as a pass.
        if tex_available():
            result.append(manual_stage(root, rscript))
        package_command = [sys.executable, str(root / "scripts/check_package.py"), "--rscript", rscript]
        if as_cran: package_command.append("--as-cran")
        if cran_requested_maintenance is not None:
            package_command.extend(["--cran-requested-maintenance", cran_requested_maintenance.strip()])
        if maintainer_early_update is not None:
            package_command.extend(["--maintainer-early-update", maintainer_early_update.strip()])
        result.append(("package_build_install_check", package_command))
    if scope in {"artifact", "all"}:
        command = [sys.executable, str(root / "scripts/check_committed_artifact.py"), "--rscript", rscript,
                   "--check-release-identity"]
        artifact_dir = os.environ.get("GTHEORY_ARTIFACT_CHECK_DIR")
        if artifact_dir:
            command.extend(["--output-dir", artifact_dir])
        result.append(("committed_artifact_integrity_install_smoke", command))
    if release_manifest is not None:
        # An explicit manifest is the caller's statement of which bundle to
        # check, so it reaches every stage that reads one. A manifest this entry
        # point staged itself is rehearsal evidence for the source identity
        # only: the artifact stage keeps checking the retained, committed
        # bundle, so its result never describes a rehearsal under the
        # committed-artifact name.
        receives = {"release_identity"} if release_manifest_staged else \
            {"release_identity", "committed_artifact_integrity_install_smoke"}
        for name, command in result:
            if name in receives:
                command.extend(["--manifest", str(release_manifest.resolve())])
    return result


def manifest_stages(plan: list[tuple[str, list[str]]]) -> list[str]:
    """The stages a release manifest was passed to; the report records this."""
    return [name for name, command in plan if "--manifest" in command]


def staging_module(root: Path):
    scripts = str(root / "scripts")
    if scripts not in sys.path:
        sys.path.insert(0, scripts)
    import stage_validation_bundle
    return stage_validation_bundle


def retained_manifest_applies(root: Path) -> bool:
    """Whether this checkout validates against its retained manifest, building nothing."""
    return staging_module(root).retained_manifest_applies(root)


def select_release_manifest(root: Path, destination: Path | None, *, rscript: str = "Rscript",
                            environment: dict | None = None, timeout: float | None = None) -> Path:
    """The manifest CI validates against, selected the same way CI selects it.

    A development or matching source version keeps the retained manifest; a
    frozen release version whose retained manifest records an earlier release
    gets a rehearsal bundle built outside the checkout with this run's
    interpreter, environment and timeout. Identity checks stay on.
    """
    return staging_module(root).select_manifest(root, destination, rscript=rscript,
                                                environment=environment, timeout=timeout)


def default_release_manifest(explicit: Path | None, root: Path, needed: bool, *, rscript: str = "Rscript",
                             environment: dict | None = None, timeout: float | None = None):
    """Resolve the manifest for a run: the explicit one, a staged one, or none.

    Returns the manifest path and an object that keeps any staging directory
    alive for the duration of the run. Whether anything has to be built is
    decided first: a retained manifest is selected without allocating a
    staging directory, so the temporary base may even lie inside the checkout
    without blocking a development run.
    """
    if explicit is not None or not needed:
        return explicit, None
    if retained_manifest_applies(root):
        return select_release_manifest(root, None, rscript=rscript, environment=environment,
                                       timeout=timeout), None
    staging = tempfile.TemporaryDirectory(prefix="gtheory-validation-bundle-")
    try:
        selected = select_release_manifest(root, Path(staging.name), rscript=rscript,
                                           environment=environment, timeout=timeout)
    except Exception:
        staging.cleanup()
        raise
    if Path(staging.name).resolve() not in selected.resolve().parents:
        # The retained manifest was selected; nothing was staged.
        staging.cleanup()
        return selected, None
    return selected, staging


def launch(command: list[str], *, environment: dict, timeout: int):
    # Windows Rscript can crash on multiline/complex -e arguments before R
    # starts. Run generated code from a closed UTF-8 file on every platform.
    if len(command) >= 4 and command[1:3] == ["--vanilla", "-e"]:
        with tempfile.TemporaryDirectory(prefix="gtheory-r-invocation-") as directory:
            script = Path(directory) / "generated.R"
            script.write_bytes(command[3].encode("utf-8"))
            return subprocess.run([command[0], "--vanilla", str(script), *command[4:]],
                                  cwd=ROOT, env=environment, timeout=timeout, check=False)
    return subprocess.run(command, cwd=ROOT, env=environment, timeout=timeout, check=False)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rscript", default="Rscript")
    parser.add_argument("--as-cran", action="store_true", help="Include CRAN incoming checks in the source package stage.")
    parser.add_argument("--cran-requested-maintenance", metavar="REASON",
                        help="Record a CRAN maintenance request and allow only its release timing NOTE; requires --as-cran and source scope.")
    parser.add_argument("--maintainer-early-update", metavar="REASON",
                        help="Record the maintainer's reason for a release within seven days of the last CRAN publication "
                             "and allow only its timing NOTE; requires --as-cran and source scope.")
    parser.add_argument("--library", type=Path, help="Restored library exposed to each clean R process.")
    parser.add_argument("--scope", choices=("source", "artifact", "all"), default="all")
    parser.add_argument("--compatibility", action="store_true", help="Validate supported current/older R and installed dependencies without asserting lock parity.")
    parser.add_argument("--allow-version-drift", action="store_true", help="Deprecated alias for --compatibility.")
    parser.add_argument("--compact", action="store_true", help="Compatibility source subset plus all installed-package tests; not the full source gate.")
    parser.add_argument("--preflight-only", action="store_true")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--timeout", type=int, default=1800, help="Maximum seconds per stage.")
    parser.add_argument("--output", type=Path, help="New optional summary JSON destination; existing evidence is never replaced.")
    parser.add_argument("--release-manifest", type=Path,
                        help="Verify a staged release bundle against its recorded source; used by preparation.")
    options = parser.parse_args(argv)
    if not options.list and options.output and (options.output.exists() or options.output.is_symlink()):
        parser.error("--output already exists; choose a new path to preserve validation evidence.")
    if options.timeout <= 0:
        parser.error("--timeout must be positive")
    compatibility = options.compatibility or options.allow_version_drift
    if options.compact and not compatibility:
        parser.error("--compact requires --compatibility")
    lock = json.loads((ROOT / "renv.lock").read_text())
    started_utc = datetime.now(timezone.utc).isoformat()
    if options.library and not options.library.is_dir():
        parser.error("--library must name an existing restored R library")
    env = os.environ.copy()
    # NOT_CRAN=true runs the installed tests' long comparisons, which a check
    # on CRAN's ten-minute farm skips and announces (tests/README.md).
    env.update({"GTHEORY_FULL_VALIDATION": "true", "NOT_CRAN": "true", "PYTHONDONTWRITEBYTECODE": "1",
                "OMP_NUM_THREADS": "1", "OPENBLAS_NUM_THREADS": "1"})
    if options.library:
        env["R_LIBS_USER"] = str(options.library.resolve())
    # The interpreter and library are settled before anything runs R, so that
    # staging a rehearsal bundle uses the same runtime as every stage after it.
    resolved_rscript = None if options.list else shutil.which(options.rscript)
    if resolved_rscript is None and not options.list:
        parser.error("Rscript was not found")
    # The documented single entry point stages the manifest CI stages when
    # none is supplied, so a frozen checkout follows the same procedure as a
    # development or published one without bypassing the identity checks. Only
    # the source scope's identity stage reads a staged manifest; the artifact
    # scope checks the retained, committed bundle and needs nothing staged.
    # Staging is a stage of the run: it has the run's timeout, and its failure
    # is recorded in the report rather than ending the command before one.
    needed = options.scope in {"source", "all"} and not options.list and not options.preflight_only
    attempted = needed and options.release_manifest is None
    staging_started = time.monotonic()
    staging_failure = None
    try:
        options.release_manifest, staging = default_release_manifest(
            options.release_manifest, ROOT, needed, rscript=resolved_rscript or options.rscript,
            environment=env, timeout=options.timeout)
    except subprocess.TimeoutExpired:
        staging, staging_failure = None, (124, f"Stage exceeded {options.timeout} seconds")
    except subprocess.CalledProcessError as error:
        staging, staging_failure = None, (error.returncode or 1,
                                          "Release preparation failed while staging a rehearsal bundle")
    except ValueError as error:
        staging, staging_failure = None, (1, str(error))
    staged = staging is not None
    plan = []
    if staging_failure is None:
        try:
            plan = commands(ROOT, options.rscript, lock, compatibility, options.scope, options.compact,
                            options.as_cran, options.release_manifest, options.cran_requested_maintenance, staged,
                            options.maintainer_early_update)
        except ValueError as error:
            parser.error(str(error))
    if options.preflight_only:
        plan = plan[:1]
    if options.list:
        print("\n".join(name for name, _ in plan))
        return 0
    mode = "preflight_only" if options.preflight_only else "compatibility" if compatibility else "locked"
    report = {"started_utc": started_utc, "mode": mode,
              "scope": options.scope, "compact": options.compact, "as_cran": options.as_cran,
              "release_manifest": None if options.release_manifest is None else str(options.release_manifest),
              "release_manifest_staged": staged,
              "release_manifest_stages": manifest_stages(plan),
              "required_independent_comparisons": list(REQUIRED), "stages": []}
    if options.cran_requested_maintenance is not None:
        report["cran_requested_maintenance"] = options.cran_requested_maintenance.strip()
    if options.maintainer_early_update is not None:
        report["maintainer_early_update"] = options.maintainer_early_update.strip()
    passed = True
    if attempted and (staging_failure is not None or options.release_manifest is not None):
        code, detail = staging_failure or (0, "Rehearsal bundle staged outside the checkout" if staged else
                                           "Retained manifest selected; nothing staged")
        report["stages"].append({"name": "release_manifest_staging", "exit_code": code,
                                 "elapsed_seconds": round(time.monotonic() - staging_started, 3),
                                 "detail": detail})
        if code != 0:
            print(f"FAILED: release_manifest_staging (exit {code}): {detail}", flush=True)
            passed = False
    print("Selected Rscript: " + resolved_rscript, flush=True)
    for name, command in plan if passed else []:
        print(f"\n=== {name} ===", flush=True)
        start = time.monotonic()
        try:
            status = launch(command, environment=env, timeout=options.timeout).returncode
            detail = None
        except subprocess.TimeoutExpired:
            status, detail = 124, f"Stage exceeded {options.timeout} seconds"
        report["stages"].append({"name": name, "exit_code": status,
                                  "elapsed_seconds": round(time.monotonic() - start, 3), "detail": detail})
        if status != 0:
            print(f"FAILED: {name} (exit {status})", flush=True)
            passed = False
            break
    done = {step["name"] for step in report["stages"] if step["exit_code"] == 0}
    report.update({"finished_utc": datetime.now(timezone.utc).isoformat(), "success": passed,
                   "reference_manual_checked": "reference_manual" in done,
                   "reference_manual_skipped_reason": None if tex_available() else
                       "Missing TeX tool(s) on PATH (" + ", ".join(missing_tex_tools()) +
                       "); scripts/build_manual.R was not run.",
                   "source_validation_passed": "package_build_install_check" in done,
                   "committed_artifact_validation_passed": "committed_artifact_integrity_install_smoke" in done,
                   "full_locked_validation_passed": passed and mode == "locked" and options.scope == "all" and not options.compact})
    if options.output:
        options.output.parent.mkdir(parents=True, exist_ok=True)
        with options.output.open("x", encoding="utf-8") as stream:
            stream.write(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2), flush=True)
    if staging is not None:
        staging.cleanup()
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
