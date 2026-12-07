#!/usr/bin/env python3
from swiftenv import SWIFTC_CMD
"""Semantic and architecture checks for the opt-in usage dashboard."""

import pathlib
import subprocess
import sys
import tempfile


ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources"

HARNESS = r'''
import AppKit
import SwiftUI

func L(_ en: String, _ zh: String) -> String { zh }

var failures = 0
func expect(_ condition: @autoclosure () -> Bool, _ label: String) {
    if condition() {
        print("ok:", label)
    } else {
        failures += 1
        print("FAIL:", label)
    }
}

expect(DashboardFormat.compactTokens(nil) == "—", "unknown tokens stay unknown")
expect(DashboardFormat.compactTokens(0) == "0", "a real zero token value stays zero")
expect(DashboardFormat.compactTokens(9_999) == "9,999", "small token values retain digits")
expect(DashboardFormat.compactTokens(99_999) == "10.0万", "ten-thousand formatting rounds once")
expect(DashboardFormat.compactTokens(100_000_000) == "1.00亿", "hundred-million formatting")
expect(DashboardFormat.heroTokens(nil).figure == "—", "hero never invents a total")
expect(DashboardFormat.balance(nil) == "—", "missing balance never becomes zero")

let history = (0..<40).map { index -> MagpieDecode.HeatDay in
    let day = String(format: "2026-10-%02d", index + 1)
    let active = index % 4 == 0 || index == 25
    let tokens: Int64 = index == 25 ? 90_000 : (active ? 1_000 : 0)
    return MagpieDecode.HeatDay(label: day, tokens: tokens,
                                calls: active ? 1 : 0, cost: nil)
}
let last30 = DashboardHistoryWindow.visible(history, range: 30)
expect(last30.count == 30, "history range limits the visible days")
expect(DashboardHistoryWindow.activeDays(last30) < DashboardHistoryWindow.activeDays(history),
       "range change also recomputes active-day totals")
expect(DashboardHistoryWindow.peakText(last30) == "10-26 · 9.0万",
       "peak is computed inside the selected history range")
expect(DashboardHistoryWindow.visible(history, range: 0).isEmpty,
       "a non-positive history range has no claimed data")

var empty = UsageSnapshot()
let emptyPresentation = DashboardPresentation.build(empty)
expect(emptyPresentation.todayTokens == nil, "empty snapshot has no total")
expect(emptyPresentation.providers.count == 5, "Magpie is a source, not a sixth usage pool")
expect(!emptyPresentation.providers.contains(where: { $0.id == "magpie" }),
       "gateway is not mixed with provider quotas")
expect(emptyPresentation.providers.allSatisfy { $0.mainMetric == "—" },
       "empty providers do not fabricate 0% or ¥0.00")
expect(emptyPresentation.providers.first(where: { $0.id == "codex" })?.kind == .rollingQuota,
       "Codex is classified as rolling quota")
expect(emptyPresentation.providers.first(where: { $0.id == "deepseek" })?.kind == .balance,
       "DeepSeek stays a balance-only presentation until real balance data exists")

var live = UsageSnapshot()
let epoch = Date().addingTimeInterval(3_600)
live.codexRows = [UsageQuotaRow(label: "5h", remainingPercent: 17,
                               resetText: "", resetAt: epoch, windowSeconds: 18_000)]
live.kimiQuotaRows = [
    UsageQuotaRow(label: "5h", remainingPercent: 80, resetText: "", resetAt: epoch),
    UsageQuotaRow(label: "7d", remainingPercent: 55, resetText: "", resetAt: epoch),
]
live.qwenPlan = QwenPlan(plan: "Standard", status: "live", source: "fixture", note: "",
                         observedAt: Date(), maxAge: 3600,
                         windows: [QwenPlanWindow(key: "month", label: "月度 Credits",
                                                  limit: 80_000, usedPercent: 88,
                                                  resetAt: epoch, unit: "Credits")])
live.qianfanQuotaRows = [UsageQuotaRow(label: "月度 Credits", remainingPercent: 69,
                                        resetText: "", resetAt: epoch)]
live.balanceText = "¥10.75"
live.deepSeekTodayTokens = 4_000_000
live.magpieQwenToday = MagpieDecode.QwenUsage(calls: 2, tokens: 56_000_000, cost: nil)
live.magpieKimiToday = MagpieDecode.QwenUsage(calls: 2, tokens: 8_000_000, cost: nil)
live.todayAllTokens = 110_000_000
live.weekAllTokens = 300_000_000
live.magpieTodaySessions = 13
live.magpieRunning = true
live.updatedAt = Date()

let presentation = DashboardPresentation.build(live)
expect(presentation.todayTokens == 110_000_000, "hero uses the shared de-duplicated total")
expect(presentation.providers.first(where: { $0.id == "qwen" })?.leadingQuota?.remainingPercent == 12,
       "usedPercent is converted to remainingPercent exactly once")
expect(presentation.providers.first(where: { $0.id == "qwen" })?.leadingQuota?.usedText
       == "已用约 70,400 / 80,000",
       "qwen dashboard exposes absolute used credits derived from the official cap")
expect(presentation.providers.first(where: { $0.id == "qwen" })?.todayTokens == 56_000_000,
       "Qwen plan and Magpie usage are combined in one provider presentation")
expect(presentation.providers.first(where: { $0.id == "kimi" })?.quotas.count == 2,
       "Kimi preserves both 5h and 7d quota windows")
expect(presentation.providers.first(where: { $0.id == "deepseek" })?.balanceText == "¥10.75",
       "DeepSeek keeps currency balance semantics")
expect(presentation.attentionCount == 2,
       "Codex and Qwen low quotas need attention without changing non-quota providers")

var stale = live
stale.codexStale = true
stale.deepSeekMessage = "offline fixture"
let stalePresentation = DashboardPresentation.build(stale)
expect(stalePresentation.providers.first(where: { $0.id == "codex" })?.availability == .stale,
       "stale snapshots are labelled cached")
expect(stalePresentation.providers.first(where: { $0.id == "deepseek" })?.availability == .unavailable,
       "provider errors are local to that provider")
expect(stalePresentation.providers.first(where: { $0.id == "qwen" })?.availability == .live,
       "one provider failure does not poison every provider")

expect(DashboardDesign.allCases.count == 4, "four materially different prototypes exist")
expect(DashboardExperiment.design == nil, "the dashboard is opt-in by default")

exit(failures == 0 ? 0 : 1)
'''


def main() -> int:
    source_files = [
        SOURCES / "UsageDashboard.swift",
        SOURCES / "UsagePanel.swift",
        SOURCES / "DSHSessionProvider.swift",
        SOURCES / "DSHBalanceProvider.swift",
        SOURCES / "QwenPlanModels.swift",
        SOURCES / "MagpieProvider.swift",
        SOURCES / "DisplayConfig.swift",
        SOURCES / "TouchBarTrioView.swift",
        SOURCES / "TouchBarStripView.swift",
        SOURCES / "QwenTouchBarView.swift",
    ]
    with tempfile.TemporaryDirectory(prefix="quotastrip-dashboard-tests-") as folder:
        work = pathlib.Path(folder)
        harness = work / "main.swift"
        harness.write_text(HARNESS, encoding="utf-8")
        binary = work / "dashboard-tests"
        compile_run = subprocess.run(
            [
                *SWIFTC_CMD,
                "-swift-version", "5",
                "-target", "arm64-apple-macosx11.0",
                *[str(path) for path in source_files],
                str(harness),
                "-o", str(binary),
                "-framework", "AppKit",
                "-framework", "SwiftUI",
            ],
            capture_output=True,
            text=True,
            timeout=300,
        )
        if compile_run.returncode != 0:
            sys.stderr.write(compile_run.stdout + compile_run.stderr)
            return compile_run.returncode
        run = subprocess.run([str(binary)], capture_output=True, text=True, timeout=120)
        sys.stdout.write(run.stdout)
        sys.stderr.write(run.stderr)
        return run.returncode


if __name__ == "__main__":
    raise SystemExit(main())
