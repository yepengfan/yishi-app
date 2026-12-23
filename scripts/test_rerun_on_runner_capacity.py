import io
import json
import os
import unittest
from copy import deepcopy
from unittest.mock import Mock, patch

from rerun_on_runner_capacity import github_request, rerun_if_eligible


REPOSITORY = "yepengfan/yishi-app"
RUN_PATH = f"/repos/{REPOSITORY}/actions/runs/48623166389"
ANNOTATIONS_PATH = f"/repos/{REPOSITORY}/check-runs/149426631571/annotations"

# Selected fields from validate run 48623166389, attempt 1.
CAPACITY_RUN = {
    "id": 48623166389,
    "path": ".github/workflows/ci.yml",
    "run_attempt": 1,
    "status": "completed",
    "conclusion": "failure",
}
CAPACITY_JOBS = [
    {
        "name": "apple-checks",
        "status": "completed",
        "conclusion": "cancelled",
        "started_at": "2026-12-10T19:01:26Z",
        "labels": ["macos-26"],
        "runner_id": 0,
        "runner_name": "",
        "steps": [],
        "check_run_url": f"https://api.github.com{ANNOTATIONS_PATH.removesuffix('/annotations')}",
    },
    {"name": "repo-checks", "status": "completed", "conclusion": "success"},
    {
        "name": "verify",
        "status": "completed",
        "conclusion": "failure",
        "steps": [
            {"name": "Set up job", "conclusion": "success"},
            {"name": "Require all validation jobs to succeed", "conclusion": "failure"},
            {"name": "Complete job", "conclusion": "success"},
        ],
    },
]
CAPACITY_ANNOTATIONS = [
    {
        "path": ".github",
        "annotation_level": "failure",
        "message": "The job was not acquired by Runner of type hosted even after multiple attempts",
    },
    {
        "path": ".github",
        "annotation_level": "notice",
        "message": "Due to capacity constraints, jobs targeting macOS arm64 runners may experience longer queue times.",
    },
]


class RerunOnRunnerCapacityTests(unittest.TestCase):
    def setUp(self):
        self.run = deepcopy(CAPACITY_RUN)
        self.jobs = deepcopy(CAPACITY_JOBS)
        self.annotations = deepcopy(CAPACITY_ANNOTATIONS)
        self.current_run = None
        self.request = Mock(side_effect=self.fixture_response)

    def fixture_response(self, method, path):
        if method == "GET" and path == RUN_PATH:
            return self.current_run if self.current_run is not None else self.run
        jobs_path = f"{RUN_PATH}/attempts/{self.run['run_attempt']}/jobs"
        if method == "GET" and path == f"{jobs_path}?per_page=100&page=1":
            return {"jobs": self.jobs}
        if method == "GET" and path == f"{ANNOTATIONS_PATH}?per_page=100&page=1":
            return self.annotations
        if method == "POST" and path == f"{RUN_PATH}/rerun-failed-jobs":
            return None
        self.fail(f"Unexpected request {method} {path}")

    def assert_decision(self, reruns, reason):
        result = rerun_if_eligible(self.run, REPOSITORY, self.request)
        self.assertIn(reason, result)
        posts = [call for call in self.request.call_args_list if call.args[0] == "POST"]
        expected_posts = [("POST", f"{RUN_PATH}/rerun-failed-jobs")] if reruns else []
        self.assertEqual([call.args for call in posts], expected_posts)

    def test_observed_capacity_failure(self):
        self.assert_decision(True, "hosted runner capacity")

    def test_every_request_carries_the_workflow_token(self):
        api_url = "https://api.github.com"
        requests = []

        def respond(request, timeout):
            requests.append(request)
            method = request.get_method()
            body = self.fixture_response(method, request.full_url.removeprefix(api_url))
            response = io.BytesIO(json.dumps(body).encode())
            response.status = 201 if method == "POST" else 200
            return response

        self.request.side_effect = github_request
        environment = {"GITHUB_API_URL": api_url, "GITHUB_TOKEN": "workflow-token"}
        with patch.dict(os.environ, environment), patch("rerun_on_runner_capacity.urlopen", respond):
            self.assert_decision(True, "hosted runner capacity")
        self.assertEqual(len(requests), 4)
        for request in requests:
            with self.subTest(url=request.full_url):
                self.assertEqual(request.get_header("Authorization"), "Bearer workflow-token")

    def test_cancelled_run_with_capacity_failure_on_attempt_two(self):
        self.run.update(conclusion="cancelled", run_attempt=2)
        self.jobs[2].update(conclusion="skipped", steps=[])
        self.assert_decision(True, "attempt 3")

    def test_attempt_three_reaches_the_cap(self):
        self.run["run_attempt"] = 3
        self.assert_decision(False, "attempt limit")
        self.request.assert_not_called()

    def test_successful_run(self):
        self.run["conclusion"] = "success"
        self.assert_decision(False, "conclusion is success")
        self.request.assert_not_called()

    def test_unrelated_workflow_with_same_name(self):
        self.run["path"] = ".github/workflows/unrelated.yml"
        self.assert_decision(False, "expected workflow file")
        self.request.assert_not_called()

    def test_real_apple_failure(self):
        self.jobs[0]["conclusion"] = "failure"
        self.assert_decision(False, "apple-checks concluded failure")

    def test_real_repository_failure_alongside_capacity_issue(self):
        self.jobs[1]["conclusion"] = "failure"
        self.assert_decision(False, "'repo-checks' concluded failure")

    def test_unexpected_verify_failure_alongside_capacity_issue(self):
        self.jobs[2]["steps"][0]["conclusion"] = "failure"
        self.assert_decision(False, "'verify' concluded failure")

    def test_timeout(self):
        self.jobs[0]["conclusion"] = "timed_out"
        self.assert_decision(False, "apple-checks concluded timed_out")

    def test_run_timeout_even_if_apple_job_has_capacity_annotations(self):
        self.run["conclusion"] = "timed_out"
        self.assert_decision(False, "conclusion is timed_out")
        self.request.assert_not_called()

    def test_cancelled_after_steps_started(self):
        self.jobs[0]["steps"] = [{"name": "Set up job", "status": "completed", "conclusion": "success"}]
        self.assert_decision(False, "steps")

    def test_manual_cancel_of_running_job_before_steps_were_reported(self):
        self.jobs[0].update(runner_id=1000003416, runner_name="GitHub Actions 1")
        self.assert_decision(False, "runner assigned")

    def test_superseded_queued_job(self):
        self.annotations = [{
            "path": ".github",
            "annotation_level": "failure",
            "message": "Canceling since a higher priority waiting request for validate-main exists",
        }]
        self.assert_decision(False, "annotations do not confirm")

    def test_capacity_annotation_with_a_concurrent_cancellation(self):
        self.annotations.append({
            "path": ".github",
            "annotation_level": "notice",
            "message": "Canceling since a higher priority waiting request for validate-main exists",
        })
        self.assert_decision(False, "annotations do not confirm")

    def test_capacity_advisory_alone(self):
        self.annotations = self.annotations[1:]
        self.assert_decision(False, "annotations do not confirm")

    def test_hosted_runner_acquisition_failure_without_optional_advisory(self):
        self.annotations = self.annotations[:1]
        self.assert_decision(True, "hosted runner capacity")

    def test_manual_cancel_of_queued_job_without_annotations(self):
        self.annotations = []
        self.assert_decision(False, "annotations do not confirm")

    def test_capacity_failure_on_hosted_xcode_runner(self):
        self.jobs[0]["labels"] = ["xcode-27"]
        self.assert_decision(True, "hosted runner capacity")

    def test_wrong_runner_label(self):
        self.jobs[0]["labels"] = ["ubuntu-24.04"]
        self.assert_decision(False, "macOS runner label")

    def test_other_job_cancelled_before_acquiring_a_runner(self):
        self.jobs[0]["name"] = "other-macos-job"
        self.assert_decision(False, "no apple-checks job")

    def test_newer_attempt_already_started(self):
        self.current_run = dict(self.run, run_attempt=2, status="in_progress", conclusion=None)
        self.assert_decision(False, "no longer the latest completed attempt")


if __name__ == "__main__":
    unittest.main()
