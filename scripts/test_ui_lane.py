import argparse
import contextlib
from datetime import datetime
import errno
import io
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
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
            platform="ios", label="phone", keep_xcresult=False, language=None, urgent=False, menu_bar_smoke=None,
        )
        self.command = ["-scheme", "YishiCloudSyncUITests", "test"]
        self.events = []

        @contextlib.contextmanager
        def lock(label, stop, platform="cleanup", urgent=False, **turn):
            self.events.append(("lock", label))
            self.turn = turn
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
        self.assertTrue(self.turn["hold_for_remote_user"])

    def test_mac_menu_bar_smoke_uses_an_existing_app_under_the_shared_lock(self):
        app = self.root.parent / "Demo.app"
        options, arguments = ui_lane.parse_args(["mac", "--label", "menu", "--menu-bar-smoke", str(app)])
        self.assertEqual(ui_lane.run_lane(options, arguments, self.stop), 0)
        self.assertEqual(self.events[0], ("lock", "menu"))
        self.assertFalse(self.turn["hold_for_remote_user"], "the smoke test keeps its own remote-user guard")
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


# Real `pmset` output from the lane Mac, 2026-12-23.
QUIET = """2026-12-23 08:59:53 +1000
Assertion status system-wide:
   UserIsActive                   1
Listed by owning process:
   pid 629(WindowServer): [0x0000730000098f94] 01:12:20 UserIsActive named: "com.apple.iohideventsystem.queue.tickle"
"""
REMOTE = QUIET + """   pid 61331(screensharingd): [0x000470e700079112] 00:23:54 PreventSystemSleep named: "Remote user is connected"
   pid 61331(screensharingd): [0x000470e700099114] 00:16:38 UserIsActive named: "Remote user active"
"""
# Connected, but without input for so long that the activity assertion timed out.
CONNECTED_ONLY = "\n".join(REMOTE.splitlines()[:-1])
LOG_CREATED = """2026-12-23 06:55:32 +1000 Assertions          \tPID 61331(screensharingd) Created UserIsActive "Remote user active" 00:00:00  id:0x0x900009114 [System: PrevIdle]
"""
LOG_SUMMARY = LOG_CREATED + """2026-12-23 07:33:31 +1000 Assertions          \tPID 61331(screensharingd) Summary UserIsActive "Remote user active" 00:30:43  id:0x0x900009114 [System: PrevIdle]
"""
LOG_ENDED = LOG_SUMMARY + """2026-12-23 07:47:32 +1000 Assertions          \tPID 61331(screensharingd) Released PreventSystemSleep "Remote user is connected" 00:52:01  id:0x0x700009112 [System: PrevIdle]
2026-12-23 07:47:47 +1000 Assertions          \tPID 61331(screensharingd) ClientDied UserIsActive "Remote user active" 00:44:59  id:0x0x900009114 [System: PrevIdle]
2026-12-23 07:48:31 +1000 Assertions          \tPID 570(powerd) Summary PreventUserIdleSystemSleep "Powerd - Prevent sleep while display is on" 73:33:00  id:0x0x1 [System: PrevIdle]
"""
LOG_WITHOUT_REMOTE_USER = LOG_ENDED.splitlines()[-1] + "\n"
LEFT_AT = datetime.fromisoformat("2026-12-23T07:47:47+10:00").timestamp()


class RemoteUserHoldTests(unittest.TestCase):
    def setUp(self):
        self.now = LEFT_AT
        self.assertions = QUIET
        self.log = LOG_ENDED
        self.log_reads = 0
        self.log_seconds = 0
        for target, name, value in (
            (ui_lane, "capture", self.pmset), (ui_lane.time, "time", lambda: self.now),
        ):
            patcher = patch.object(target, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.hold = ui_lane.RemoteUserHold()

    def pmset(self, *command, timeout=60):
        self.assertEqual(command[:2], ("pmset", "-g"))
        if command[2] == "log":
            self.log_reads += 1
            self.now += self.log_seconds
        output = {"assertions": self.assertions, "log": self.log}[command[2]]
        if isinstance(output, Exception):
            raise output
        return output

    def reason_at(self, seconds):
        """Poll as a waiter does, up to the given number of seconds after LEFT_AT."""
        while self.now + 5 < LEFT_AT + seconds:
            self.now += 5
            self.hold.check()
        self.now = LEFT_AT + seconds
        return self.hold.check()

    def test_remote_user_holds_the_run_until_ten_minutes_after_they_left(self):
        self.assertions = REMOTE
        self.assertIn("remote user is active", self.reason_at(0))
        self.assertIn("remote user is active", self.reason_at(3600))
        self.assertions = QUIET
        self.log = LOG_SUMMARY
        self.assertIn("10 minutes", self.reason_at(3601))
        self.assertIn("10 minutes", self.reason_at(3600 + 599))
        self.assertIsNone(self.reason_at(3601 + 600))

    def test_run_that_joins_after_the_user_left_counts_from_when_they_left(self):
        for seconds, held in ((5, True), (599, True), (600, False), (4000, False)):
            with self.subTest(seconds=seconds):
                self.now = LEFT_AT + seconds
                self.assertEqual(ui_lane.RemoteUserHold().check() is not None, held)

    def test_timeout_and_release_also_end_the_remote_activity(self):
        for verb in ("TimedOut", "Released", "TurnedOff"):
            with self.subTest(verb=verb):
                self.log = LOG_ENDED.replace("ClientDied", verb)
                self.now = LEFT_AT + 600
                self.assertIsNone(ui_lane.RemoteUserHold().check())

    def test_connected_user_without_activity_counts_as_gone(self):
        self.assertions = CONNECTED_ONLY
        self.now = LEFT_AT + 600
        self.assertIsNone(self.hold.check())

    def test_user_who_returns_restarts_the_ten_minutes(self):
        self.assertIsNotNone(self.reason_at(300))
        self.assertions = REMOTE
        self.assertIn("remote user is active", self.reason_at(400))
        self.assertions = QUIET
        self.assertIsNotNone(self.reason_at(401 + 590))
        self.assertIsNone(self.reason_at(401 + 605))

    def test_mac_without_any_remote_user_is_free_at_once(self):
        self.log = LOG_WITHOUT_REMOTE_USER
        self.assertIsNone(self.hold.check())

    def test_missing_end_in_the_log_waits_ten_minutes_from_joining(self):
        self.log = LOG_SUMMARY
        self.assertIsNotNone(self.reason_at(0))
        self.assertIsNotNone(self.reason_at(595))
        self.assertIsNone(self.reason_at(605))

    def test_unreadable_log_waits_ten_minutes_from_joining(self):
        for log in ("", "Error: no data store\n", subprocess.TimeoutExpired("pmset", 30)):
            with self.subTest(log=log):
                self.log = log
                self.hold = ui_lane.RemoteUserHold()
                self.now = LEFT_AT
                self.assertIsNotNone(self.hold.check())
                self.assertIsNotNone(self.reason_at(595))
                self.assertIsNone(self.reason_at(605))

    def test_log_that_times_out_does_not_restart_the_ten_minutes(self):
        self.log = subprocess.TimeoutExpired("pmset", 30)
        self.log_seconds = 30
        self.assertIsNotNone(self.hold.check())
        self.assertIsNotNone(self.reason_at(595))
        self.assertIsNone(self.reason_at(605))
        self.assertEqual(self.log_reads, 1)

    def test_unreadable_assertions_hold_the_run_until_they_can_be_read(self):
        self.log = LOG_WITHOUT_REMOTE_USER
        for output in ("", "garbage", subprocess.CalledProcessError(1, "pmset"), OSError("no pmset")):
            with self.subTest(output=output):
                self.assertions = output
                self.now += 86400
                self.assertIn("pmset", self.hold.check())
        self.assertions = QUIET
        self.assertIsNone(self.hold.check())

    def test_log_is_read_again_only_after_a_gap_in_polling(self):
        self.reason_at(7200)
        reads = self.log_reads
        self.assertEqual(reads, 1)
        # The process was suspended, so a whole remote session can have gone unseen.
        self.log = LOG_ENDED.replace("07:47:47", "10:00:00")
        self.now = datetime.fromisoformat("2026-12-23T10:01:00+10:00").timestamp()
        self.assertIsNotNone(self.hold.check())
        self.assertEqual(self.log_reads, reads + 1)


# The waiting and locking code from before the queue existed, kept verbatim. Worktrees
# that have not merged main still run it, so it must share the lock with the new code.
OLD_LANE_LOCK = '''
@contextmanager
def lane_lock(label, stop):
    # Keep this inode in place. flock releases ownership if its process dies.
    fd = os.open(LOCK_FILE, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
    try:
        last_seen = None
        while True:
            stop.check()
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                description = describe_holder(holder())
                if description != last_seen:
                    print(f"Waiting for UI lane held by {description}.", flush=True)
                    last_seen = description
                time.sleep(0.5)

        previous = holder()
        if previous and not pid_alive(previous["pid"]):
            print(f"Taking over stale UI lane from {describe_holder(previous)}.", flush=True)
        owner = {"label": label, "pid": os.getpid(), "started_at": utc_now()}
        pending = HOLDER_FILE.with_name(f".{HOLDER_FILE.name}.{uuid.uuid4().hex}")
        try:
            with pending.open("x") as stream:
                json.dump(owner, stream)
            pending.replace(HOLDER_FILE)
        finally:
            pending.unlink(missing_ok=True)
        try:
            print(f"Acquired UI lane for {describe_holder(owner)}.", flush=True)
            stop.check()
            yield
        finally:
            HOLDER_FILE.unlink(missing_ok=True)
    finally:
        os.close(fd)
'''

# One lane user in its own process, on temporary paths, with a clock and pmset read from files.
LANE_USER = '''
import contextlib, os, sys, time
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import ui_lane
root, action, label = Path(sys.argv[2]), sys.argv[3], sys.argv[4]
flags = sys.argv[5:]
ui_lane.LOCK_FILE = root / "lane.lock"
ui_lane.HOLDER_FILE = root / "holder.json"
ui_lane.QUEUE_DIR = root / "queue"
ui_lane.EVIDENCE = root / "evidence"
ui_lane.capture = lambda *command, timeout=60: (root / f"pmset-{command[2]}").read_text()
ui_lane.show_disk = lambda: None
ui_lane.time.time = lambda: float((root / "clock").read_text())
real_sleep = time.sleep
ui_lane.time.sleep = lambda seconds: real_sleep(0.02)
if action == "old":
    exec((root / "old_lane_lock.py").read_text(), vars(ui_lane))

def note(event):
    with (root / "events").open("a") as stream:
        stream.write(event + "\\n")

def inventory():
    note("cleanup ran")
    return []
ui_lane.devices = inventory
ui_lane.simctl = lambda *arguments: note("simctl " + " ".join(arguments))
if action == "main":
    sys.exit(ui_lane.main(flags))

turn = {} if action == "old" else {
    "platform": "mac" if "mac" in flags else "ios",
    "urgent": "urgent" in flags, "hold_for_remote_user": "mac" in flags,
}
with ui_lane.Interruption() as stop:
    try:
        with ui_lane.lane_lock(label, stop, **turn):
            # O_EXCL fails if any other process is inside the lane.
            os.close(os.open(root / "inside", os.O_CREAT | os.O_EXCL))
            note(label)
            while "block" in flags and not (root / f"release-{label}").exists():
                stop.check()
                real_sleep(0.02)
            real_sleep(0.05)
            (root / "inside").unlink()
    except ui_lane.Interrupted:
        sys.exit(stop.exit_code())
'''


class QueueTests(unittest.TestCase):
    """Real processes that wait for one lane in a temporary directory."""

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / "old_lane_lock.py").write_text(OLD_LANE_LOCK)
        self.pmset(QUIET, LOG_WITHOUT_REMOTE_USER)
        self.clock(LEFT_AT)
        for name, value in (("LOCK_FILE", "lane.lock"), ("HOLDER_FILE", "holder.json"), ("QUEUE_DIR", "queue")):
            patcher = patch.object(ui_lane, name, self.root / value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def replace(self, name, text):
        pending = self.root / f".{name}"
        pending.write_text(text)
        pending.replace(self.root / name)

    def pmset(self, assertions, log):
        self.replace("pmset-log", log)
        self.replace("pmset-assertions", assertions)

    def clock(self, now):
        self.replace("clock", str(now))

    def start(self, label, *flags, action="new"):
        with (self.root / f"{label}.out").open("w") as output:
            process = subprocess.Popen(
                [sys.executable, "-c", LANE_USER, str(Path(ui_lane.__file__).parent), str(self.root),
                 action, label, *flags],
                stdout=output, stderr=subprocess.STDOUT,
            )
        self.addCleanup(process.wait)
        self.addCleanup(process.kill)
        return process

    def output(self, label):
        return (self.root / f"{label}.out").read_text()

    def events(self):
        path = self.root / "events"
        return path.read_text().splitlines() if path.exists() else []

    def wait_until(self, condition, message):
        deadline = time.monotonic() + 20
        while not condition():
            if time.monotonic() > deadline:
                outputs = "\n".join(f"{path.name}: {path.read_text()}" for path in self.root.glob("*.out"))
                self.fail(f"{message}\n{outputs}")
            time.sleep(0.02)

    def queue(self):
        return [waiter["label"] for waiter in ui_lane.waiters()]

    def join(self, label, *flags, action="new"):
        process = self.start(label, *flags, action=action)
        self.wait_until(lambda: "Waiting for UI lane" in self.output(label), f"{label} never waited")
        return process

    def hold_lane(self, action="new"):
        process = self.start("holder", "block", action=action)
        self.wait_until(lambda: self.events() == ["holder"], "holder never started")
        return process

    def release(self, label="holder"):
        (self.root / f"release-{label}").touch()

    def finish(self, *processes):
        for process in processes:
            process.wait(timeout=20)
            self.assertEqual(process.returncode, 0, [path.read_text() for path in self.root.glob("*.out")])
        self.assertEqual(self.queue(), [])
        self.assertFalse(ui_lane.HOLDER_FILE.exists())

    def test_waiters_run_in_the_order_they_joined(self):
        processes = [self.hold_lane()]
        labels = [f"run-{number}" for number in range(5)]
        for label in labels:
            processes.append(self.join(label))
        self.assertEqual(self.queue(), labels)
        self.release()
        self.finish(*processes)
        self.assertEqual(self.events(), ["holder", *labels])

    def test_urgent_runs_pass_normal_waiters_but_never_the_holder(self):
        processes = [self.hold_lane()]
        for label, *flags in (("normal-1",), ("normal-2",), ("urgent-1", "urgent"), ("urgent-2", "urgent")):
            processes.append(self.join(label, *flags))
        expected = ["urgent-1", "urgent-2", "normal-1", "normal-2"]
        self.assertEqual(self.queue(), expected)
        self.assertEqual(self.events(), ["holder"])
        self.release()
        self.finish(*processes)
        self.assertEqual(self.events(), ["holder", *expected])

    def test_held_mac_run_lets_iphone_runs_pass_and_then_runs_next(self):
        self.pmset(REMOTE, LOG_SUMMARY)
        processes = [self.hold_lane()]
        processes.append(self.join("mac", "mac"))
        self.wait_until(lambda: "remote user is active" in self.output("mac"), "Mac run was not held")
        processes.append(self.join("phone-1", "block"))
        self.release()
        self.wait_until(lambda: self.events() == ["holder", "phone-1"], "iPhone run did not pass the held Mac run")
        processes.append(self.join("phone-2"))
        self.assertEqual(self.queue(), ["mac", "phone-2"])

        self.pmset(QUIET, LOG_ENDED)
        self.clock(LEFT_AT + 599)
        self.wait_until(lambda: "10 minutes" in self.output("mac"), "Mac run did not start its 10 minutes")
        self.assertTrue(ui_lane.waiters()[0]["held"])
        self.clock(LEFT_AT + 605)
        self.wait_until(lambda: not ui_lane.waiters()[0]["held"], "Mac run stayed held")
        self.release("phone-1")
        self.finish(*processes)
        self.assertEqual(self.events(), ["holder", "phone-1", "mac", "phone-2"])

    def test_held_mac_run_does_not_take_a_free_lane(self):
        self.pmset(QUIET, LOG_ENDED)
        self.clock(LEFT_AT + 599)
        mac = self.join("mac", "mac")
        phone = self.start("phone")
        phone.wait(timeout=20)
        self.assertEqual(self.events(), ["phone"])
        self.clock(LEFT_AT + 605)
        self.finish(mac, phone)
        self.assertEqual(self.events(), ["phone", "mac"])

    def test_dead_and_interrupted_waiters_leave_the_queue(self):
        for sig, code in ((signal.SIGKILL, -9), (signal.SIGTERM, 143), (signal.SIGINT, 130)):
            with self.subTest(sig=sig):
                (self.root / "events").unlink(missing_ok=True)
                (self.root / "release-holder").unlink(missing_ok=True)
                holder = self.hold_lane()
                leaver, survivor = self.join("leaver"), self.join("survivor")
                leaver.send_signal(sig)
                leaver.wait(timeout=20)
                self.assertEqual(leaver.returncode, code)
                self.assertEqual(self.queue(), ["survivor"])
                self.release()
                self.finish(holder, survivor)
                self.assertEqual(self.events(), ["holder", "survivor"])
                self.assertEqual(list(ui_lane.QUEUE_DIR.iterdir()), [])

    def test_leaving_waits_for_a_process_that_is_reading_the_queue(self):
        holder, leaver = self.hold_lane(), self.join("leaver")
        with ui_lane.queue_mutex():
            leaver.terminate()
            time.sleep(0.3)
            self.assertEqual(len(list(ui_lane.QUEUE_DIR.glob("*.json"))), 1)
        self.assertEqual(leaver.wait(timeout=20), 143)
        self.release()
        self.finish(holder)

    def test_waiter_still_runs_when_its_entry_was_removed(self):
        holder, waiter = self.hold_lane(), self.join("waiter")
        next(ui_lane.QUEUE_DIR.glob("*.json")).unlink()
        time.sleep(0.2)
        self.release()
        self.finish(holder, waiter)
        self.assertEqual(self.events(), ["holder", "waiter"])

    def test_waiter_is_dead_even_when_its_pid_belongs_to_another_process(self):
        ui_lane.QUEUE_DIR.mkdir(mode=0o700)
        (ui_lane.QUEUE_DIR / "1.json").write_text(json.dumps({
            "label": "reused", "platform": "ios", "pid": os.getpid(), "joined_at": "then",
            "urgent": True, "held": None, "ticket": 1,
        }))
        self.finish(self.start("next"))
        self.assertEqual(self.events(), ["next"])

    def test_old_and_new_scripts_never_hold_the_lane_together(self):
        for action in ("old", "new"):
            with self.subTest(holder=action):
                (self.root / "events").unlink(missing_ok=True)
                (self.root / "release-holder").unlink(missing_ok=True)
                processes = [self.hold_lane(action)]
                for number in range(3):
                    processes.append(self.join(f"old-{number}", action="old"))
                    processes.append(self.join(f"new-{number}"))
                self.assertEqual(self.events(), ["holder"])
                self.release()
                self.finish(*processes)
                events = self.events()
                self.assertEqual(len(events), 7)
                self.assertEqual([event for event in events if event.startswith("new")], ["new-0", "new-1", "new-2"])

    def test_cleanup_waits_as_a_normal_waiter_and_leaves_no_trace_when_interrupted(self):
        holder, before = self.hold_lane(), self.join("before")
        cleanup = self.join("cleanup", "cleanup", action="main")
        urgent = self.join("urgent", "urgent")
        self.assertEqual(self.queue(), ["urgent", "before", "cleanup"])
        cleanup.terminate()
        self.assertEqual(cleanup.wait(timeout=20), 143)
        self.assertEqual(self.queue(), ["urgent", "before"])
        self.release()
        self.finish(holder, before, urgent)
        self.assertEqual(self.events(), ["holder", "urgent", "before"])

    def test_messages_name_holder_position_and_reason_only_when_they_change(self):
        self.pmset(REMOTE, LOG_SUMMARY)
        holder = self.hold_lane()
        first = self.join("first")
        mac = self.join("mac", "mac")
        self.wait_until(lambda: "remote user is active" in self.output("mac"), "Mac run was not held")
        time.sleep(0.5)
        lines = self.output("mac").splitlines()
        self.assertEqual(len(lines), len(set(lines)))
        self.assertLessEqual(len(lines), 2)
        self.assertIn("position 2", lines[-1])
        self.assertIn(f"held by holder (pid {holder.pid}", lines[-1])
        first.terminate()
        self.wait_until(lambda: "position 1" in self.output("mac"), "new position was not printed")

        output = io.StringIO()
        with (
            contextlib.redirect_stdout(output), patch.object(ui_lane, "show_disk"),
            patch.object(ui_lane, "devices", return_value=[]),
            patch.object(ui_lane, "EVIDENCE", self.root / "evidence"),
        ):
            ui_lane.status()
        self.assertRegex(output.getvalue(), rf"1\. mac \(mac, pid {mac.pid}, joined .*\): .*remote user is active")


class LockTests(unittest.TestCase):
    def test_recovers_stale_holder_metadata(self):
        stale = {"pid": 12345, "label": "other", "started_at": "2026-12-14T09:00:00+00:00"}
        with tempfile.TemporaryDirectory() as directory:
            metadata = Path(directory) / "holder.json"
            metadata.write_text(json.dumps(stale))
            output = io.StringIO()
            with (
                patch.object(ui_lane, "LOCK_FILE", Path(directory) / "lane.lock"),
                patch.object(ui_lane, "HOLDER_FILE", metadata),
                patch.object(ui_lane, "QUEUE_DIR", Path(directory) / "queue"),
                patch.object(ui_lane, "pid_alive", return_value=False),
                contextlib.redirect_stdout(output),
                ui_lane.lane_lock("my-run", ui_lane.Interruption()),
            ):
                self.assertEqual(json.loads(metadata.read_text())["label"], "my-run")
            self.assertFalse(metadata.exists())
            for message in ("other", "12345", stale["started_at"], "stale"):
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
    def test_urgent_is_an_option_of_test_runs_only(self):
        for platform in ("ios", "mac"):
            for flags, urgent in (([], False), (["--urgent"], True)):
                options, _ = ui_lane.parse_args([platform, "--label", "test", *flags, "--", "test"])
                self.assertIs(options.urgent, urgent)
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            ui_lane.parse_args(["cleanup", "--urgent"])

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
