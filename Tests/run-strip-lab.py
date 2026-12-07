#!/usr/bin/env python3
"""跑配置驱动 Touch Bar 栏位的夹具测试并输出真实尺寸渲染图。

编译 Sources/*.swift（main.swift 去掉 app.run() 入口）+ Tests/strip-lab-main.swift，
用固定夹具数据渲染 1/2/3/5/6 家 × 六种状态，输出 1x 与 2x PNG 及两张对比图。
"""
from swiftenv import SWIFTC_CMD

import pathlib
import subprocess
import sys
import tempfile


ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources"
OUTPUT = pathlib.Path("/tmp/quotastrip-renders/strip-config")
KEEPS = ROOT / "DesignPreviews" / "quotastrip-next" / "strip-config"


def main() -> int:
    body = (SOURCES / "main.swift").read_text(encoding="utf-8")
    body = body[:body.index("let app = NSApplication.shared")]
    patch = (
        'private let logo: NSImage? = Bundle.main.path(forResource: "magpie-logo", ofType: "png")\n'
        '        .flatMap { NSImage(contentsOfFile: $0) }'
    )
    qwen = (SOURCES / "QwenTouchBarView.swift").read_text(encoding="utf-8")
    if patch not in qwen:
        print("FAIL: Magpie logo lookup not found")
        return 1

    lab = (ROOT / "Tests" / "strip-lab-main.swift").read_text(encoding="utf-8")

    with tempfile.TemporaryDirectory(prefix="quotastrip-strip-lab-") as folder:
        work = pathlib.Path(folder)
        # 默认配置只代表出厂状态；回归渲染必须显式选择生产配置口径，
        # 不能让旧 fixture 把 Magpie 已经移除的 TP 指标重新打开。
        lab = lab.replace(
            "func makeStrip(_ kinds: [TouchBarProviderKind], _ scene: Scene) -> TouchBarStripView {",
            '''let fixtureConfig = DisplayConfig(defaults: .standard)
fixtureConfig.setMetrics("magpie", .touchBar, [.todayTokens])

func makeStrip(_ kinds: [TouchBarProviderKind], _ scene: Scene) -> TouchBarStripView {''')
        (work / "QuotaStripBody.swift").write_text(body, encoding="utf-8")
        (work / "QwenTouchBarView.swift").write_text(qwen, encoding="utf-8")
        (work / "main.swift").write_text(lab, encoding="utf-8")
        skip = {"main.swift", "QwenTouchBarView.swift"}
        extras = sorted(path for path in SOURCES.glob("*.swift") if path.name not in skip)
        files = [work / "QuotaStripBody.swift", work / "QwenTouchBarView.swift"] + extras
        binary = work / "strip-lab"
        compile_result = subprocess.run(
            [
                *SWIFTC_CMD,
                "-swift-version",
                "5",
                "-target",
                "arm64-apple-macosx11.0",
                *map(str, files),
                str(work / "main.swift"),
                "-o",
                str(binary),
                "-framework",
                "AppKit",
                "-framework",
                "ServiceManagement",
                "-framework",
                "Security",
                "-F",
                "/System/Library/PrivateFrameworks",
                "-framework",
                "DFRFoundation",
            ],
            capture_output=True,
            text=True,
            timeout=300,
        )
        if compile_result.returncode != 0:
            sys.stderr.write(compile_result.stdout + compile_result.stderr)
            return compile_result.returncode

        OUTPUT.mkdir(parents=True, exist_ok=True)
        run_result = subprocess.run(
            [str(binary), str(OUTPUT)],
            env={"QS_RESOURCE_DIR": str(ROOT / "Resources"), "PATH": "/usr/bin:/bin"},
            capture_output=True,
            text=True,
            timeout=300,
        )
        sys.stdout.write(run_result.stdout)
        sys.stderr.write(run_result.stderr)
        if run_result.returncode != 0:
            return run_result.returncode

    # 两张对比图归档进仓库，方便直接对比查看；单张渲染留在 /tmp。
    KEEPS.mkdir(parents=True, exist_ok=True)
    for name in ("strip-states-sheet.png", "strip-layouts-sheet.png"):
        (KEEPS / name).write_bytes((OUTPUT / name).read_bytes())
    print("wrote", OUTPUT)
    print("kept", KEEPS)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
