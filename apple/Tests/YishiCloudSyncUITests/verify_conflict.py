"""Verify that the paused iPhone deletion settled on both devices."""

import argparse
import base64
import json
from pathlib import Path
from uuid import UUID


def settled_tombstone(path: Path, task_id: str) -> str:
    snapshot = json.loads(path.read_bytes())
    if any(task["id"] == task_id for task in snapshot["tasks"]):
        raise ValueError(f"{path}: the task is still visible")
    replica = json.loads(base64.b64decode(snapshot["cloudReplica"]))
    if any(key["id"] == task_id and key["kind"] == "Task" for key in replica["unsent"]):
        raise ValueError(f"{path}: the task revision is still pending")
    records = replica["entities"]
    for key, entity in zip(records[::2], records[1::2]):
        if key["id"] == task_id and key["kind"] == "Task" and "payload" not in entity:
            return entity["revision"]
    raise ValueError(f"{path}: the tombstone has not arrived")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("task_id", type=UUID)
    parser.add_argument("mac_store", type=Path)
    parser.add_argument("iphone_store", type=Path)
    args = parser.parse_args()
    task_id = str(args.task_id).upper()
    try:
        mac_revision = settled_tombstone(args.mac_store, task_id)
        phone_revision = settled_tombstone(args.iphone_store, task_id)
        if mac_revision != phone_revision:
            raise ValueError("The devices have different tombstone revisions")
    except (OSError, ValueError, KeyError) as error:
        parser.exit(1, f"{error}\n")
    print(f"Both devices acknowledged tombstone {mac_revision} for {task_id}.")


if __name__ == "__main__":
    main()
