"""The release orchestrator must derive every version from DESCRIPTION.

No R process, no TeX, and no network access: the archive and manual builds are
replaced by stand-ins so that what is tested is the orchestration — where the
version comes from, what gets written, what refuses, and above all that nothing
publishes.
"""
from __future__ import annotations

import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from contextlib import redirect_stdout

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("prepare_release", ROOT / "scripts/prepare_release.py")
RELEASE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RELEASE)

DESCRIPTION = """Package: Example
Version: 1.2.3
Title: An Example
Description: A description that continues
    onto a second line.
License: GPL-3
"""

README = """# Example

<!-- release-identity:start -->
Source version: **1.2.3**.
See [manifest](https://example.invalid/artifacts/manifest.json)
and [releases](https://example.invalid/releases).
<!-- release-identity:end -->

More prose.
"""
NEWS = README.replace("# Example", "# Example 1.2.3")


class PrepareReleaseTests(unittest.TestCase):
    def test_preparation_does_not_create_bytecode_before_its_public_audit(self):
        with tempfile.TemporaryDirectory() as temporary:
            scripts = Path(temporary) / "scripts"
            scripts.mkdir()
            for name in ("prepare_release.py", "check_committed_artifact.py", "check_package.py"):
                shutil.copyfile(ROOT / "scripts" / name, scripts / name)
            environment = dict(os.environ)
            environment.pop("PYTHONDONTWRITEBYTECODE", None)
            environment.pop("PYTHONPYCACHEPREFIX", None)
            result = subprocess.run([sys.executable, str(scripts / "prepare_release.py"), "--help"],
                                    env=environment, capture_output=True, text=True, timeout=30)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(list(scripts.rglob("*.pyc")), [])

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.artifacts = self.root / "artifacts"
        self.artifacts.mkdir()
        (self.root / "DESCRIPTION").write_text(DESCRIPTION, encoding="utf-8")
        (self.root / "README.md").write_text(README, encoding="utf-8")
        (self.root / "NEWS.md").write_text(NEWS, encoding="utf-8")
        (self.artifacts / "README.md").write_text(
            "# Example 0.0.9 release\n\nRelease state: **prepared**, not published.\n",
            encoding="utf-8")
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("commit", "-qm", "initial")
        self.commit = self.git("rev-parse", "HEAD")
        for name, value in (("ROOT", self.root), ("ARTIFACTS", self.artifacts)):
            patcher = patch.object(RELEASE, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def git(self, *arguments):
        return subprocess.check_output(
            ["git", "-C", str(self.root), "-c", "user.name=Test",
             "-c", "user.email=test@example.invalid", *arguments],
            text=True, stderr=subprocess.PIPE).strip()

    def stub_builds(self):
        def archive(package, version, work, rscript="Rscript"):
            path = work / f"{package}_{version}.tar.gz"
            path.write_bytes(b"archive bytes")
            return path

        def manual(package, work, rscript="Rscript"):
            path = work / f"{package}-manual.pdf"
            path.write_bytes(b"%PDF-1.4\nmanual\n")
            return path

        return (patch.object(RELEASE, "build_archive", archive),
                patch.object(RELEASE, "build_manual", manual))

    def run_main(self, argv):
        archive, manual = self.stub_builds()
        buffer = io.StringIO()
        with archive, manual, redirect_stdout(buffer):
            status = RELEASE.main(argv)
        return status, buffer.getvalue()

    # --- version is read, never written by hand -----------------------------
    def test_every_name_comes_from_description(self):
        with patch.object(RELEASE, "run"):
            status, output = self.run_main(["--skip-validation"])
        self.assertEqual(status, 0)
        manifest = json.loads((self.artifacts / "manifest.json").read_text())
        self.assertEqual(manifest["version"], "1.2.3")
        self.assertEqual(manifest["package"], "Example")
        self.assertEqual(manifest["source_commit"], self.commit)
        self.assertEqual(manifest["release_state"], "prepared")
        self.assertEqual(sorted(manifest["files"]),
                         ["Example-manual.pdf", "Example_1.2.3.tar.gz"])
        self.assertTrue((self.artifacts / "Example_1.2.3.tar.gz").is_file())
        self.assertIn("v1.2.3", output)

    def test_source_prose_is_identical_before_and_after_preparation(self):
        before = {name: (self.root / name).read_bytes() for name in ("README.md", "NEWS.md")}
        with patch.object(RELEASE, "run"):
            self.run_main(["--skip-validation"])
        self.assertEqual(before, {name: (self.root / name).read_bytes() for name in before})
        self.assertEqual((self.artifacts / "README.md").read_text().splitlines()[0],
                         "# Example 1.2.3 release")

    def test_stale_or_mutable_source_summary_is_refused_before_build(self):
        for bad in (README.replace("1.2.3", "0.0.9"), README.replace(
                "Source version: **1.2.3**.", "Release state: **prepared**.")):
            (self.root / "README.md").write_text(bad)
            with patch.object(RELEASE, "build_archive") as build, self.assertRaisesRegex(
                    SystemExit, "publication-neutral Source version|stale unpublished-release prose"):
                RELEASE.main(["--skip-validation", "--allow-dirty"])
            build.assert_not_called()

    def test_neutral_block_cannot_hide_stale_install_or_current_news_prose(self):
        for name in ("README.md", "NEWS.md"):
            path = self.root / name
            original = path.read_text()
            path.write_text(original + "\nUntil the `v1.2.3` release is published, use the bundle.\n")
            with patch.object(RELEASE, "build_archive") as build, self.assertRaisesRegex(
                    SystemExit, "stale unpublished-release prose"):
                RELEASE.main(["--skip-validation", "--allow-dirty"])
            build.assert_not_called()
            path.write_text(original)
        news = self.root / "NEWS.md"
        news.write_text(news.read_text() + "\n# Example 0.0.9\nOnce releases exist, use the archive.\n")
        RELEASE.require_neutral_source_prose("1.2.3")

    def test_published_targets_are_refused_without_modifying_files(self):
        cases = (("--state", "published"), ("tag",), ("manifest",))
        for case in cases:
            with self.subTest(case=case):
                if case == ("tag",):
                    self.git("tag", "v1.2.3")
                if case == ("manifest",):
                    self.git("tag", "-d", "v1.2.3")
                    (self.artifacts / "manifest.json").write_text(json.dumps(
                        {"version": "1.2.3", "release_state": "published"}))
                before = {p: p.read_bytes() for p in self.artifacts.iterdir()}
                args = list(case) if case[0] == "--state" else []
                with patch.object(RELEASE, "build_archive") as build, self.assertRaisesRegex(
                        SystemExit, "published|tagged"):
                    RELEASE.main(["--skip-validation", "--allow-dirty", *args])
                build.assert_not_called()
                self.assertEqual(before, {p: p.read_bytes() for p in self.artifacts.iterdir()})

    def test_a_superseded_archive_is_removed(self):
        stale = self.artifacts / "Example_0.0.9.tar.gz"
        stale.write_bytes(b"old")
        self.git("add", "-A")
        self.git("commit", "-qm", "previous bundle")
        self.commit = self.git("rev-parse", "HEAD")
        with patch.object(RELEASE, "run"):
            self.run_main(["--skip-validation"])
        self.assertFalse(stale.exists(), "the previous archive must not linger next to the new one")
        self.assertTrue((self.artifacts / "Example_1.2.3.tar.gz").is_file())

    def test_checksums_describe_the_files_that_were_written(self):
        import hashlib
        with patch.object(RELEASE, "run"):
            self.run_main(["--skip-validation"])
        manifest = json.loads((self.artifacts / "manifest.json").read_text())
        for name, recorded in manifest["files"].items():
            path = self.artifacts / name
            self.assertEqual(recorded["bytes"], path.stat().st_size)
            self.assertEqual(recorded["sha256"], hashlib.sha256(path.read_bytes()).hexdigest())

    # --- a resubmission of a refused version ----------------------------------

    def publish_first_bundle(self):
        """The repository after 1.2.3 was published, before CRAN refused it."""
        (self.artifacts / "manifest.json").write_text(json.dumps(
            {"package": "Example", "version": "1.2.3", "release_state": "published",
             "files": {"Example_1.2.3.tar.gz": {"bytes": 3, "sha256": "ab" * 32},
                       "Example-manual.pdf": {"bytes": 3, "sha256": "cd" * 32}}}))
        self.git("add", "-A")
        self.git("commit", "-qm", "publish 1.2.3")
        self.git("tag", "v1.2.3")
        self.commit = self.git("rev-parse", "HEAD")

    def test_a_refused_version_is_bundled_again_under_a_resubmission_tag(self):
        self.publish_first_bundle()
        with patch.object(RELEASE, "run"):
            status, output = self.run_main(["--skip-validation", "--release-tag", "v1.2.3-cran",
                                            "--supersedes-reason", "CRAN's pre-test refused the check time."])
        self.assertEqual(status, 0)
        manifest = json.loads((self.artifacts / "manifest.json").read_text())
        self.assertEqual(manifest["release_tag"], "v1.2.3-cran")
        self.assertEqual(manifest["release_state"], "prepared")
        self.assertEqual(manifest["supersedes"], {"release_tag": "v1.2.3", "sha256": "ab" * 32,
                                                  "reason": "CRAN's pre-test refused the check time."})
        readme = (self.artifacts / "README.md").read_text()
        self.assertIn("v1.2.3-cran", readme)
        self.assertIn("ab" * 32, readme)
        self.assertIn("git tag v1.2.3-cran", output)
        self.assertIn("--release-tag v1.2.3-cran", output)
        self.assertTrue(RELEASE.CHECKS.local_release_tag(self.root, "v1.2.3"), "the first release's tag is untouched")

    def test_an_ordinary_bundle_records_no_resubmission(self):
        with patch.object(RELEASE, "run"):
            self.run_main(["--skip-validation"])
        manifest = json.loads((self.artifacts / "manifest.json").read_text())
        self.assertNotIn("release_tag", manifest)
        self.assertNotIn("supersedes", manifest)

    def test_a_resubmission_needs_the_refused_bundle_a_reason_and_a_new_tag(self):
        self.publish_first_bundle()
        for label, args in (("the tag alone", ["--release-tag", "v1.2.3-cran"]),
                            ("the reason alone", ["--supersedes-reason", "refused"]),
                            ("a blank reason", ["--release-tag", "v1.2.3-cran", "--supersedes-reason", " "])):
            with self.subTest(case=label):
                with patch.object(RELEASE, "build_archive") as build, redirect_stdout(io.StringIO()), \
                        self.assertRaises(SystemExit) as error:
                    RELEASE.main(["--skip-validation", *args])
                self.assertEqual(error.exception.code, 2)
                build.assert_not_called()
        for label, args, message in (
                ("the version tag itself", ["--release-tag", "v1.2.3", "--supersedes-reason", "refused"],
                 "already exists"),
                ("another version", ["--release-tag", "v1.2.4-cran", "--supersedes-reason", "refused"],
                 "release_tag must be"),
                ("an empty suffix", ["--release-tag", "v1.2.3-", "--supersedes-reason", "refused"],
                 "release_tag must be")):
            with self.subTest(case=label):
                with patch.object(RELEASE, "build_archive") as build, self.assertRaisesRegex(SystemExit, message):
                    RELEASE.main(["--skip-validation", *args])
                build.assert_not_called()
        self.git("tag", "v1.2.3-cran")
        with patch.object(RELEASE, "build_archive") as build, self.assertRaisesRegex(SystemExit, "already exists"):
            RELEASE.main(["--skip-validation", "--release-tag", "v1.2.3-cran", "--supersedes-reason", "refused"])
        build.assert_not_called()

    def test_a_resubmission_without_a_published_bundle_is_refused(self):
        with patch.object(RELEASE, "build_archive") as build, \
                self.assertRaisesRegex(SystemExit, "No published 1.2.3 bundle"):
            RELEASE.main(["--skip-validation", "--release-tag", "v1.2.3-cran", "--supersedes-reason", "refused"])
        build.assert_not_called()

    # --- refusals ------------------------------------------------------------
    def test_a_dirty_tree_is_refused_unless_rehearsing(self):
        (self.root / "README.md").write_text(README + "uncommitted\n", encoding="utf-8")
        with patch.object(RELEASE, "run"), self.assertRaises(SystemExit) as raised:
            self.run_main(["--skip-validation"])
        self.assertIn("uncommitted changes", str(raised.exception))
        with patch.object(RELEASE, "run"):
            status, output = self.run_main(["--skip-validation", "--allow-dirty"])
        self.assertEqual(status, 0)
        self.assertIn("must not be published", output)
        self.assertEqual(self.git("tag", "-l"), "", "a rehearsal still tags nothing")

    def test_a_development_version_cannot_bundle_itself(self):
        (self.root / "DESCRIPTION").write_text(
            DESCRIPTION.replace("Version: 1.2.3", "Version: 1.2.3.9000"), encoding="utf-8")
        self.git("commit", "-qam", "development")
        with patch.object(RELEASE, "run"), self.assertRaises(SystemExit) as raised:
            self.run_main(["--skip-validation"])
        self.assertIn("development version", str(raised.exception))

    def test_a_checked_development_candidate_cannot_be_adopted(self):
        (self.root / "DESCRIPTION").write_text(
            DESCRIPTION.replace("Version: 1.2.3", "Version: 1.2.3.9000"), encoding="utf-8")
        self.git("commit", "-qam", "development")
        self.commit = self.git("rev-parse", "HEAD")
        directory = self.candidate_directory(version="1.2.3.9000", archive="Example_1.2.3.9000.tar.gz")
        (directory / "Example_1.2.3.tar.gz").rename(directory / "Example_1.2.3.9000.tar.gz")
        before = {p: p.read_bytes() for p in self.artifacts.iterdir()}
        with patch.object(RELEASE, "run") as run, patch.object(RELEASE, "build_archive") as build, \
                patch.object(RELEASE, "adopt_checked_candidate") as adopt, \
                self.assertRaisesRegex(SystemExit, "development version"):
            RELEASE.main(["--skip-validation", "--from-checked-candidate", str(directory)])
        run.assert_not_called()
        build.assert_not_called()
        adopt.assert_not_called()
        self.assertEqual(before, {p: p.read_bytes() for p in self.artifacts.iterdir()})

    def test_a_failing_step_stops_before_anything_is_published(self):
        def failing(step, command, cwd=None):
            raise SystemExit(f"{step} failed (exit 1); nothing was published")
        with patch.object(RELEASE, "run", failing), self.assertRaises(SystemExit) as raised:
            self.run_main([])
        self.assertIn("nothing was published", str(raised.exception))

    # --- nothing publishes ---------------------------------------------------
    def test_nothing_is_tagged_pushed_or_uploaded(self):
        with patch.object(RELEASE, "run"):
            status, output = self.run_main(["--skip-validation"])
        self.assertEqual(status, 0)
        self.assertEqual(self.git("tag", "-l"), "", "preparing a release must not create a tag")
        self.assertIn("Prepared, not published", output)
        self.assertIn("git tag v1.2.3", output)
        source = (ROOT / "scripts/prepare_release.py").read_text()
        for forbidden in ("git\", \"push", "gh release", "devtools::submit"):
            self.assertNotIn(forbidden, source,
                             "the orchestrator must not contain a publishing step")

    def test_a_dry_run_changes_no_tracked_file(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        target = Path(scratch.name) / "rehearsal"
        before = {path: path.read_text() for path in
                  (self.root / "README.md", self.root / "NEWS.md", self.artifacts / "README.md")}
        with patch.object(RELEASE, "run"):
            status, output = self.run_main(["--skip-validation", "--dry-run", str(target)])
        self.assertEqual(status, 0)
        self.assertIn("Dry run", output)
        for path, text in before.items():
            self.assertEqual(path.read_text(), text, f"{path.name} must be untouched by a dry run")
        self.assertFalse((self.artifacts / "manifest.json").exists())
        self.assertTrue((target / "manifest.json").is_file())
        self.assertEqual(json.loads((target / "manifest.json").read_text())["version"], "1.2.3")

    def test_dry_run_rejects_checkout_destinations(self):
        for target in (self.root, self.artifacts):
            with self.assertRaisesRegex(SystemExit, "outside the checkout"):
                self.run_main(["--skip-validation", "--dry-run", str(target)])

    def test_failed_verification_preserves_previous_bundle(self):
        previous = self.artifacts / "Example_0.0.9.tar.gz"
        previous.write_bytes(b"previous bundle")
        self.git("add", "-A")
        self.git("commit", "-qm", "previous")
        def fail(*args, **kwargs):
            raise SystemExit("verification failed")
        with patch.object(RELEASE, "run", fail), self.assertRaisesRegex(SystemExit, "verification failed"):
            self.run_main(["--skip-validation"])
        self.assertEqual(previous.read_bytes(), b"previous bundle")
        self.assertFalse((self.artifacts / "Example_1.2.3.tar.gz").exists())

    # --- the checked candidate can be adopted, never rebuilt ------------------
    def candidate_directory(self, report=None, **overrides):
        import hashlib
        directory = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: __import__("shutil").rmtree(directory, ignore_errors=True))
        archive = directory / "Example_1.2.3.tar.gz"
        archive.write_bytes(b"checked archive bytes")
        manifest = {"schema_version": 1, "package": "Example", "version": "1.2.3",
                    "source_commit": self.commit, "archive": archive.name,
                    "sha256": hashlib.sha256(archive.read_bytes()).hexdigest(),
                    "bytes": archive.stat().st_size, "build_r_version": "4.6.1",
                    "expected_data_kind": "public_llm_annotations"}
        manifest.update(overrides)
        (directory / "candidate.json").write_text(json.dumps(manifest), encoding="utf-8")
        if report is None:
            report = {"success": True, "r_devel_checked": True, "exact_archive_checked": True,
                      "pdf_manual_checked": True, "r_version": "4.7.0",
                      "r_cmd_check": {"errors": 0, "warnings": 0, "notes": 1},
                      "candidate": {"sha256": manifest["sha256"]}}
        if report is not False:
            (directory / "check_validation.json").write_text(json.dumps(report), encoding="utf-8")
        return directory

    def test_a_checked_candidate_is_adopted_unchanged(self):
        directory = self.candidate_directory()
        archive, manual = self.stub_builds()
        buffer = io.StringIO()
        with patch.object(RELEASE, "run"), patch.object(RELEASE, "build_archive") as build, manual, \
                redirect_stdout(buffer):
            status = RELEASE.main(["--skip-validation", "--from-checked-candidate", str(directory)])
        self.assertEqual(status, 0)
        build.assert_not_called()
        self.assertEqual((self.artifacts / "Example_1.2.3.tar.gz").read_bytes(), b"checked archive bytes")
        manifest = json.loads((self.artifacts / "manifest.json").read_text())
        self.assertEqual(manifest["source_commit"], self.commit)
        self.assertEqual(manifest["archive_provenance"]["origin"], "checked_candidate")
        self.assertEqual(manifest["archive_provenance"]["build_r_version"], "4.6.1")
        self.assertEqual(manifest["archive_provenance"]["checked_r_version"], "4.7.0")
        self.assertEqual(manifest["archive_provenance"]["check_report_sha256"],
                         RELEASE.digest(directory / "check_validation.json"))
        self.assertEqual(manifest["archive_provenance"]["r_cmd_check"]["notes"], 1)
        self.assertEqual(manifest["files"]["Example_1.2.3.tar.gz"]["sha256"],
                         json.loads((directory / "candidate.json").read_text())["sha256"])
        self.assertIn("Adopt the checked candidate archive unchanged", buffer.getvalue())
        del archive

    def test_adoption_preserves_maintenance_exception_and_actual_note_count(self):
        directory = self.candidate_directory()
        report_path = directory / "check_validation.json"
        report = json.loads(report_path.read_text())
        reason = "CRAN requested noLD correction before 2026-10-26"
        report["cran_requested_maintenance"] = reason
        report["r_cmd_check"].update({"allowed_notes": ["CRAN incoming feasibility: Days since last update: 1; explicitly requested CRAN maintenance"],
            "note_exceptions": [{"policy": "cran_requested_maintenance", "reason": reason,
                                 "check": "CRAN incoming feasibility", "message": "Days since last update: 1",
                                 "days_since_last_update": 1}]})
        report_path.write_text(json.dumps(report))
        work = directory / "adopted"
        work.mkdir()
        adopted, provenance = RELEASE.adopt_checked_candidate(directory, "Example", "1.2.3", self.commit, work)
        self.assertEqual(adopted.read_bytes(), (directory / "Example_1.2.3.tar.gz").read_bytes())
        self.assertEqual(provenance["r_cmd_check"], report["r_cmd_check"])
        self.assertEqual(provenance["cran_requested_maintenance"], reason)
        self.assertEqual(provenance["check_report_sha256"], RELEASE.digest(report_path))

    def test_a_candidate_from_another_commit_or_with_other_bytes_is_refused(self):
        cases = {"different source commit": {"source_commit": "0" * 40},
                 "SHA-256": {"sha256": "0" * 64},
                 "not this package version": {"version": "1.2.4", "archive": "Example_1.2.4.tar.gz"}}
        for expected, overrides in cases.items():
            with self.subTest(case=expected):
                directory = self.candidate_directory(**overrides)
                before = {p: p.read_bytes() for p in self.artifacts.iterdir()}
                with patch.object(RELEASE, "run"), patch.object(RELEASE, "build_archive") as build, \
                        self.assertRaisesRegex(SystemExit, expected):
                    RELEASE.main(["--skip-validation", "--from-checked-candidate", str(directory)])
                build.assert_not_called()
                self.assertEqual(before, {p: p.read_bytes() for p in self.artifacts.iterdir()})

    def test_a_candidate_without_a_successful_check_report_is_refused(self):
        passing = {"success": True, "r_devel_checked": True, "exact_archive_checked": True,
                   "pdf_manual_checked": True, "r_version": "4.7.0",
                   "r_cmd_check": {"errors": 0, "warnings": 0, "notes": 1}}
        cases = {"no check_validation.json": False,
                 "does not record a successful": {**passing, "success": False},
                 "zero errors and warnings": {**passing, "r_cmd_check": {"errors": 1, "warnings": 0}},
                 "R-devel": {**passing, "r_devel_checked": False},
                 "different archive": {**passing, "candidate": {"sha256": "0" * 64}}}
        for expected, report in cases.items():
            with self.subTest(case=expected):
                if isinstance(report, dict) and "candidate" not in report:
                    directory = self.candidate_directory(report=report)
                    manifest = json.loads((directory / "candidate.json").read_text())
                    report["candidate"] = {"sha256": manifest["sha256"]}
                    (directory / "check_validation.json").write_text(json.dumps(report), encoding="utf-8")
                else:
                    directory = self.candidate_directory(report=report)
                before = {p: p.read_bytes() for p in self.artifacts.iterdir()}
                with patch.object(RELEASE, "run"), patch.object(RELEASE, "build_archive") as build, \
                        self.assertRaisesRegex(SystemExit, expected):
                    RELEASE.main(["--skip-validation", "--from-checked-candidate", str(directory)])
                build.assert_not_called()
                self.assertEqual(before, {p: p.read_bytes() for p in self.artifacts.iterdir()})

    def test_a_locally_built_archive_records_its_origin(self):
        with patch.object(RELEASE, "run"):
            self.run_main(["--skip-validation"])
        manifest = json.loads((self.artifacts / "manifest.json").read_text())
        self.assertEqual(manifest["archive_provenance"], {"origin": "built_here"})

    # --- validation is run unless explicitly skipped --------------------------
    def test_source_validation_runs_by_default(self):
        with patch.object(RELEASE, "run") as runner:
            self.run_main([])
        steps = [call.args[0] for call in runner.call_args_list]
        self.assertIn("Validate public sources", steps)
        # Preparing a bundle writes files, so start the second run from a clean
        # tree rather than from the first run's output.
        self.git("add", "-A")
        self.git("commit", "-qm", "prepared bundle")
        with patch.object(RELEASE, "run") as runner:
            self.run_main(["--skip-validation"])
        self.assertNotIn("Validate public sources", [call.args[0] for call in runner.call_args_list])

    def test_maintenance_request_reaches_source_validation_without_rewriting_candidate_evidence(self):
        reason = "CRAN requested correction of the 0.2.0 noLD ERROR before 2026-10-26"
        directory = self.candidate_directory()
        check_bytes = (directory / "check_validation.json").read_bytes()
        with patch.object(RELEASE, "run") as runner:
            status, output = self.run_main(["--from-checked-candidate", str(directory),
                                           "--cran-requested-maintenance", reason])
        self.assertEqual(status, 0)
        commands = [call.args[1] for call in runner.call_args_list if call.args[0] == "Validate public sources"]
        self.assertEqual(len(commands), 1)
        self.assertIn("--as-cran", commands[0])
        self.assertEqual(commands[0][commands[0].index("--cran-requested-maintenance") + 1], reason)
        manifest = json.loads((self.artifacts / "manifest.json").read_text())
        self.assertEqual(manifest["preparation_validation"], {"scope": "source", "as_cran": True,
                                                              "cran_requested_maintenance": reason})
        self.assertEqual(manifest["archive_provenance"]["r_cmd_check"], json.loads(check_bytes)["r_cmd_check"])
        self.assertNotIn("cran_requested_maintenance", manifest["archive_provenance"])
        self.assertEqual((directory / "check_validation.json").read_bytes(), check_bytes)
        self.assertIn(json.dumps(reason), output)

    def test_adoption_preserves_early_update_reason_under_its_own_name(self):
        directory = self.candidate_directory()
        report_path = directory / "check_validation.json"
        report = json.loads(report_path.read_text())
        reason = "Reference manual layout, submitted within seven days of the last publication"
        report["maintainer_early_update"] = reason
        report["r_cmd_check"].update({"allowed_notes": ["CRAN incoming feasibility: Days since last update: 1; early maintainer update with a recorded reason"],
            "note_exceptions": [{"policy": "maintainer_early_update", "reason": reason,
                                 "check": "CRAN incoming feasibility", "message": "Days since last update: 1",
                                 "days_since_last_update": 1}]})
        report_path.write_text(json.dumps(report))
        work = directory / "adopted"
        work.mkdir()
        adopted, provenance = RELEASE.adopt_checked_candidate(directory, "Example", "1.2.3", self.commit, work)
        self.assertEqual(adopted.read_bytes(), (directory / "Example_1.2.3.tar.gz").read_bytes())
        self.assertEqual(provenance["r_cmd_check"], report["r_cmd_check"])
        self.assertEqual(provenance["maintainer_early_update"], reason)
        self.assertNotIn("cran_requested_maintenance", provenance)

    def test_early_update_reaches_source_validation_and_the_manifest_record(self):
        reason = "Reference manual layout, submitted within seven days of the last publication"
        directory = self.candidate_directory()
        check_bytes = (directory / "check_validation.json").read_bytes()
        with patch.object(RELEASE, "run") as runner:
            status, output = self.run_main(["--from-checked-candidate", str(directory),
                                           "--maintainer-early-update", reason])
        self.assertEqual(status, 0)
        commands = [call.args[1] for call in runner.call_args_list if call.args[0] == "Validate public sources"]
        self.assertEqual(len(commands), 1)
        self.assertIn("--as-cran", commands[0])
        self.assertNotIn("--cran-requested-maintenance", commands[0])
        self.assertEqual(commands[0][commands[0].index("--maintainer-early-update") + 1], reason)
        manifest = json.loads((self.artifacts / "manifest.json").read_text())
        self.assertEqual(manifest["preparation_validation"], {"scope": "source", "as_cran": True,
                                                              "maintainer_early_update": reason})
        self.assertEqual((directory / "check_validation.json").read_bytes(), check_bytes)
        self.assertIn(json.dumps(reason), output)

    def test_early_update_preparation_refuses_empty_reason_skipped_validation_or_a_second_reason(self):
        for argv in (["--maintainer-early-update", " "],
                     ["--skip-validation", "--maintainer-early-update", "Layout correction"],
                     ["--maintainer-early-update", "Layout correction",
                      "--cran-requested-maintenance", "CRAN correction request"]):
            with self.subTest(argv=argv), patch.object(RELEASE, "run") as runner, self.assertRaises(SystemExit):
                RELEASE.main(argv)
            runner.assert_not_called()

    def test_maintenance_preparation_refuses_empty_reason_or_skipped_validation(self):
        for argv in (["--cran-requested-maintenance", " "],
                     ["--skip-validation", "--cran-requested-maintenance", "CRAN correction request"]):
            with self.subTest(argv=argv), patch.object(RELEASE, "run") as runner, self.assertRaises(SystemExit):
                RELEASE.main(argv)
            runner.assert_not_called()

    def test_the_requested_interpreter_builds_validates_and_is_not_taken_from_path(self):
        # A validation run that stages a rehearsal passes the interpreter it
        # resolved; preparation must build, render and validate with that one.
        seen = []

        def archive(package, version, work, rscript="Rscript"):
            seen.append(("archive", rscript))
            path = work / f"{package}_{version}.tar.gz"
            path.write_bytes(b"archive bytes")
            return path

        def manual(package, work, rscript="Rscript"):
            seen.append(("manual", rscript))
            path = work / f"{package}-manual.pdf"
            path.write_bytes(b"%PDF-1.4\nmanual\n")
            return path

        with patch.object(RELEASE, "build_archive", archive), patch.object(RELEASE, "build_manual", manual), \
                patch.object(RELEASE, "run") as runner, redirect_stdout(io.StringIO()):
            self.assertEqual(RELEASE.main(["--rscript", "/custom/Rscript"]), 0)
        self.assertEqual(seen, [("archive", "/custom/Rscript"), ("manual", "/custom/Rscript")])
        for step in ("Validate public sources", "Audit public content"):
            commands = [call.args[1] for call in runner.call_args_list if call.args[0] == step]
            self.assertEqual(len(commands), 1, step)
            self.assertEqual(commands[0][commands[0].index("--rscript") + 1], "/custom/Rscript", step)
        # The real build steps invoke exactly the interpreter they were given.
        with tempfile.TemporaryDirectory() as directory:
            with patch.object(RELEASE.subprocess, "check_output", return_value="/r/bin/R") as query, \
                    patch.object(RELEASE, "run") as build, self.assertRaises(SystemExit):
                RELEASE.build_archive("Gtheory4LLM", "0.9.0", Path(directory), rscript="/custom/Rscript")
            self.assertEqual(query.call_args.args[0][:2], ["/custom/Rscript", "--vanilla"])
            # The R binary is a path the interpreter reported, so it is compared
            # as a path: Windows renders it with its own separators.
            self.assertEqual(Path(build.call_args.args[1][0]), Path("/r/bin/R"))
            self.assertEqual(build.call_args.args[1][1:3], ["CMD", "build"])
            with patch.object(RELEASE, "run") as build, self.assertRaises(SystemExit):
                RELEASE.build_manual("Gtheory4LLM", Path(directory), rscript="/custom/Rscript")
            self.assertEqual(build.call_args.args[1][:2], ["/custom/Rscript", "--vanilla"])

    def test_the_bundle_is_verified_after_it_is_written(self):
        with patch.object(RELEASE, "run") as runner:
            self.run_main(["--skip-validation"])
        steps = [call.args[0] for call in runner.call_args_list]
        self.assertIn("Verify the bundle against its source commit and the release identity", steps)
        self.assertIn("Audit public content", steps)


class DescriptionFieldTests(unittest.TestCase):
    def test_continuation_lines_are_folded(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "DESCRIPTION").write_text(DESCRIPTION, encoding="utf-8")
            with patch.object(RELEASE, "ROOT", root):
                self.assertEqual(RELEASE.description_field("Version"), "1.2.3")
                self.assertEqual(RELEASE.description_field("Description"),
                                 "A description that continues onto a second line.")
                with self.assertRaises(SystemExit):
                    RELEASE.description_field("Absent")

    def test_the_real_description_is_the_only_version_source(self):
        source = (ROOT / "scripts/prepare_release.py").read_text()
        version = RELEASE.description_field("Version")
        self.assertNotIn(version, source,
                         "the released version must not appear literally in the orchestrator")


if __name__ == "__main__":
    unittest.main()
