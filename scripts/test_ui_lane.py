import argparse
import contextlib
import errno
import io
import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import time
import unittest
from unittest.mock import patch

import ui_lane


def device(name, identifier, state="Shutdown", available=True):
    return {"name": name, "udid": identifier, "state": state, "isAvailable": available}


class LaneTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.resources = contextlib.ExitStack()
        self.addCleanup(self.resources.close)
        self.root = Path(temporary.name) / "evidence"
        self.output = io.StringIO()
        self.resources.enter_context(contextlib.redirect_stdout(self.output))
        self.resources.enter_context(patch.object(ui_lane, "EVIDENCE", self.root))
        self.stop = ui_lane.Interruption()
        self.options = argparse.Namespace(
            platform="ios", label="phone", keep_xcresult=False, language=None,
        )
        self.command = ["-scheme", "YishiCloudSyncUITests", "test"]
        self.events = []

        @contextlib.contextmanager
        def lock(label, stop):
            self.events.append(("lock", label))
            try:
                yield
            finally:
                self.events.append(("unlock", label))

        self.resources.enter_context(patch.object(ui_lane, "lane_lock", lock))
        self.disk_usage = self.resources.enter_context(patch.object(ui_lane.shutil, "disk_usage"))
        self.disk_usage.return_value.free = ui_lane.MIN_FREE_BYTES
        self.df = self.resources.enter_context(patch.object(ui_lane, "show_disk"))
        self.simctl = self.resources.enter_context(patch.object(ui_lane, "simctl", side_effect=self.simulator))
        self.run = self.resources.enter_context(patch.object(ui_lane, "run_logged", side_effect=self.child))
        self.resources.enter_context(patch.object(ui_lane, "capture", return_value="c943b7f\n"))

    def simulator(self, *args, **kwargs):
        self.events.append(args)
        return "PHONE-ID\n" if args[0] == "create" else ""

    def child(self, command, stream, stop, during=None):
        self.events.append(tuple(command))
        stream.write(b"exact raw bytes\r\n** TEST SUCCEEDED **\n")
        if during:
            during()
        return 0

    def test_ios_success_uses_one_phone_and_tears_it_down_before_unlocking(self):
        self.assertEqual(ui_lane.run_lane(self.options, self.command, self.stop), 0)
        self.assertEqual(self.events[0], ("lock", "phone"))
        operation, name, device_type, runtime = self.events[1]
        self.assertEqual(operation, "create")
        self.assertRegex(name, r"^Yishi lane phone [a-f0-9]{8}$")
        self.assertEqual(device_type, ui_lane.DEVICE_TYPE)
        self.assertEqual(runtime, ui_lane.RUNTIME)
        self.assertIn(("boot", "PHONE-ID"), self.events)
        self.assertIn(("xcrun", "simctl", "bootstatus", "PHONE-ID", "-b"), self.events)
        self.assertTrue(any("wait_for_ios_notifications.py" in " ".join(x) for x in self.events))
        xcode = next(event for event in self.events if event[0] == "xcodebuild")
        self.assertEqual(xcode[xcode.index("-destination") + 1], "id=PHONE-ID")
        self.assertEqual(xcode[xcode.index("-parallel-testing-enabled") + 1], "NO")
        self.assert_teardown()
        run = next((self.root / "phone" / "c943b7f").iterdir())
        self.assertEqual((run / "result-tail.log").read_bytes(), b"exact raw bytes\r\n** TEST SUCCEEDED **\n")
        self.assertEqual(json.loads((run / "summary.json").read_text())["exit_code"], 0)

    def assert_teardown(self):
        self.assertEqual(self.events[-3:], [
            ("shutdown", "PHONE-ID"), ("delete", "PHONE-ID"), ("unlock", "phone"),
        ])

    def test_failed_xcodebuild_still_cleans_up(self):
        self.run.side_effect = [0, 0, 65]
        self.assertEqual(ui_lane.run_lane(self.options, self.command, self.stop), 65)
        self.assert_teardown()

    def test_exception_still_cleans_up(self):
        self.run.side_effect = OSError("bootstatus failed")
        with self.assertRaisesRegex(OSError, "bootstatus failed"):
            ui_lane.run_lane(self.options, self.command, self.stop)
        self.assert_teardown()

    def test_signals_clean_up_simulator_and_keep_original_exit_status(self):
        for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            with self.subTest(sig=sig):
                self.events.clear()
                stop = ui_lane.Interruption()

                def child(command, stream, stop, during=None):
                    if command[0] == "xcodebuild":
                        signal.raise_signal(sig)
                        stop.check()
                    return 0

                self.run.side_effect = child
                with stop:
                    self.assertEqual(ui_lane.run_lane(self.options, self.command, stop), 128 + sig)
                self.assert_teardown()

    def test_signal_during_creation_still_owns_returned_simulator(self):
        def simulator(*args, **kwargs):
            if args[0] == "create":
                signal.raise_signal(signal.SIGTERM)
            return self.simulator(*args, **kwargs)

        self.simctl.side_effect = simulator
        with self.stop:
            self.assertEqual(ui_lane.run_lane(self.options, self.command, self.stop), 143)
        self.run.assert_not_called()
        self.assert_teardown()

    def test_low_disk_prints_df_and_refuses_before_creating_anything(self):
        self.disk_usage.return_value.free = ui_lane.MIN_FREE_BYTES - 1
        self.assertEqual(ui_lane.run_lane(self.options, self.command, self.stop), 1)
        self.df.assert_called_once()
        self.simctl.assert_not_called()
        self.run.assert_not_called()
        self.assertFalse(self.root.exists())

    def test_mac_collects_activity_in_all_phases_without_using_simctl(self):
        self.options.platform = "mac"
        with patch.object(ui_lane, "record_activity") as activity:
            self.assertEqual(ui_lane.run_lane(self.options, self.command, self.stop), 0)
        self.assertEqual([call.args[1] for call in activity.call_args_list], ["before", "during", "after"])
        self.simctl.assert_not_called()
        xcode = next(event for event in self.events if event[0] == "xcodebuild")
        self.assertEqual(xcode[xcode.index("-destination") + 1], "platform=macOS")
        self.assertEqual(self.events[-1], ("unlock", "phone"))

    def test_mac_menu_bar_smoke_uses_an_existing_app_under_the_shared_lock(self):
        app = self.root.parent / "Demo.app"
        options, arguments = ui_lane.parse_args(["mac", "--label", "menu", "--menu-bar-smoke", str(app)])
        self.assertEqual(ui_lane.run_lane(options, arguments, self.stop), 0)
        self.assertEqual(self.events[0], ("lock", "menu"))
        self.assertEqual(self.events[1][:3], ("xcrun", "swiftc", "-parse-as-library"))
        self.assertEqual(self.events[2][1], str(app.resolve()))
        self.assertEqual(self.events[-1], ("unlock", "menu"))
        self.simctl.assert_not_called()

    def test_preparing_chinese_changes_only_owned_simulator_and_reboots_it(self):
        self.options.language = "zh-Hans"
        self.assertEqual(ui_lane.run_lane(self.options, self.command, self.stop), 0)
        self.simctl.assert_called()
        setup = [event[2:] for event in self.events if event[:2] == ("xcrun", "simctl")]
        self.assertEqual(setup, [
            ("bootstatus", "PHONE-ID", "-b"),
            ("spawn", "PHONE-ID", "defaults", "write", "NSGlobalDomain", "AppleLanguages", "-array", "zh-Hans"),
            ("spawn", "PHONE-ID", "defaults", "write", "NSGlobalDomain", "AppleLocale", "-string", "zh_CN"),
            ("shutdown", "PHONE-ID"),
            ("boot", "PHONE-ID"),
            ("bootstatus", "PHONE-ID", "-b"),
        ])


class LockTests(unittest.TestCase):
    def test_waits_and_reports_holder_then_recovers_stale_metadata(self):
        holder = {"pid": 12345, "label": "other", "started_at": "2026-12-14T09:00:00+00:00"}
        with tempfile.TemporaryDirectory() as directory:
            lock = Path(directory) / "lane.lock"
            metadata = Path(directory) / "holder.json"
            metadata.write_text(json.dumps(holder))
            output = io.StringIO()
            with (
                patch.object(ui_lane, "LOCK_FILE", lock),
                patch.object(ui_lane, "HOLDER_FILE", metadata),
                patch.object(ui_lane.fcntl, "flock", side_effect=[
                    BlockingIOError(errno.EWOULDBLOCK, "busy"), None,
                ]),
                patch.object(ui_lane.time, "sleep"),
                patch.object(ui_lane.os, "kill", side_effect=ProcessLookupError),
                contextlib.redirect_stdout(output),
                ui_lane.lane_lock("my-run", ui_lane.Interruption()),
            ):
                self.assertEqual(json.loads(metadata.read_text())["label"], "my-run")
            self.assertFalse(metadata.exists())
            for message in ("Waiting", "other", "12345", holder["started_at"], "stale"):
                self.assertIn(message, output.getvalue())


class CleanupTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        resources = contextlib.ExitStack()
        self.addCleanup(resources.close)
        self.root = Path(temporary.name) / "evidence"
        resources.enter_context(patch.object(ui_lane, "EVIDENCE", self.root))
        resources.enter_context(contextlib.redirect_stdout(io.StringIO()))
        self.disk = resources.enter_context(patch.object(ui_lane, "show_disk"))
        self.simctl = resources.enter_context(patch.object(ui_lane, "simctl"))
        self.inventory = resources.enter_context(patch.object(ui_lane, "devices"))
        self.inventory.return_value = [
            device("Yishi lane old", "OLD", "Booted"),
            device("My iPhone", "PERSONAL", "Booted"),
        ]
        resources.enter_context(patch.object(ui_lane, "lane_lock", return_value=contextlib.nullcontext()))

    def add_evidence(self, label, days, keep=False):
        evidence = self.root / label / "c943b7f" / "run"
        evidence.mkdir(parents=True)
        (evidence / "test.xcresult").mkdir()
        if keep:
            (evidence / "KEEP").touch()
        timestamp = time.time() - days * 86400
        os.utime(evidence, (timestamp, timestamp))
        return evidence

    def test_prunes_expired_runs_and_kept_bundles_but_respects_keep_marker(self):
        expired = self.add_evidence("expired", 4)
        kept = self.add_evidence("kept", 4, keep=True)
        kept_by_head = self.add_evidence("kept-by-head", 4)
        (kept_by_head.parent / "KEEP").touch()
        recent = self.add_evidence("recent", 2)
        self.assertEqual(ui_lane.cleanup(False, ui_lane.Interruption()), 0)
        self.assertFalse(expired.exists())
        self.assertTrue(kept.is_dir())
        self.assertTrue(kept_by_head.is_dir())
        self.assertTrue(recent.is_dir())
        self.assertEqual([call.args for call in self.simctl.call_args_list], [
            ("shutdown", "OLD"), ("delete", "OLD"), ("delete", "unavailable"),
        ])
        self.assertEqual(self.disk.call_count, 2)

    def test_dry_run_never_changes_simulators_or_evidence(self):
        expired = self.add_evidence("expired", 4)
        self.assertEqual(ui_lane.cleanup(True, ui_lane.Interruption()), 0)
        self.assertTrue(expired.exists())
        self.simctl.assert_not_called()

    def test_never_runs_bulk_delete_when_unavailable_non_yishi_device_exists(self):
        self.inventory.return_value.append(device("Unrelated", "PRIVATE", available=False))
        self.assertEqual(ui_lane.cleanup(False, ui_lane.Interruption()), 0)
        self.assertEqual([call.args for call in self.simctl.call_args_list], [
            ("shutdown", "OLD"), ("delete", "OLD"),
        ])


class EvidenceTests(unittest.TestCase):
    def test_summary_and_screenshots_are_extracted_before_bundle_removal(self):
        for keep in (False, True):
            with self.subTest(keep=keep), tempfile.TemporaryDirectory() as directory:
                evidence = Path(directory)
                (evidence / "test.xcresult").mkdir()
                (evidence / "xcodebuild.log").write_bytes(b"some raw output\r\n")
                result = {"passedTests": 5, "failedTests": 2, "skippedTests": 1, "result": "Failed"}
                with patch.object(ui_lane, "capture", side_effect=[json.dumps(result), ""]) as run:
                    self.assertTrue(ui_lane.finish_evidence(evidence, 65, 12.5, keep))
                summary = json.loads((evidence / "summary.json").read_text())
                self.assertEqual(summary["passed"], 5)
                self.assertEqual(summary["failed"], 2)
                self.assertEqual(summary["duration_seconds"], 12.5)
                self.assertIn("*.png", [arg for call in run.call_args_list for arg in call.args])
                self.assertEqual((evidence / "test.xcresult").exists(), keep)

    def test_failed_export_still_removes_bundle_and_records_error(self):
        with tempfile.TemporaryDirectory() as directory:
            evidence = Path(directory)
            (evidence / "test.xcresult").mkdir()
            (evidence / "xcodebuild.log").touch()
            error = subprocess.CalledProcessError(1, ["xcresulttool"], stderr="invalid bundle")
            with (
                patch.object(ui_lane, "capture", side_effect=error),
                contextlib.redirect_stderr(io.StringIO()),
            ):
                self.assertFalse(ui_lane.finish_evidence(evidence, 65, 4, False))
            self.assertFalse((evidence / "test.xcresult").exists())
            summary = json.loads((evidence / "summary.json").read_text())
            self.assertIsNone(summary["passed"])
            self.assertIn("invalid bundle", summary["evidence_errors"][0])


class ArgumentTests(unittest.TestCase):
    def test_user_cannot_override_simulator_lifetime_destination_or_test_repetitions(self):
        cases = [
            ["--keep-booted-on-failure", "--", "test"],
            ["--", "-destination", "id=OTHER", "test"],
            ["--", "-resultBundlePath", "../result.xcresult", "test"],
            ["--", "-parallel-testing-enabled", "YES", "test"],
            ["--", "-retry-tests-on-failure", "test"],
        ]
        for args in cases:
            with self.subTest(args=args), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as result:
                    ui_lane.parse_args(["ios", "--label", "test", *args])
                self.assertEqual(result.exception.code, 2)


if __name__ == "__main__":
    unittest.main()
