#!/usr/bin/env python3
"""Isolated synthetic Qwen Token Plan tests. Never touches Chrome/network/credentials."""
from pathlib import Path
import subprocess
from swiftenv import SWIFTC_CMD
import tempfile

root = Path(__file__).resolve().parent.parent
with tempfile.TemporaryDirectory(prefix="quotastrip-plan-tests-") as temporary:
    executable = Path(temporary) / "plan-tests"
    subprocess.run([
        *SWIFTC_CMD, "-swift-version", "5",
        str(root / "Sources" / "QwenPlanModels.swift"),
        str(root / "Tests" / "test-qwen-plan-models.swift"), "-o", str(executable),
        "-framework", "AppKit",
        "-framework", "Security",
    ], check=True)
    subprocess.run([str(executable)], check=True)

    web_executable = Path(temporary) / "qwen-web-cookie-tests"
    subprocess.run([
        *SWIFTC_CMD, "-swift-version", "5",
        str(root / "Sources" / "QwenPlanModels.swift"),
        str(root / "Sources" / "QwenWebCookieProvider.swift"),
        str(root / "Tests" / "test-qwen-web-provider.swift"),
        "-o", str(web_executable),
        "-framework", "AppKit",
        "-framework", "Security",
    ], check=True)
    subprocess.run([str(web_executable)], check=True)
