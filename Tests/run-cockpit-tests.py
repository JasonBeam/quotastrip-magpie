#!/usr/bin/env python3
"""Semantic, opt-in and responsive-layout checks for the native cockpit lab."""

from pathlib import Path
import subprocess
import sys
import tempfile

from swiftenv import SWIFTC_CMD


ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources"

HARNESS = r'''
import AppKit
import SwiftUI

func L(_ en: String, _ zh: String) -> String { zh }

var failures = 0
func expect(_ condition: Bool, _ label: String) {
    if condition {
        print("ok:", label)
    } else {
        failures += 1
        print("FAIL:", label)
    }
}

unsetenv("QS_COCKPIT_DESIGN")
expect(CockpitExperiment.design == nil, "cockpit is opt-in when no environment selector exists")
expect(CockpitLayout.allCases.count == 3, "three materially different cockpit layouts exist")
expect(Set(CockpitLayout.allCases.map(\.surfaceWidth)).count == 3,
       "each cockpit has a distinct information architecture width")
unsetenv("QS_ARCADE_DESIGN")
expect(ArcadeCockpitExperiment.design == nil,
       "Quiet Horizon remains opt-in")
setenv("QS_ARCADE_DESIGN", "horizon", 1)
expect(ArcadeCockpitExperiment.design == .horizon,
       "the environment selector reaches Quiet Horizon")
expect(ArcadeCockpitLayout.horizon.surfaceWidth < ArcadeCockpitLayout.arcade.surfaceWidth,
       "Quiet Horizon tightens the panel without shrinking the Touch Bar")
expect(ArcadeCockpitLayout.horizon.fixedHeight == 654,
       "Quiet Horizon owns one fixed external popover height")
expect(ArcadeCockpitLayout.arcade.fixedHeight == nil,
       "legacy Arcade keeps its content-driven height")
unsetenv("QS_ARCADE_DESIGN")

let empty = DashboardPresentation.build(UsageSnapshot())
let report = UsageCockpitReport.plainText(
    empty,
    generatedAt: Date(timeIntervalSince1970: 1_800_000_000)
)
expect(report.contains("today_tokens\tunknown"),
       "missing token data stays unknown in the exported report")
expect(!report.lowercased().contains("days_remaining"),
       "the report never invents a cross-currency days-remaining estimate")
expect(report.contains("mixed quota/credits/currency are never aggregated"),
       "the export states its non-aggregation boundary")

exit(failures == 0 ? 0 : 1)
'''


def swift_checks() -> bool:
    sources = [
        SOURCES / "UsageArcade.swift",
        SOURCES / "UsageHorizon.swift",
        SOURCES / "UsageCockpit.swift",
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
    with tempfile.TemporaryDirectory(prefix="quotastrip-cockpit-tests-") as folder:
        work = Path(folder)
        harness = work / "main.swift"
        harness.write_text(HARNESS, encoding="utf-8")
        binary = work / "cockpit-tests"
        compiled = subprocess.run(
            [
                *SWIFTC_CMD,
                "-swift-version", "5",
                "-target", "arm64-apple-macosx11.0",
                "-D", "QS_COCKPIT",
                *[str(path) for path in sources],
                str(harness),
                "-o", str(binary),
                "-framework", "AppKit",
                "-framework", "SwiftUI",
            ],
            capture_output=True,
            text=True,
            timeout=300,
        )
        if compiled.returncode != 0:
            sys.stderr.write(compiled.stdout + compiled.stderr)
            return False
        run = subprocess.run([str(binary)], capture_output=True, text=True, timeout=120)
        sys.stdout.write(run.stdout)
        sys.stderr.write(run.stderr)
        return run.returncode == 0


def source_checks() -> bool:
    source = (SOURCES / "UsageCockpit.swift").read_text(encoding="utf-8")
    arcade = (SOURCES / "UsageArcade.swift").read_text(encoding="utf-8")
    horizon = (SOURCES / "UsageHorizon.swift").read_text(encoding="utf-8")
    panel = (SOURCES / "UsagePanel.swift").read_text(encoding="utf-8")
    strip = (SOURCES / "TouchBarStripView.swift").read_text(encoding="utf-8")
    pair = (SOURCES / "TouchBarPairView.swift").read_text(encoding="utf-8")
    main = (SOURCES / "main.swift").read_text(encoding="utf-8")
    renderer = (ROOT / "Tests/designs/UsageDashboardLab.swift").read_text(
        encoding="utf-8"
    )
    checks = [
        (
            "private struct Pixels: Shape" in source
            and ".clipped()" in source,
            "the dot matrix is bounded by its own shape and clip",
        ),
        (
            "columns: width < 500 ? 1 : 2" in source,
            "provider cards collapse to one readable column below 500pt",
        ),
        (
            "if width < 500 {" in source
            and "signalHeroTelemetry(token, tight: tight, compact: true)" in source,
            "compact hero and lower modules use deliberate vertical compositions",
        ),
        (
            "canvas" not in source.lower(),
            "the laboratory remains compatible with macOS 11",
        ),
        (
            "window.setContentSize(finalSize)" in renderer,
            "tall previews resize their host window before capture",
        ),
        (
            "private struct HorizonProviderDeck" in horizon
            and "selected ? selectedWidth : normalWidth" in horizon,
            "Quiet Horizon uses one expanding provider rail instead of card grids",
        ),
        (
            "HorizonDotPercent" in horizon
            and ".clipped()" in horizon,
            "the focal dot matrix remains bounded at real panel size",
        ),
        (
            "fixedSize(horizontal: true, vertical: false)" in horizon,
            "the compact percent suffix cannot collapse into vertical text",
        ),
        (
            "layoutSubtreeIfNeeded()" not in strip
            and "layoutSubtreeIfNeeded()" not in pair
            and "layoutSubtreeIfNeeded()" not in panel
            and "needsLayout = true" in strip
            and "needsLayout = true" in pair,
            "production views delegate relayout to AppKit without recursive layout calls",
        ),
        (
            "statusItem.button?.imagePosition = .imageOnly" in main
            and "if text.isEmpty && !attention" in main
            and "guard !lastMenuBarTitle.isEmpty || lastMenuBarAttention" in main
            and "&& toolTip == lastMenuBarToolTip" in main
            and "lastMenuBarToolTip = toolTip" in main,
            "an empty menu-bar title never rebuilds the status-item scene",
        ),
        (
            "HorizonHeatInspector" in horizon
            and "@Binding var selection: HorizonBucket?" in horizon
            and "selection = selected ? nil : bucket" in horizon,
            "each heatmap day is a persistent, toggleable inspector target",
        ),
        (
            "@Binding var hover: HorizonBucket?" in horizon
            and "hover = bucket" in horizon
            and "let hoveredHere = hover == bucket" in horizon
            and "if !inside { hover = nil }" in horizon
            and "if let bucket = hoveredHeat ?? inspectedHeat" in horizon
            and "mode: selected ? .selected : .scanning" in horizon,
            "heatmap scanning survives gaps and fast exits while click pins",
        ),
        (
            "let scanning = hoveredHere && !selected" in horizon
            and "theme.accent.opacity(0.055)" in horizon
            and "theme.accent.opacity(0.82)" in horizon
            and ".easeOut(duration: 0.12)" in horizon
            and "accessibilityReduceMotion" in horizon,
            "hover scanning has a restrained column highlight and motion fallback",
        ),
        (
            "HorizonHistoryBuckets.make" in horizon
            and "previewHoveredHeatLabel" in horizon
            and "seedPreviewHoverIfNeeded()" in horizon,
            "the scan state is reproducible in the synthetic design lab",
        ),
        (
            "horizon-history-scan-today-dark" in renderer
            and ".build(labModel.snapshot).heatDays.last?.label" in renderer
            and "String(todayLabel.suffix(5))" in renderer,
            "the rightmost current-day scan is a deterministic preview",
        ),
        (
            "private struct HorizonHeatHoverBubble" in horizon
            and "showsHoverBubble: true" in horizon
            and "showsHoverBubble: false" in horizon
            and "guard allowsPointerHover else" in horizon
            and "let clampedX = min(max(center, halfWidth)" in horizon,
            "history hover readout follows the active column and stays inside",
        ),
        (
            "private struct HorizonRangeChoice" in horizon
            and "CircularProgressViewStyle(tint: theme.ink)" in horizon
            and ".animation(reduceMotion ? nil : .easeOut(duration: 0.12)" in horizon
            and "configuration.isPressed && !reduceMotion" in horizon
            and "previewSyncing" in horizon,
            "range and refresh controls expose restrained hover and busy feedback",
        ),
        (
            "private struct HorizonSurfaceTab" in horizon
            and "@State private var backHovering" in horizon
            and "hoveredHeat = nil" in horizon
            and "surface = item" in horizon,
            "navigation, settings tabs and range changes clear stale hover",
        ),
        (
            "private struct HorizonProviderKey" in horizon
            and ".buttonStyle(HorizonPressStyle(hover: theme.hover))" in horizon
            and "reduceMotion ? nil : .easeOut(duration: 0.14)" in horizon
            and "reduceMotion ? nil : .easeOut(duration: 0.1)" in horizon,
            "provider focus and press feedback respect Reduce Motion",
        ),
        (
            "private struct HorizonFocusHeader" in horizon
            and "@State private var outgoingProvider" in horizon
            and ".scaleEffect(0.985" in horizon
            and "withAnimation(.spring(response: 0.34," in horizon
            and "dampingFraction: 0.88)" in horizon
            and "DispatchQueue.main.async {" in horizon
            and "accessibilityHidden(true)" in horizon
            and 'id("focus-header-\\(provider.id)")' not in horizon
            and "todayInstrument(token, revealed: trendRevealed)" in horizon,
            "provider focus hands off in a stable Apple-spring crossfade without identity loss",
        ),
        (
            "private func providerMetricText(size: CGFloat) -> some View" in horizon
            and "providerMetricText(size: compact ? 17 : 19)" in horizon
            and "providerMetricText(size: compact ? 12 : 13)" in horizon
            and "private var metricColor: Color" not in horizon,
            "provider rail metrics share one ink colour across focus states and data types",
        ),
        (
            "HorizonModelUsage(provider: provider" in horizon
            and "private struct HorizonModelUsage" in horizon
            and "Array(provider.models.prefix(limit))" in horizon
            and "DashboardFormat.compactTokens(row.tokens)" in horizon,
            "provider facts include a compact per-model token breakdown",
        ),
        (
            "private struct HorizonModelUsageRow" in horizon
            and "Button(action: openDetails)" in horizon
            and "withAnimation(.easeOut(duration: 0.38)" in horizon
            and ".scaleEffect(x: revealed ? 1 : 0" in horizon
            and "openDetails: {\n                                  navigate(.provider(provider.id))"
                in horizon,
            "model rows reveal their share, react to hover and open provider detail",
        ),
        (
            "private var limit: Int { compact ? 4 : 6 }" in horizon
            and "Array(provider.models.dropFirst(limit))" in horizon
            and "hiddenModels.count" in horizon,
            "model breakdown caps long lists and preserves the remaining total",
        ),
        (
            "private struct HorizonModelOverflowButton" in horizon
            and "showsAllModels" in horizon
            and "showsAllModels\n            ? provider.models" in horizon
            and "withAnimation(.easeOut(duration: 0.22))" in horizon
            and ".rotationEffect(.degrees(expanded ? 180 : 0))" in horizon
            and "onChange(of: provider.id)" in horizon,
            "long model lists expand and collapse with animated disclosure",
        ),
        (
            "private var displayNames: [String: String]" in horizon
            and "Dictionary(grouping: provider.models)" in horizon
            and "\\(base) · \\(suffix)" in horizon
            and "displayName: displayNames[row.id]" in horizon,
            "colliding model display names keep their useful release suffix",
        ),
        (
            "private struct HorizonQuotaTrack" in horizon
            and "@State private var revealedFilled = 0" in horizon
            and "index < revealedFilled" in horizon
            and "delay(Double(index) * 0.009)" in horizon
            and "private func reveal(_ target: Int)" in horizon,
            "quota segments scan in sequentially and respect Reduce Motion",
        ),
        (
            "model.$snapshot.dropFirst()" in horizon
            and "snapshot.updatedAt != refreshBaseline" in horizon
            and "previewMaterial ? 0.8 : 5.0" in horizon
            and "beginRefresh()" in horizon
            and "finishRefresh()" in horizon,
            "production refresh feedback ends on a real snapshot update",
        ),
        (
            "HorizonDotFigure.supports(balance)" in horizon
            and '"¥": ["10001"' in horizon,
            "currency balances join the same pixel-figure language",
        ),
        (
            "private struct HorizonTrace" in horizon
            and "let revealed: Bool" in horizon
            and ".trim(from: 0, to: revealed ? 1 : 0)" in horizon
            and "private func smoothPath(points: [CGPoint], maxY: CGFloat)" in horizon
            and "path.addCurve(to: next" in horizon
            and "@State private var trendRevealed = false" in horizon
            and "todayInstrument(token, revealed: trendRevealed)" in horizon
            and "HorizonFocusHeader(provider: provider" in horizon,
            "global trend draws once, smooths real samples and survives provider focus changes",
        ),
        (
            "private struct HorizonTrace" in horizon
            and "let labels: [String]" in horizon
            and "@Binding var hoveredIndex: Int?" in horizon
            and "@Binding var pinnedIndex: Int?" in horizon
            and "if pinnedIndex == index" in horizon
            and "pinnedIndex = nil" in horizon
            and "pinnedIndex = index" in horizon
            and "Rectangle()\n                            .fill(Color.clear)" in horizon
            and "private func helpText(at index: Int)" in horizon
            and "private func trendReadout(_ index: Int?)" in horizon
            and "Image(systemName: \"pin.fill\")" in horizon,
            "trend samples scan on hover, pin on click and expose date-specific readouts",
        ),
        (
            "@State private var pinPulseExpanded = true" in horizon
            and "HorizonInteractionFeedback.selection()" in horizon
            and "NSHapticFeedbackManager.defaultPerformer.perform(" in horizon
            and "scaleEffect(pinPulseExpanded ? 1.95 : 0.82)" in horizon
            and "withAnimation(.easeOut(duration: 0.34))" in horizon,
            "selection feedback uses a restrained pulse and native trackpad haptic",
        ),
        (
            "ScrollView(.vertical, showsIndicators: false)" in horizon
            and "private struct HorizonScrollReporter: NSViewRepresentable" in horizon
            and "pageScrollOffsets[pageScrollKey(page)] = liveScrollOffset" in horizon
            and "pageScrollOffsets[pageScrollKey(target)] ?? 0" in horizon
            and "pageContent\n                    .id(pageScrollKey(page))" in horizon,
            "one Horizon route viewport reports and restores per-page scroll offsets",
        ),
        (
            "model.requestHorizonEscape()" in panel
            and "override var canBecomeKey: Bool { true }" in panel
            and "panel.makeKey()" in panel
            and "model.$horizonEscapeRequest.dropFirst()" in horizon
            and "trendPinnedIndex != nil && page == .overview" in horizon,
            "ESC reaches a key-capable panel and clears pinned trend, details or routes",
        ),
        (
            "fixedHorizonHeight" in panel
            and "NSSize(width: surfaceWidth, height: fixedHorizonHeight)" in panel,
            "the AppKit host never measures page content to resize Horizon",
        ),
        (
            "#if QS_HORIZON_DEFAULT" in arcade
            and "return .horizon" in arcade
            and "-D QS_HORIZON_DEFAULT" in Path("build.sh").read_text(encoding="utf-8"),
            "production defaults to Quiet Horizon while labs and environment overrides stay available",
        ),
    ]
    failures = 0
    for condition, label in checks:
        if condition:
            print("ok:", label)
        else:
            print("FAIL:", label)
            failures += 1
    return failures == 0


def main() -> int:
    return 0 if source_checks() and swift_checks() else 1


if __name__ == "__main__":
    raise SystemExit(main())
