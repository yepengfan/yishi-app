"""Run Yishi UI tests in the shared Mac mini lane and retain bounded evidence."""

import argparse
from collections import deque
from contextlib import contextmanager, suppress
from datetime import datetime, timezone
import fcntl
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import signal
import subprocess
import sys
import time
import uuid


REPO = Path(__file__).resolve().parents[1]
EVIDENCE = Path("/tmp/yishi-evidence")
LOCK_FILE = Path("/tmp/yishi-ui-lane.lock")
HOLDER_FILE = Path("/tmp/yishi-ui-lane-holder.json")
QUEUE_DIR = Path("/tmp/yishi-ui-lane-queue")
DATA_VOLUME = Path("/System/Volumes/Data")
MIN_FREE_BYTES = 30_000_000_000
DEVICE_TYPE = "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro"
RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
SIGNALS = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
COMMAND_ERRORS = (OSError, subprocess.SubprocessError)
EVIDENCE_ERRORS = (*COMMAND_ERRORS, ValueError)
LANE_ERRORS = (*COMMAND_ERRORS, RuntimeError, ValueError)
REMOTE_USER_QUIET_SECONDS = 600
REMOTE_USER_POLL_SECONDS = 5
# screensharingd kept its assertion for 15 seconds after every recorded disconnect, so polling
# without a longer gap cannot miss a remote session.
REMOTE_USER_MAX_GAP_SECONDS = 15
REMOTE_USER_ASSERTION = re.compile(r'\(screensharingd\):.* UserIsActive named: "Remote user active"')
REMOTE_USER_EVENT = re.compile(
    r'^(\S+ \S+ [+-]\d{4}) .*\(screensharingd\) (\w+)\s+UserIsActive "Remote user active"', re.M)
REMOTE_USER_END_EVENTS = {"ClientDied", "Released", "TimedOut", "TurnedOff"}
LABEL_PATTERN = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}")


class Interrupted(Exception):
    pass


class Interruption:
    def __init__(self):
        self.received = None

    def __enter__(self):
        self.previous = {sig: signal.signal(sig, self.record) for sig in SIGNALS}
        return self

    def __exit__(self, *args):
        for sig, handler in self.previous.items():
            signal.signal(sig, handler)

    def record(self, sig, frame):
        # Never raise asynchronously between creating a resource and taking ownership.
        if self.received is None:
            self.received = sig

    def check(self):
        if self.received is not None:
            raise Interrupted

    def exit_code(self):
        return 128 + self.received


def utc_now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def holder():
    try:
        return json.loads(HOLDER_FILE.read_text())
    except (FileNotFoundError, ValueError):
        return None


def describe_holder(owner):
    if owner:
        return f'{owner["label"]} (pid {owner["pid"]}, started {owner["started_at"]})'
    return "holder metadata pending"


def pid_alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


class RemoteUserHold:
    """Tells why a Mac run must wait for the remote user of this Mac. Its tests move the real pointer."""

    def __init__(self):
        self.checked_at = 0
        self.last_active = 0
        self.quiet_since = None

    def due(self):
        return not 0 <= time.time() - self.checked_at < REMOTE_USER_POLL_SECONDS

    def check(self):
        """Return the reason to hold the run, or None when it may start."""
        now = time.time()
        if not 0 <= now - self.checked_at <= REMOTE_USER_MAX_GAP_SECONDS:
            self.quiet_since = None
        self.checked_at = now
        try:
            assertions = capture("pmset", "-g", "assertions", timeout=10)
            if "Assertion status system-wide" not in assertions:
                raise ValueError("unexpected output")
        except EVIDENCE_ERRORS as error:
            # Waiting costs time. Starting could take the pointer from a person.
            self.quiet_since = None
            return f"cannot tell whether a remote user is active, pmset -g assertions failed: {diagnostic(error)}"
        if REMOTE_USER_ASSERTION.search(assertions):
            self.last_active = now
            self.quiet_since = None
            return "a remote user is active on this Mac"
        if self.quiet_since is None:
            self.quiet_since = max(self.last_active, remote_user_left_at(now))
            # Reading the log can be slow. That is not a gap in polling.
            self.checked_at = time.time()
        free_at = self.quiet_since + REMOTE_USER_QUIET_SECONDS
        if now >= free_at:
            return None
        return f"a remote user was active less than 10 minutes ago, free at {time.strftime('%H:%M:%S', time.localtime(free_at))}"


def remote_user_left_at(now):
    """Return when the absent remote user was last active: 0 for never, now when the log cannot tell."""
    try:
        log = capture("pmset", "-g", "log", timeout=30)
        events = REMOTE_USER_EVENT.findall(log)
        if not events:
            return 0 if re.search(r"^\S+ \S+ [+-]\d{4} Assertions\s", log, re.M) else now
        stamp, verb = events[-1]
        if verb not in REMOTE_USER_END_EVENTS:
            return now
        return min(now, datetime.strptime(stamp, "%Y-%m-%d %H:%M:%S %z").timestamp())
    except EVIDENCE_ERRORS:
        return now


@contextmanager
def queue_mutex():
    fd = os.open(checked_directory(QUEUE_DIR), os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        os.close(fd)


def lane_order(waiter):
    return not waiter["urgent"], waiter["ticket"]


def live_waiters():
    """Return the queue in lane order and drop dead entries. The caller holds queue_mutex."""
    waiting = []
    for path in QUEUE_DIR.glob("*.json"):
        with path.open() as stream:
            try:
                # A waiter locks its entry for life, so a free entry is dead whatever its pid says.
                fcntl.flock(stream, fcntl.LOCK_SH | fcntl.LOCK_NB)
            except BlockingIOError:
                waiting.append(json.load(stream))
            else:
                path.unlink()
    return sorted(waiting, key=lane_order)


def waiters():
    with queue_mutex():
        return live_waiters()


class QueueEntry:
    def __init__(self, label, platform, urgent):
        self.details = {"label": label, "platform": platform, "pid": os.getpid(), "joined_at": utc_now(),
                        "urgent": urgent, "held": None}
        with queue_mutex():
            ticket = max((waiter["ticket"] for waiter in live_waiters()), default=0) + 1
            self.details["ticket"] = ticket
            self.path = QUEUE_DIR / f"{ticket}.json"
            self.stream = self.path.open("x")
            fcntl.flock(self.stream, fcntl.LOCK_EX)
            self.write()

    def __enter__(self):
        return self

    def __exit__(self, *args):
        with queue_mutex():
            self.path.unlink(missing_ok=True)
        self.stream.close()

    def write(self):
        # Keep this inode, it carries the lock. The mutex hides the partial write.
        self.stream.seek(0)
        self.stream.truncate()
        json.dump(self.details, self.stream)
        self.stream.flush()

    def ahead(self, held):
        """Publish why this run is held, if it is, and return the waiters in front of it."""
        with queue_mutex():
            if held != self.details["held"]:
                self.details["held"] = held
                self.write()
            return [waiter for waiter in live_waiters() if lane_order(waiter) < lane_order(self.details)]


def wait_for_turn(fd, entry, hold, stop):
    """Return with the lane locked, once no waiter in front of this one can use it."""
    held = last_message = None
    while True:
        stop.check()
        if hold and hold.due():
            held = hold.check()
        ahead = entry.ahead(held)
        if not held and all(waiter["held"] for waiter in ahead):
            with suppress(BlockingIOError):
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                # The user can have come back since the last poll.
                held = hold.check() if hold else None
                if not held:
                    return
                fcntl.flock(fd, fcntl.LOCK_UN)
                continue
        owner = holder()
        message = f"Waiting for UI lane at position {len(ahead) + 1}, "
        message += f"held by {describe_holder(owner)}." if owner else "no holder recorded."
        if held:
            message += f" This Mac run is on hold: {held}."
        if message != last_message:
            print(message, flush=True)
            last_message = message
        time.sleep(0.5)


@contextmanager
def lane_lock(label, stop, platform="cleanup", urgent=False, hold_for_remote_user=False):
    # Keep this inode in place. flock releases ownership if its process dies.
    fd = os.open(LOCK_FILE, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
    try:
        with QueueEntry(label, platform, urgent) as entry:
            wait_for_turn(fd, entry, RemoteUserHold() if hold_for_remote_user else None, stop)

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


def capture(*command, timeout=60):
    return subprocess.run(
        command, check=True, text=True, capture_output=True, timeout=timeout,
        start_new_session=True, cwd=REPO,
    ).stdout


def simctl(*arguments):
    return capture("xcrun", "simctl", *arguments)


def devices():
    groups = json.loads(simctl("list", "devices", "-j"))["devices"]
    return [device for group in groups.values() for device in group]


def diagnostic(error):
    detail = getattr(error, "stderr", None)
    return f"{error}\n{detail.strip()}" if detail else str(error)


def remove_simulator(identifier):
    try:
        simctl("shutdown", identifier)
    except COMMAND_ERRORS as error:
        # A fresh or already stopped device also returns an error on shutdown.
        print(f"Shutdown {identifier}: {diagnostic(error)}", file=sys.stderr)
    simctl("delete", identifier)
    print(f"Deleted simulator {identifier}.", flush=True)


@contextmanager
def fresh_simulator(label, evidence, language, stop):
    name = f"Yishi lane {label} {uuid.uuid4().hex[:8]}"
    identifier = None
    stop.check()
    try:
        identifier = simctl("create", name, DEVICE_TYPE, RUNTIME).strip()
        if not identifier:
            raise RuntimeError(f"simctl create did not return a UDID for {name}")
        print(f"Created simulator {name} ({identifier}).", flush=True)
        stop.check()
        simctl("boot", identifier)
        with (evidence / "simulator-setup.log").open("wb") as log:
            prepare_simulator(identifier, language, log, stop)
        yield identifier
    finally:
        if not identifier:
            # simctl can fail or time out after CoreSimulator created the device.
            identifier = next((item["udid"] for item in devices() if item["name"] == name), None)
        if identifier:
            remove_simulator(identifier)


def prepare_simulator(identifier, language, log, stop):
    bootstatus = ["xcrun", "simctl", "bootstatus", identifier, "-b"]
    preparation = [bootstatus]
    if language == "zh-Hans":
        preparation.extend([
            ["xcrun", "simctl", "spawn", identifier, "defaults", "write",
             "NSGlobalDomain", "AppleLanguages", "-array", "zh-Hans"],
            ["xcrun", "simctl", "spawn", identifier, "defaults", "write",
             "NSGlobalDomain", "AppleLocale", "-string", "zh_CN"],
            ["xcrun", "simctl", "shutdown", identifier],
            ["xcrun", "simctl", "boot", identifier],
            bootstatus,
        ])
    preparation.append([sys.executable, str(REPO / "scripts/wait_for_ios_notifications.py"), identifier])
    for command in preparation:
        code = run_logged(command, log, stop)
        if code:
            raise RuntimeError(f"Simulator preparation failed ({code}): {shlex.join(command)}")


def terminate_group(process):
    with suppress(ProcessLookupError):
        os.killpg(process.pid, signal.SIGTERM)
    try:
        process.wait(timeout=10)
    except subprocess.TimeoutExpired:
        pass
    # The process leader may exit before its children.
    with suppress(ProcessLookupError):
        os.killpg(process.pid, signal.SIGKILL)
    process.wait()


def run_logged(command, log, stop, during=None):
    stop.check()
    with subprocess.Popen(
        command, stdout=log, stderr=subprocess.STDOUT, start_new_session=True, cwd=REPO,
    ) as process:
        sample_at = 0
        try:
            while True:
                stop.check()
                if during and time.monotonic() >= sample_at:
                    during()
                    sample_at = time.monotonic() + 15
                try:
                    result = process.wait(timeout=0.5)
                except subprocess.TimeoutExpired:
                    continue
                stop.check()
                return result
        except BaseException:
            terminate_group(process)
            raise


def record_activity(path, phase):
    with path.open("a") as stream:
        print(f"[{utc_now()}] {phase}", file=stream)
        try:
            log = capture("pmset", "-g", "log", timeout=10)
            lines = [line for line in log.splitlines() if re.search(r"remote[ -]?user", line, re.I)]
            print("\n".join(lines[-20:]) or "(no remote-user events)", file=stream)
        except COMMAND_ERRORS as error:
            print(diagnostic(error), file=stream)


def checked_directory(path):
    path.mkdir(mode=0o700, exist_ok=True)
    if path.is_symlink() or not path.is_dir() or path.stat().st_uid != os.getuid():
        raise OSError(f"Expected an owned directory at {path}")
    return path


def evidence_directory(label):
    head = capture("git", "rev-parse", "--short", "HEAD").strip()
    folder = checked_directory(checked_directory(checked_directory(EVIDENCE) / label) / head)
    run = folder / f"{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}-{uuid.uuid4().hex[:8]}"
    run.mkdir(mode=0o700)
    return run


def finish_evidence(evidence, exit_code, duration, keep_xcresult):
    bundle = evidence / "test.xcresult"
    errors = []
    counts = {}
    if bundle.is_dir():
        try:
            counts = json.loads(capture("xcrun", "xcresulttool", "get", "test-results", "summary",
                                        "--path", str(bundle)))
        except EVIDENCE_ERRORS as error:
            errors.append(diagnostic(error))
        try:
            capture("xcrun", "xcresulttool", "export", "attachments", "--path", str(bundle),
                    "--output-path", str(evidence / "screenshots"), "--filter", "*.png", timeout=180)
        except COMMAND_ERRORS as error:
            errors.append(diagnostic(error))
        finally:
            if not keep_xcresult:
                shutil.rmtree(bundle)

    with (evidence / "xcodebuild.log").open("rb") as raw:
        (evidence / "result-tail.log").write_bytes(b"".join(deque(raw, maxlen=40)))
    summary = {
        "exit_code": exit_code,
        "duration_seconds": round(duration, 3),
        "passed": counts.get("passedTests"),
        "failed": counts.get("failedTests"),
        "skipped": counts.get("skippedTests"),
        "result": counts.get("result"),
        "evidence_errors": errors,
    }
    (evidence / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    for error in errors:
        print(error, file=sys.stderr)
    return not errors


def show_disk():
    print(capture("df", "-h", str(DATA_VOLUME)), end="", flush=True)


def xcode_test(arguments, destination, evidence, log, stop, during=None):
    command = [
        "xcodebuild", "-destination", destination, "-parallel-testing-enabled", "NO",
        "-derivedDataPath", str(evidence / "DerivedData"),
        "-resultBundlePath", str(evidence / "test.xcresult"),
        *arguments,
    ]
    (evidence / "command.txt").write_text(shlex.join(command) + "\n")
    code = run_logged(command, log, stop, during)
    return 128 - code if code < 0 else code


def mac_menu_bar_smoke(app, evidence, log, stop, during):
    executable = evidence / "menu-bar-smoke"
    build = ["xcrun", "swiftc", "-parse-as-library", str(REPO / "scripts/test_macos_menu_bar.swift"),
             "-o", str(executable)]
    command = [str(executable), str(app.resolve()), str(evidence / "screenshots")]
    (evidence / "command.txt").write_text(shlex.join(build) + "\n" + shlex.join(command) + "\n")
    try:
        code = run_logged(build, log, stop)
        if code == 0:
            assertions = capture("pmset", "-g", "assertions")
            if re.search(r'screensharingd.*"Remote user active"', assertions):
                log.write(b"Mac smoke test requires a quiet screen sharing session.\n")
                return 1
            code = run_logged(command, log, stop, during)
        return 128 - code if code < 0 else code
    finally:
        executable.unlink(missing_ok=True)


def run_lane(options, arguments, stop):
    # The menu bar smoke test does not move the pointer and has its own remote-user guard.
    hold = options.platform == "mac" and not options.menu_bar_smoke
    with lane_lock(options.label, stop, options.platform, options.urgent, hold_for_remote_user=hold):
        prune_evidence(False, stop)
        if options.platform == "ios" and shutil.disk_usage(DATA_VOLUME).free < MIN_FREE_BYTES:
            print("iOS UI lane requires at least 30 GB free on the data volume.", flush=True)
            show_disk()
            return 1
        evidence = evidence_directory(options.label)
        print(f"Evidence: {evidence}", flush=True)
        started = time.monotonic()
        code = 1
        try:
            with (evidence / "xcodebuild.log").open("wb") as log:
                if options.platform == "ios":
                    with fresh_simulator(options.label, evidence, options.language, stop) as simulator:
                        code = xcode_test(arguments, f"id={simulator}", evidence, log, stop)
                else:
                    activity = evidence / "remote-user.log"
                    try:
                        record_activity(activity, "before")
                        def during():
                            record_activity(activity, "during")

                        if app := options.menu_bar_smoke:
                            code = mac_menu_bar_smoke(app, evidence, log, stop, during)
                        else:
                            code = xcode_test(arguments, "platform=macOS", evidence, log, stop, during)
                    finally:
                        record_activity(activity, "after")
        except Interrupted:
            code = stop.exit_code()
            print(f"Interrupted by {signal.Signals(stop.received).name}.", flush=True)
        except BaseException:
            code = code or 1
            raise
        finally:
            derived_data = evidence / "DerivedData"
            try:
                saved = finish_evidence(evidence, code, time.monotonic() - started, options.keep_xcresult)
            finally:
                if derived_data.is_dir():
                    shutil.rmtree(derived_data)
        if stop.received is not None:
            return stop.exit_code()
        return code or int(not saved)


def evidence_groups(path):
    if path.is_symlink() or not path.is_dir():
        return []
    return sorted(child for child in path.iterdir() if not child.is_symlink() and child.is_dir())


def has_keep_marker(folder):
    return (folder / "KEEP").is_file()


def prune_evidence(dry_run, stop):
    cutoff = time.time() - 3 * 86400
    for label in evidence_groups(EVIDENCE):
        if has_keep_marker(label):
            continue
        for head in evidence_groups(label):
            if has_keep_marker(head):
                continue
            for run in evidence_groups(head):
                stop.check()
                if run.stat().st_mtime >= cutoff or has_keep_marker(run):
                    continue
                if dry_run:
                    print(f"Would remove evidence {run}")
                else:
                    shutil.rmtree(run)
                    print(f"Removed evidence {run}")
            if not dry_run and not any(head.iterdir()):
                head.rmdir()
        if not dry_run and not any(label.iterdir()):
            label.rmdir()


def cleanup(dry_run, stop):
    # Serialize inventory and deletion with both UI platforms so no live lane device can be removed.
    with lane_lock("cleanup --dry-run" if dry_run else "cleanup", stop):
        print("Free space before cleanup:")
        show_disk()
        failed = False
        try:
            inventory = devices()
            for device in inventory:
                stop.check()
                if device["name"].startswith("Yishi"):
                    identifier = device["udid"]
                    if dry_run:
                        print(f'Would shut down and delete {device["name"]} ({identifier})')
                    else:
                        print(f'Deleting {device["name"]} ({identifier})', flush=True)
                        try:
                            remove_simulator(identifier)
                        except COMMAND_ERRORS as error:
                            print(diagnostic(error), file=sys.stderr)
                            failed = True
            remaining = inventory if dry_run else devices()
            if any(not d["isAvailable"] and not d["name"].startswith("Yishi") for d in remaining):
                print("Skipping bulk unavailable-device deletion to preserve non-Yishi devices.")
            elif dry_run:
                print("Would run xcrun simctl delete unavailable.")
            else:
                try:
                    simctl("delete", "unavailable")
                    print("Ran xcrun simctl delete unavailable.")
                except COMMAND_ERRORS as error:
                    print(diagnostic(error), file=sys.stderr)
                    failed = True
            prune_evidence(dry_run, stop)
        finally:
            print("Free space after cleanup:")
            show_disk()
    return int(failed)


def status():
    show_disk()
    current = holder()
    if current and not pid_alive(current["pid"]):
        print(f"UI lane stale: {describe_holder(current)}")
    else:
        print(f"UI lane: {describe_holder(current) if current else 'idle'}")
    print("Queue:")
    waiting = waiters()
    for position, waiter in enumerate(waiting, 1):
        kind = f'urgent {waiter["platform"]}' if waiter["urgent"] else waiter["platform"]
        held = f': on hold, {waiter["held"]}' if waiter["held"] else ""
        print(f'  {position}. {waiter["label"]} ({kind}, pid {waiter["pid"]}, joined {waiter["joined_at"]}){held}')
    if not waiting:
        print("  none")
    inventory = devices()
    print(f'Yishi simulator count: {sum(d["name"].startswith("Yishi") for d in inventory)}')
    print("Booted simulators:")
    booted = [d for d in inventory if d["state"] == "Booted"]
    for device in booted:
        print(f'  {device["name"]} ({device["udid"]})')
    if not booted:
        print("  none")
    print("Evidence folder sizes:")
    folders = evidence_groups(EVIDENCE)
    if folders:
        print(capture("du", "-sh", *(str(folder) for folder in folders)), end="")
    else:
        print("  none")


def parse_args(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="platform", required=True)
    for name in ("ios", "mac"):
        run = commands.add_parser(name)
        run.add_argument("--label", required=True, help="Evidence folder label")
        run.add_argument("--keep-xcresult", action="store_true")
        run.add_argument("--urgent", action="store_true", help="Go ahead of all normal waiters")
        if name == "ios":
            run.add_argument("--language", choices=["zh-Hans"], help="Set the fresh simulator's system language")
        else:
            run.add_argument("--menu-bar-smoke", type=Path, metavar="APP", help="Test a dedicated MENU seed build")
    commands.add_parser("cleanup").add_argument("--dry-run", action="store_true")
    commands.add_parser("status")
    before = list(argv)
    arguments = []
    if "--" in before:
        index = before.index("--")
        arguments = before[index + 1:]
        before = before[:index]
    options = parser.parse_args(before)
    if options.platform in {"ios", "mac"}:
        if not LABEL_PATTERN.fullmatch(options.label):
            parser.error("--label must be 1-64 letters, digits, periods, underscores or hyphens, starting with a letter or digit")
        if options.platform == "mac" and options.menu_bar_smoke:
            if arguments or options.keep_xcresult:
                parser.error("--menu-bar-smoke runs the native smoke test without xcodebuild test arguments")
            return options, arguments
        if "test" not in arguments:
            parser.error("pass xcodebuild arguments including the test action after --")
        owned = {
            "destination", "destination-timeout", "deriveddatapath", "resultbundlepath",
            "parallel-testing-enabled", "parallel-testing-worker-count",
            "maximum-parallel-testing-workers", "maximum-concurrent-test-simulator-destinations",
            "maximum-concurrent-test-device-destinations", "retry-tests-on-failure",
            "run-tests-until-failure", "test-iterations", "test-repetition-relaunch-enabled",
        }
        for argument in arguments:
            if argument.lstrip("-").split("=", 1)[0].lower() in owned:
                parser.error(f"the UI lane controls {argument}")
    elif arguments:
        parser.error(f"{options.platform} does not take xcodebuild arguments")
    return options, arguments


def main(argv=None):
    options, arguments = parse_args(sys.argv[1:] if argv is None else argv)
    with Interruption() as stop:
        try:
            if options.platform == "status":
                status()
                return 0
            if options.platform == "cleanup":
                return cleanup(options.dry_run, stop)
            return run_lane(options, arguments, stop)
        except Interrupted:
            print(f"Interrupted by {signal.Signals(stop.received).name}.", flush=True)
            return stop.exit_code()
        except LANE_ERRORS as error:
            print(diagnostic(error), file=sys.stderr)
            return stop.exit_code() if stop.received is not None else 1


if __name__ == "__main__":
    sys.exit(main())
