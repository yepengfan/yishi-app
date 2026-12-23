#!/usr/bin/env python3
"""Prove that a build compiled the replay room shader.

A downloaded Metal toolchain is not proof that the shader was built with it. This reads the build's
activity logs for the `metal` command that compiled DayReplay.metal, checks that the command ran from
the installed toolchain against an SDK inside the selected Xcode, and checks that the shader bundle
holds a compiled library.

usage: check_metal_build.py [--developer-dir DIR] [--toolchain DIR] PATH...

Each PATH is a derived data folder or an archive. Together they must hold the build log and the bundle.
Without the options, the selected Xcode and its installed Metal toolchain are read from xcodebuild.
"""

import argparse
import gzip
import re
import subprocess
import sys
from pathlib import Path

SHADER = "DayReplay.metal"
BUNDLE = "Yishi_YishiReplayRoom.bundle"
COMMAND = re.compile(rb"(/[^\x00\"\s]*)/Metal\.xctoolchain/usr/bin/metal -c ([^\x00\"]*?" + re.escape(SHADER.encode()) + rb")")
SYSROOT = re.compile(r"-isysroot (\S+)")


def canonical(path: str) -> str:
    # The toolchain mounts under /var/run, which macOS reports as /private/var/run.
    return path.removeprefix("/private").rstrip("/")


def compile_commands(paths: list[Path]) -> list[tuple[str, str]]:
    found = []
    for root in paths:
        for log in sorted(root.rglob("*.xcactivitylog")):
            with gzip.open(log) as file:
                data = file.read()
            for match in COMMAND.finditer(data):
                arguments = match.group(2).decode(errors="replace")
                sysroot = SYSROOT.search(arguments)
                found.append((match.group(1).decode(errors="replace"), sysroot.group(1) if sysroot else ""))
    return found


def libraries(paths: list[Path]) -> list[Path]:
    return sorted({library for root in paths for library in root.rglob(f"{BUNDLE}/**/default.metallib")})


def selected_xcode() -> str:
    return subprocess.run(["xcode-select", "-p"], capture_output=True, text=True, check=True).stdout.strip()


def installed_toolchain() -> str:
    shown = subprocess.run(
        ["xcodebuild", "-showComponent", "MetalToolchain"], capture_output=True, text=True, check=True
    ).stdout
    print(shown.strip())
    for line in shown.splitlines():
        if line.startswith("Toolchain Search Path: "):
            return line.removeprefix("Toolchain Search Path: ").strip()
    raise SystemExit("xcodebuild -showComponent MetalToolchain reports no installed toolchain.")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--developer-dir", help="defaults to xcode-select -p")
    parser.add_argument("--toolchain", help="defaults to the Toolchain Search Path from xcodebuild -showComponent")
    parser.add_argument("paths", nargs="+", type=Path)
    args = parser.parse_args(argv)
    args.developer_dir = args.developer_dir or selected_xcode()
    args.toolchain = args.toolchain or installed_toolchain()
    print(f"Selected Xcode: {args.developer_dir}")
    developer, toolchain = canonical(args.developer_dir), canonical(args.toolchain)

    commands = compile_commands(args.paths)
    if not commands:
        print(f"The build did not compile {SHADER}: no metal command in its activity logs.", file=sys.stderr)
        return 1
    failed = False
    for used, sysroot in commands:
        print(f"Compiled {SHADER} with {used}/Metal.xctoolchain/usr/bin/metal and SDK {sysroot or '(none)'}")
        if canonical(used) != toolchain:
            print(f"{used} is not the installed toolchain {args.toolchain}.", file=sys.stderr)
            failed = True
        if not canonical(sysroot).startswith(developer + "/"):
            print(f"SDK {sysroot or '(none)'} is not the selected Xcode {args.developer_dir}.", file=sys.stderr)
            failed = True

    built = [library for library in libraries(args.paths) if library.stat().st_size > 0]
    if not built:
        print(f"No compiled default.metallib in {BUNDLE}.", file=sys.stderr)
        return 1
    for library in built:
        print(f"Built {library} ({library.stat().st_size} bytes)")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
