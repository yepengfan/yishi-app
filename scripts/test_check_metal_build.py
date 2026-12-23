"""Prove that a build compiled the replay room shader with the installed Metal toolchain."""

import gzip
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECKER = ROOT / "scripts" / "check_metal_build.py"
DEVELOPER = "/Applications/Xcode_27.2.app/Contents/Developer"
TOOLCHAIN = "/private/var/run/com.apple.security.cryptexd/mnt/com.apple.MobileAsset.MetalToolchain-v27.2.52.0.abc"


def compile_command(toolchain: str = TOOLCHAIN.removeprefix("/private"), developer: str = DEVELOPER) -> str:
    sdk = f"{developer}/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.2.sdk"
    return (
        f"CompileMetalFile /repo/apple/Sources/YishiReplayRoom/DayReplay.metal (in target 'Yishi_YishiReplayRoom')\x00"
        f"{toolchain}/Metal.xctoolchain/usr/bin/metal -c -target air64-apple-ios27.0 -isysroot {sdk} "
        "-o /dd/Build/Intermediates.noindex/DayReplay.air /repo/apple/Sources/YishiReplayRoom/DayReplay.metal\x00"
    )


class MetalBuildTests(unittest.TestCase):
    def build(self, log: str | None, metallib: bytes | None) -> Path:
        root = Path(self.directory.name) / "DerivedData"
        logs = root / "Logs" / "Build"
        logs.mkdir(parents=True)
        if log is not None:
            with gzip.open(logs / "build.xcactivitylog", "wb") as file:
                file.write(b"SLF0" + log.encode())
        if metallib is not None:
            bundle = root / "Build" / "Products" / "Release-iphoneos" / "Yishi_YishiReplayRoom.bundle"
            bundle.mkdir(parents=True)
            (bundle / "default.metallib").write_bytes(metallib)
        return root

    def check(self, *paths: Path, developer: str = DEVELOPER, toolchain: str = TOOLCHAIN):
        return subprocess.run(
            [sys.executable, str(CHECKER), "--developer-dir", developer, "--toolchain", toolchain, *map(str, paths)],
            capture_output=True,
            text=True,
            check=False,
        )

    def setUp(self) -> None:
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)

    def test_accepts_a_shader_compiled_by_the_installed_toolchain_and_selected_xcode(self) -> None:
        result = self.check(self.build(compile_command(), b"MTLB" + bytes(64)))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("DayReplay.metal", result.stdout)
        self.assertIn("MetalToolchain-v27.2.52.0.abc", result.stdout)
        self.assertIn("iPhoneOS27.2.sdk", result.stdout)
        self.assertIn("default.metallib", result.stdout)

    def test_fails_when_the_build_did_not_compile_the_shader(self) -> None:
        result = self.check(self.build("CompileSwift /repo/apple/Sources/YishiUI/Thing.swift\x00", b"MTLB" + bytes(64)))
        self.assertEqual(result.returncode, 1)
        self.assertIn("did not compile DayReplay.metal", result.stderr)

    def test_fails_when_another_toolchain_compiled_the_shader(self) -> None:
        other = "/var/run/com.apple.security.cryptexd/mnt/com.apple.MobileAsset.MetalToolchain-v27.3.47.0.xyz"
        result = self.check(self.build(compile_command(toolchain=other), b"MTLB" + bytes(64)))
        self.assertEqual(result.returncode, 1)
        self.assertIn("not the installed toolchain", result.stderr)

    def test_fails_when_another_xcode_provided_the_sdk(self) -> None:
        other = "/Applications/Xcode_27.1.app/Contents/Developer"
        result = self.check(self.build(compile_command(developer=other), b"MTLB" + bytes(64)))
        self.assertEqual(result.returncode, 1)
        self.assertIn("not the selected Xcode", result.stderr)

    def test_fails_without_a_compiled_library_in_the_bundle(self) -> None:
        for metallib in (None, b""):
            with self.subTest(metallib=metallib):
                self.directory = tempfile.TemporaryDirectory()
                self.addCleanup(self.directory.cleanup)
                result = self.check(self.build(compile_command(), metallib))
                self.assertEqual(result.returncode, 1)
                self.assertIn("default.metallib", result.stderr)

    def test_finds_the_log_and_the_library_in_separate_folders(self) -> None:
        derived = self.build(compile_command(), None)
        archive = Path(self.directory.name) / "iOS.xcarchive" / "Products" / "Applications" / "Yishi.app"
        bundle = archive / "Yishi_YishiReplayRoom.bundle"
        bundle.mkdir(parents=True)
        (bundle / "default.metallib").write_bytes(b"MTLB" + bytes(64))
        result = self.check(derived, Path(self.directory.name) / "iOS.xcarchive")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
