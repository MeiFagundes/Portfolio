"""Publishing gate and deployment matrix checks for the CI workflow.

The eligibility decision is executed here as the same shell script CI runs, so
the success/failure matrix is evidence about the real gate instead of a copy of
it. Nothing in this module deploys, authenticates or contacts Firebase.
"""

import os
import re
import subprocess
import tempfile
import unittest

import workflow_model


WORKFLOW = workflow_model.workflow_text()
CHANGES_JOB = workflow_model.job(WORKFLOW, "changes")
VERIFY_JOB = workflow_model.job(WORKFLOW, "verify-app")
CONTENT_JOB = workflow_model.job(WORKFLOW, "deploy-content")
VALIDATION_JOB = workflow_model.job(WORKFLOW, "validate-scripts")
ELIGIBILITY_JOB = workflow_model.job(WORKFLOW, "publish-eligibility")
APP_JOB = workflow_model.job(WORKFLOW, "deploy-app")
GATE_JOB = workflow_model.job(WORKFLOW, "verification-gate")

GUARD = workflow_model.run_script(ELIGIBILITY_JOB, "Decide app publishing eligibility")

ELIGIBLE = "eligible"
NOT_APPLICABLE = "not applicable"
BLOCKED = "blocked"

# A push that changes app files only, with every other job in its normal state.
APP_ONLY = {
    "EVENT_NAME": "push",
    "REF": "refs/heads/develop",
    "APP_CHANGED": "true",
    "CONTENT_CHANGED": "false",
    "VALIDATION_CHANGED": "false",
    "CHANGES_RESULT": "success",
    "CONTENT_VALIDATION_RESULT": "skipped",
    "SCRIPT_VALIDATION_RESULT": "skipped",
    "APP_VERIFICATION_RESULT": "success",
    "CONTENT_DEPLOY_RESULT": "skipped",
}

# A push that changes both app and content, validated and published.
WITH_CONTENT = {
    **APP_ONLY,
    "CONTENT_CHANGED": "true",
    "CONTENT_VALIDATION_RESULT": "success",
    "CONTENT_DEPLOY_RESULT": "success",
}

CASES = [
    # AC-6f row 1: no content changes, content jobs skipped by design.
    ("app-only develop", {}, ELIGIBLE),
    ("app-only master", {"REF": "refs/heads/master"}, ELIGIBLE),
    ("app-only pull request", {"EVENT_NAME": "pull_request"}, NOT_APPLICABLE),
    ("content-only push", {**APP_ONLY, "APP_CHANGED": "false", "CONTENT_CHANGED": "true",
                           "CONTENT_VALIDATION_RESULT": "success",
                           "CONTENT_DEPLOY_RESULT": "success"}, NOT_APPLICABLE),
    # AC-6f row 2: content changed and both content jobs succeeded.
    ("app and content published on develop", WITH_CONTENT, ELIGIBLE),
    ("app and content published on master",
     {**WITH_CONTENT, "REF": "refs/heads/master"}, ELIGIBLE),
    # AC-6f row 3: validation did not succeed, so content publishing skipped.
    ("content validation failed", {**WITH_CONTENT, "CONTENT_VALIDATION_RESULT": "failure",
                                   "CONTENT_DEPLOY_RESULT": "skipped"}, BLOCKED),
    ("content validation cancelled", {**WITH_CONTENT, "CONTENT_VALIDATION_RESULT": "cancelled",
                                      "CONTENT_DEPLOY_RESULT": "skipped"}, BLOCKED),
    ("content validation skipped despite content change",
     {**WITH_CONTENT, "CONTENT_VALIDATION_RESULT": "skipped",
      "CONTENT_DEPLOY_RESULT": "skipped"}, BLOCKED),
    # AC-6f row 4: publishing failed, was cancelled, or was skipped.
    ("content publishing failed", {**WITH_CONTENT, "CONTENT_DEPLOY_RESULT": "failure"}, BLOCKED),
    ("content publishing cancelled", {**WITH_CONTENT, "CONTENT_DEPLOY_RESULT": "cancelled"}, BLOCKED),
    ("content publishing skipped after validation", {**WITH_CONTENT, "CONTENT_DEPLOY_RESULT": "skipped"},
     BLOCKED),
    # AC-6f row 5: classification failed or is unclear.
    ("change classification failed",
     {**APP_ONLY, "CHANGES_RESULT": "failure", "CONTENT_CHANGED": ""}, BLOCKED),
    ("change classification cancelled",
     {**APP_ONLY, "CHANGES_RESULT": "cancelled", "CONTENT_CHANGED": ""}, BLOCKED),
    ("content classification missing", {**APP_ONLY, "CONTENT_CHANGED": ""}, BLOCKED),
    ("content classification unexpected", {**APP_ONLY, "CONTENT_CHANGED": "maybe"}, BLOCKED),
    ("content classification wrong case", {**APP_ONLY, "CONTENT_CHANGED": "True"}, BLOCKED),
    ("app classification missing", {**APP_ONLY, "APP_CHANGED": ""}, BLOCKED),
    ("validation classification missing", {**APP_ONLY, "VALIDATION_CHANGED": ""}, BLOCKED),
    ("validation tests failed", {**APP_ONLY, "VALIDATION_CHANGED": "true",
                                   "SCRIPT_VALIDATION_RESULT": "failure"}, BLOCKED),
    ("validation tests skipped after workflow change",
     {**APP_ONLY, "VALIDATION_CHANGED": "true", "SCRIPT_VALIDATION_RESULT": "skipped"}, BLOCKED),
    ("validation tests ran without a matching change",
     {**APP_ONLY, "VALIDATION_CHANGED": "false", "SCRIPT_VALIDATION_RESULT": "success"}, BLOCKED),
    ("app and validation checks succeeded",
     {**APP_ONLY, "VALIDATION_CHANGED": "true", "SCRIPT_VALIDATION_RESULT": "success"}, ELIGIBLE),
    # App verification must succeed irrespective of the content result.
    ("app verification failed", {**APP_ONLY, "APP_VERIFICATION_RESULT": "failure"}, BLOCKED),
    ("app verification cancelled", {**APP_ONLY, "APP_VERIFICATION_RESULT": "cancelled"}, BLOCKED),
    ("app verification skipped", {**APP_ONLY, "APP_VERIFICATION_RESULT": "skipped"}, BLOCKED),
    ("app verification failed with content published",
     {**WITH_CONTENT, "APP_VERIFICATION_RESULT": "failure"}, BLOCKED),
    # Workflow drift: a content job ran although no content changed.
    ("content validation ran without content change",
     {**APP_ONLY, "CONTENT_VALIDATION_RESULT": "success"}, BLOCKED),
    ("content publishing ran without content change",
     {**APP_ONLY, "CONTENT_DEPLOY_RESULT": "success"}, BLOCKED),
    ("content publishing failed without content change",
     {**APP_ONLY, "CONTENT_DEPLOY_RESULT": "failure"}, BLOCKED),
    # Non-publishing refs and events stay non-publishing, not blocked.
    ("push on a non-publishing branch", {**APP_ONLY, "REF": "refs/heads/feature"}, NOT_APPLICABLE),
    ("manual dispatch", {**APP_ONLY, "EVENT_NAME": "workflow_dispatch"}, NOT_APPLICABLE),
]


def decide(overrides):
    """Run the workflow guard with the given job outcomes."""
    environment = dict(os.environ)
    environment.pop("GITHUB_OUTPUT", None)
    environment.update(APP_ONLY)
    environment.update(overrides)
    with tempfile.TemporaryDirectory() as directory:
        script = os.path.join(directory, "decide.sh")
        output = os.path.join(directory, "github_output")
        with open(script, "w", encoding="utf-8") as handle:
            handle.write(GUARD)
        with open(output, "w", encoding="utf-8") as handle:
            handle.write("")
        environment["GITHUB_OUTPUT"] = output
        completed = subprocess.run(
            ["bash", "-e", script],
            env=environment,
            capture_output=True,
            text=True,
            timeout=60,
        )
        with open(output, encoding="utf-8") as handle:
            outputs = {line.strip() for line in handle if line.strip()}
    return completed, outputs


class PublishEligibilityMatrixTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.results = {}
        for name, overrides, _ in CASES:
            cls.results[name] = decide(overrides)

    def test_guard_script_is_present(self):
        self.assertIn("eligible=true", GUARD)
        self.assertIn("GITHUB_OUTPUT", GUARD)

    def test_matrix(self):
        for name, _, expected in CASES:
            with self.subTest(case=name):
                completed, outputs = self.results[name]
                if expected == ELIGIBLE:
                    self.assertEqual(completed.returncode, 0, completed.stderr)
                    self.assertIn("eligible=true", outputs)
                elif expected == NOT_APPLICABLE:
                    self.assertEqual(completed.returncode, 0, completed.stderr)
                    self.assertNotIn("eligible=true", outputs)
                else:
                    self.assertNotEqual(completed.returncode, 0, completed.stdout)
                    self.assertNotIn("eligible=true", outputs)
                    self.assertIn("::error::App publishing is blocked:", completed.stdout)

    def test_blocked_cases_name_the_failing_check(self):
        messages = {
            "content validation failed": "content changed but validation did not succeed",
            "content validation cancelled": "content changed but validation did not succeed",
            "content publishing failed": "content publishing did not succeed",
            "content publishing skipped after validation": "content publishing did not succeed",
            "content classification missing": "content change classification is unclear",
            "change classification failed": "change classification did not succeed",
            "app verification failed": "app verification did not succeed",
        }
        for name, expected_message in messages.items():
            with self.subTest(case=name):
                completed, _ = self.results[name]
                self.assertIn(expected_message, completed.stdout)


class PublishEligibilityJobTest(unittest.TestCase):
    def test_decision_runs_as_the_first_step(self):
        first_step = next(
            line.strip() for line in ELIGIBILITY_JOB if line.strip().startswith("- name:")
        )
        self.assertEqual(first_step, "- name: Decide app publishing eligibility")

    def test_decision_is_evaluated_even_when_content_jobs_are_skipped(self):
        self.assertIn("always()", workflow_model.scalar(ELIGIBILITY_JOB, "if"))

    def test_decision_depends_on_both_content_jobs(self):
        dependencies = workflow_model.needs(ELIGIBILITY_JOB)
        for required in (
            "changes",
            "validate-content",
            "validate-scripts",
            "verify-app",
            "deploy-content",
        ):
            with self.subTest(job=required):
                self.assertIn(required, dependencies)

    def test_decision_exposes_an_eligibility_output(self):
        block = "\n".join(ELIGIBILITY_JOB)
        self.assertRegex(block, r"outputs:\s*\n\s+eligible: \$\{\{ steps\.decide\.outputs\.eligible \}\}")

    def test_app_job_requires_eligibility_and_never_accepts_skipped(self):
        condition = workflow_model.scalar(APP_JOB, "if")
        for fragment in (
            "always()",
            "github.event_name == 'push'",
            "needs.changes.result == 'success'",
            "needs.changes.outputs.app == 'true'",
            "needs.verify-app.result == 'success'",
            "needs.publish-eligibility.result == 'success'",
            "needs.publish-eligibility.outputs.eligible == 'true'",
            "refs/heads/develop",
            "refs/heads/master",
        ):
            with self.subTest(fragment=fragment):
                self.assertIn(fragment, condition)
        self.assertNotIn("skipped", condition)
        self.assertNotIn("deploy-content.result", condition)

    def test_app_job_depends_on_the_eligibility_decision(self):
        dependencies = workflow_model.needs(APP_JOB)
        for required in ("changes", "verify-app", "deploy-content", "publish-eligibility"):
            with self.subTest(job=required):
                self.assertIn(required, dependencies)

    def test_no_step_tolerates_a_failure(self):
        self.assertNotIn("continue-on-error", WORKFLOW)

    def test_content_publishing_rules_are_unchanged(self):
        condition = workflow_model.scalar(CONTENT_JOB, "if")
        self.assertIn("github.event_name == 'push'", condition)
        self.assertIn("needs.changes.outputs.content == 'true'", condition)
        self.assertIn("refs/heads/develop", condition)
        self.assertIn("refs/heads/master", condition)


class DeploymentMatrixTest(unittest.TestCase):
    def test_publishing_requires_a_push(self):
        for lines in (CONTENT_JOB, APP_JOB):
            with self.subTest(job=lines[0].strip()):
                self.assertIn("github.event_name == 'push'", workflow_model.scalar(lines, "if"))

    def test_workflow_triggers_on_both_publishing_branches(self):
        prologue = WORKFLOW.split("\njobs:", 1)[0]
        self.assertEqual(prologue.count("branches: [develop, master]"), 2)
        self.assertIn("push:", prologue)
        self.assertIn("pull_request:", prologue)

    def test_change_filters_still_cover_shared_hosting_config(self):
        text = "\n".join(CHANGES_JOB)
        app_filter, remainder = re.split(r"\n\s+content:\s*\n", text, maxsplit=1)
        content_filter, validation_filter = re.split(
            r"\n\s+validation:\s*\n", remainder, maxsplit=1
        )
        for pattern in ("lib/**", "pubspec.yaml", "firebase.json", ".firebaserc",
                        "analysis_options.yaml"):
            with self.subTest(filter="app", pattern=pattern):
                self.assertIn(f"- '{pattern}'", app_filter)
        for pattern in ("content/**", "firebase.json", ".firebaserc",
                        "scripts/validate_content.py", "scripts/tests/**",
                        "schemas/projects.schema.json", "scripts/content_v3.py",
                        "scripts/generate_content.py", "scripts/requirements-content.txt"):
            with self.subTest(filter="content", pattern=pattern):
                self.assertIn(f"- '{pattern}'", content_filter)
        for pattern in (".github/workflows/**", "scripts/**"):
            with self.subTest(filter="validation", pattern=pattern):
                self.assertIn(f"- '{pattern}'", validation_filter)
        self.assertNotIn(".github/workflows/**", app_filter)
        self.assertNotIn(".github/workflows/**", content_filter)
        for pattern in ("lib/l10n/app_pt.arb", "lib/l10n/app_en.arb"):
            self.assertIn(f"- '{pattern}'", validation_filter)
            self.assertNotIn(pattern, content_filter)

    def test_workflow_only_changes_run_scripts_and_app_checks_without_publishing(self):
        self.assertIn("needs.changes.outputs.validation == 'true'",
                      workflow_model.scalar(VALIDATION_JOB, "if"))
        validation_text = "\n".join(VALIDATION_JOB)
        self.assertIn("python -m unittest discover -s scripts/tests", validation_text)
        self.assertNotIn("firebase deploy", validation_text)
        self.assertNotIn("hosting:channel:deploy", validation_text)
        verify_condition = workflow_model.scalar(VERIFY_JOB, "if")
        self.assertIn("needs.changes.outputs.validation == 'true'", verify_condition)
        self.assertIn("needs.changes.outputs.app == 'true'", verify_condition)

    def test_publishing_targets_per_branch(self):
        app_text = "\n".join(APP_JOB)
        content_text = "\n".join(CONTENT_JOB)
        self.assertIn("--only hosting:app --project", app_text)
        self.assertIn(
            "firebase hosting:channel:deploy develop --expires 7d --only app", app_text
        )
        self.assertIn("--only hosting:contentDev --project", content_text)
        self.assertIn("--only hosting:content --project", content_text)
        self.assertLess(
            content_text.index("--only hosting:content --project"),
            content_text.index('scripts/verify_hosted_content.py --branch "$GITHUB_REF_NAME"'),
        )

    def test_publish_steps_are_branch_guarded(self):
        for lines, steps in (
            (APP_JOB, ("Deploy production site", "Publish stable development preview")),
            (CONTENT_JOB, ("Publish development content", "Publish production content")),
        ):
            for name in steps:
                with self.subTest(step=name):
                    condition = workflow_model.scalar(workflow_model.step(lines, name), "if")
                    self.assertRegex(condition, r"refs/heads/(develop|master)")

    def test_publishing_only_happens_in_the_publishing_jobs(self):
        deploy_lines = {
            line
            for line in WORKFLOW.splitlines()
            if "firebase deploy --only" in line or "firebase hosting:channel:deploy" in line
        }
        self.assertTrue(deploy_lines)
        self.assertLessEqual(deploy_lines, set(APP_JOB) | set(CONTENT_JOB))

    def test_verification_gate_is_preserved(self):
        dependencies = workflow_model.needs(GATE_JOB)
        for required in (
            "changes",
            "validate-content",
            "validate-scripts",
            "verify-app",
            "deploy-content",
            "deploy-app",
        ):
            with self.subTest(job=required):
                self.assertIn(required, dependencies)

    def test_flutter_pin_matches_the_documented_sdk(self):
        self.assertEqual(workflow_model.scalar(VERIFY_JOB, "flutter-version"), "'3.50.3'")

    def test_app_promotion_verifies_hosted_content_before_deploy(self):
        text = "\n".join(APP_JOB)
        guard = workflow_model.run_script(
            APP_JOB, "Verify hosted content before app promotion"
        )
        self.assertIn(
            'scripts/verify_hosted_content.py --branch "$GITHUB_REF_NAME"', guard
        )
        self.assertLess(
            text.index("Verify hosted content before app promotion"),
            text.index("Deploy production site"),
        )
        self.assertLess(
            text.index("Verify hosted content before app promotion"),
            text.index("Publish stable development preview"),
        )

    def test_verification_builds_both_outputs_with_environment_content(self):
        text = "\n".join(VERIFY_JOB)
        self.assertIn("meifagundesdotcom-content-dev.web.app/v3/projects.json", text)
        self.assertIn("meifagundesdotcom-content.web.app/v3/projects.json", text)
        self.assertNotIn("/v2/projects.json", text)
        self.assertRegex(
            re.sub(r"\s+", " ", text),
            r"github\.ref == 'refs/heads/develop' && "
            r"'https://meifagundesdotcom-content-dev\.web\.app/v3/projects\.json' "
            r"\|\| 'https://meifagundesdotcom-content\.web\.app/v3/projects\.json'",
        )
        for name in (
            "Build Wasm web app",
            "Build development Wasm web app",
            "Build pull request Wasm web app",
            "Build JavaScript compatibility web app",
        ):
            with self.subTest(step=name):
                script = workflow_model.run_script(VERIFY_JOB, name)
                self.assertIn(
                    '--dart-define=PORTFOLIO_CONTENT_URL="$PORTFOLIO_CONTENT_URL"',
                    script,
                )
        self.assertIn("name: portfolio-web-js-${{ github.sha }}", text)
        self.assertIn("path: build/web-js/", text)


GATE = workflow_model.run_script(GATE_JOB, "Check all required jobs")
GATE_BASE = {
    "EVENT_NAME": "push",
    "REF_NAME": "refs/heads/develop",
    "APP_CHANGED": "true",
    "CONTENT_CHANGED": "false",
    "VALIDATION_CHANGED": "false",
    "CHANGES_RESULT": "success",
    "CONTENT_VALIDATION_RESULT": "skipped",
    "SCRIPT_VALIDATION_RESULT": "skipped",
    "APP_VERIFICATION_RESULT": "success",
    "CONTENT_DEPLOY_RESULT": "skipped",
    "APP_DEPLOY_RESULT": "success",
}


def run_gate(overrides):
    environment = dict(os.environ)
    environment.update(GATE_BASE)
    environment.update(overrides)
    with tempfile.TemporaryDirectory() as directory:
        script = os.path.join(directory, "gate.sh")
        with open(script, "w", encoding="utf-8") as handle:
            handle.write(GATE)
        return subprocess.run(
            ["bash", "-e", script],
            env=environment,
            capture_output=True,
            text=True,
            timeout=60,
        )


class VerificationGateTest(unittest.TestCase):
    def test_gate_executes_with_the_same_literal_classifications(self):
        self.assertIn('case "$APP_CHANGED"', GATE)
        self.assertIn('case "$CONTENT_CHANGED"', GATE)
        self.assertIn('case "$VALIDATION_CHANGED"', GATE)
        self.assertIn('test "$SCRIPT_VALIDATION_RESULT" = success', GATE)

    def test_gate_matrix(self):
        cases = [
            ("successful app push", {}, True),
            ("successful workflow-only pull request",
             {"EVENT_NAME": "pull_request", "APP_CHANGED": "false",
              "APP_DEPLOY_RESULT": "skipped", "VALIDATION_CHANGED": "true",
              "SCRIPT_VALIDATION_RESULT": "success"}, True),
            ("empty app classification", {"APP_CHANGED": ""}, False),
            ("empty content classification", {"CONTENT_CHANGED": ""}, False),
            ("empty validation classification", {"VALIDATION_CHANGED": ""}, False),
            ("failed workflow tests",
             {"VALIDATION_CHANGED": "true", "SCRIPT_VALIDATION_RESULT": "failure"}, False),
            ("workflow tests ran without validation changes",
             {"SCRIPT_VALIDATION_RESULT": "success"}, False),
            ("app verification ran without app or validation changes",
             {"APP_CHANGED": "false"}, False),
            ("content validation ran without content changes",
             {"CONTENT_VALIDATION_RESULT": "success"}, False),
            ("blocked app deploy", {"APP_DEPLOY_RESULT": "skipped"}, False),
            ("failed content validation",
             {"CONTENT_CHANGED": "true", "CONTENT_VALIDATION_RESULT": "failure",
              "CONTENT_DEPLOY_RESULT": "skipped"}, False),
        ]
        for name, overrides, expected_success in cases:
            with self.subTest(case=name):
                completed = run_gate(overrides)
                self.assertEqual(completed.returncode == 0, expected_success,
                                 completed.stderr)


if __name__ == "__main__":
    unittest.main()
