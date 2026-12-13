"""Wait for the simulator to register notification sources before a test install."""

import argparse
import subprocess
import sys
import time


def simulator_command(simulator_id, *arguments):
    return subprocess.run(
        ["xcrun", "simctl", "spawn", simulator_id, *arguments],
        check=True,
        capture_output=True,
        text=True,
        timeout=15,
    ).stdout


def notification_source_initialization(simulator_id):
    services = simulator_command(simulator_id, "launchctl", "list")
    for line in services.splitlines():
        fields = line.split()
        if len(fields) == 3 and fields[2] == "com.apple.SpringBoard" and fields[0].isdigit():
            pid = fields[0]
            break
    else:
        return None

    records = simulator_command(
        simulator_id, "log", "show", "--last", "boot", "--style", "compact", "--predicate",
        f'processIdentifier == {pid} AND subsystem == "com.apple.UserNotifications" '
        'AND category == "DataProviderFactory" '
        'AND composedMessage BEGINSWITH "notificationSourcesDidInstall:" '
        'AND composedMessage ENDSWITH "initialLoad=1"',
    )
    for line in records.splitlines():
        if f"SpringBoard[{pid}:" in line and line.endswith("initialLoad=1"):
            return line
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("simulator_id", help="UDID of the booted iPhone simulator")
    arguments = parser.parse_args()
    simulator_id = arguments.simulator_id
    deadline = time.monotonic() + 300
    print(f"Waiting for SpringBoard notification sources on {simulator_id}.", flush=True)

    # CoreSimulator can finish booting before SpringBoard observes app installs.
    # Installing in that gap can leave a fresh app without a local notification client.
    while time.monotonic() < deadline:
        try:
            record = notification_source_initialization(simulator_id)
        except subprocess.CalledProcessError as error:
            print(error.stderr.strip() or str(error), file=sys.stderr)
            return 1
        except subprocess.TimeoutExpired:
            record = None
        if record:
            print(record)
            return 0
        time.sleep(3)

    print(f"Timed out waiting for SpringBoard notification sources on {simulator_id}.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
