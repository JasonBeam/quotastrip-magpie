#!/usr/bin/env python3
from swiftenv import SWIFTC_CMD

import pathlib
import subprocess
import sys
import tempfile


ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources"
OUTPUT = pathlib.Path("/tmp/quotastrip-renders/tfb-trio")

MAIN = r'''
import AppKit

let app = NSApplication.shared
app.appearance = NSAppearance(named: .darkAqua)

var checks = 0
func expect(_ condition: @autoclosure () -> Bool, _ name: String) {
    checks += 1
    if !condition() {
        print("FAIL: \(name)")
        exit(1)
    }
}

func providerData(
    five: Double? = nil, week: Double? = nil, token: Double? = nil, today: Int64? = nil,
    fiveReset: Date? = nil, weekReset: Date? = nil,
    stale: Bool = false, unavailable: Bool = false
) -> TouchBarTrioProviderData {
    TouchBarTrioProviderData(
        fiveHour: five, week: week, fiveHourReset: fiveReset, weekReset: weekReset,
        tokenPlan: token, todayTokens: today,
        stale: stale, unavailable: unavailable
    )
}

func fill(_ view: TouchBarTrioView) {
    view.codexCell.data = providerData(five: 72, week: 67,
        fiveReset: Date().addingTimeInterval(4_960),
        weekReset: Date().addingTimeInterval(266_400))
    view.kimiCell.data = providerData(five: 100, week: 82,
        fiveReset: Date().addingTimeInterval(16_800),
        weekReset: Date().addingTimeInterval(439_200))
    view.magpieCell.data = providerData(token: 38.1, today: 610_000_000)
}

func blank(_ size: NSSize, scale: CGFloat = 2) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
        pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.black.setFill()
    NSRect(origin: .zero, size: size).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func render(_ view: NSView, scale: CGFloat = 2) -> NSBitmapImageRep {
    let rep = blank(view.bounds.size, scale: scale)
    guard let piece = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return rep }
    view.cacheDisplay(in: view.bounds, to: piece)
    let source = NSImage(size: view.bounds.size)
    source.addRepresentation(piece)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    source.draw(in: view.bounds, from: .zero, operation: .sourceOver,
                fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func image(_ rep: NSBitmapImageRep) -> NSImage {
    let img = NSImage(size: rep.size)
    img.addRepresentation(rep)
    return img
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

var rendered: [(TouchBarTrioStyle, NSBitmapImageRep)] = []
for style in TouchBarTrioStyle.allCases {
    let view = TouchBarTrioView(style: style)
    fill(view)
    view.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                        height: TouchBarTrioView.viewHeight)
    view.layoutSubtreeIfNeeded()
    rendered.append((style, render(view)))
    try! rendered.last!.1.representation(using: .png, properties: [:])!.write(
        to: folder.appendingPathComponent(
            style.rawValue.replacingOccurrences(of: "([A-Z])", with: "-$1",
                                                options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: "-")).lowercased() + ".png"
        )
    )
    let oneX = render(view, scale: 1)
    try! oneX.representation(using: .png, properties: [:])!.write(
        to: folder.appendingPathComponent(
            style.rawValue.replacingOccurrences(of: "([A-Z])", with: "-$1",
                                                options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: "-")).lowercased() + "-1x.png"
        )
    )
}

for lensStyle in [TouchBarTrioStyle.touchLens, .dotMatrix] {
    let prefix = lensStyle == .touchLens ? "touch-lens" : "dot-matrix"
    for (label, provider) in [
        ("codex", TouchBarProviderKind.codex),
        ("kimi", TouchBarProviderKind.kimi),
        ("magpie", TouchBarProviderKind.magpie),
    ] {
        let view = TouchBarTrioView(style: lensStyle)
        fill(view)
        view.setFocusedProvider(provider, animated: false)
        view.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                            height: TouchBarTrioView.viewHeight)
        view.layoutSubtreeIfNeeded()
        let focused2x = render(view)
        let focused1x = render(view, scale: 1)
        try! focused2x.representation(using: .png, properties: [:])!.write(
            to: folder.appendingPathComponent("\(prefix)-focus-\(label).png")
        )
        try! focused1x.representation(using: .png, properties: [:])!.write(
            to: folder.appendingPathComponent("\(prefix)-focus-\(label)-1x.png")
        )
    }
}

let check = TouchBarTrioView(style: .focusComplication)
check.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                     height: TouchBarTrioView.viewHeight)
check.layoutSubtreeIfNeeded()
let third = TouchBarTrioView.viewWidth / 3
expect(abs(check.codexCell.frame.minX - 0) < 0.001, "Codex starts at x=0")
expect(abs(check.kimiCell.frame.minX - third) < 0.001, "Kimi starts at the second third")
expect(abs(check.magpieCell.frame.minX - third * 2) < 0.001, "Magpie starts at the final third")
expect(abs(check.codexCell.frame.width - third) < 0.001, "Codex lane is exactly one third")
expect(abs(check.kimiCell.frame.width - third) < 0.001, "Kimi lane is exactly one third")
expect(abs(check.magpieCell.frame.width - third) < 0.001, "Magpie lane is exactly one third")
expect(check.cell(at: NSPoint(x: 10, y: 15)) === check.codexCell, "left third hits Codex")
expect(check.cell(at: NSPoint(x: third + 10, y: 15)) === check.kimiCell, "middle third hits Kimi")
expect(check.cell(at: NSPoint(x: third * 2 + 10, y: 15)) === check.magpieCell,
       "right third hits Magpie")

let staleKimi = MagpieQuota(
    provider: "kimi", name: "Kimi Code", kind: "plan", plan: "", user: "",
    windows: [
        MagpieWindow(name: "5 hours", used: 12, remaining: 88,
                     resetsAt: nil, display: nil, lane: nil),
        MagpieWindow(name: "7 days", used: 70, remaining: 30,
                     resetsAt: nil, display: nil, lane: nil),
    ],
    balance: nil, readAt: nil, resetsCount: 0,
    error: "temporary timeout", lastServedAt: nil
)
expect(TouchBarTrioView.percent("5 hours", from: staleKimi) == 88,
       "stale Kimi 5h keeps its last good value")
expect(TouchBarTrioView.percent("7 days", from: staleKimi) == 30,
       "stale Kimi 7d keeps its last good value")

var codexTaps = 0, kimiTaps = 0, magpieTaps = 0
check.onCodexTap = { codexTaps += 1 }
check.onKimiTap = { kimiTaps += 1 }
check.onMagpieTap = { magpieTaps += 1 }
expect(check.codexCell.accessibilityPerformPress(), "Codex accessibility press succeeds")
expect(check.kimiCell.accessibilityPerformPress(), "Kimi accessibility press succeeds")
expect(check.magpieCell.accessibilityPerformPress(), "Magpie accessibility press succeeds")
expect(codexTaps == 1 && kimiTaps == 1 && magpieTaps == 1,
       "each provider button invokes only its own callback")
expect(check.codexCell.accessibilityRole() == .button, "Codex exposes button role")
expect(check.kimiCell.accessibilityRole() == .button, "Kimi exposes button role")
expect(check.magpieCell.accessibilityRole() == .button, "Magpie exposes button role")
expect(check.refreshCountdowns() == 3,
       "minute timer invalidates all three provider cells")

let lens = TouchBarTrioView(style: .touchLens)
lens.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                    height: TouchBarTrioView.viewHeight)
lens.layoutSubtreeIfNeeded()
lens.setFocusedProvider(.codex, animated: false)
lens.layoutSubtreeIfNeeded()
expect(lens.codexCell.frame.width == 300, "Touch Lens focuses Codex at 300pt")
expect(lens.kimiCell.frame.width == 150 && lens.magpieCell.frame.width == 150,
       "Touch Lens compresses the other providers to 150pt")
expect(lens.codexCell.frame.maxX == lens.kimiCell.frame.minX &&
       lens.kimiCell.frame.maxX == lens.magpieCell.frame.minX,
       "Touch Lens leaves no gaps between focus lanes")
lens.setFocusedProvider(.kimi, animated: false)
lens.layoutSubtreeIfNeeded()
expect(lens.codexCell.frame.width == 150 && lens.kimiCell.frame.width == 300 &&
       lens.magpieCell.frame.width == 150,
       "Touch Lens can focus the middle provider")
lens.setFocusedProvider(.magpie, animated: false)
lens.layoutSubtreeIfNeeded()
expect(lens.codexCell.frame.width == 150 && lens.kimiCell.frame.width == 150 &&
       lens.magpieCell.frame.width == 300,
       "Touch Lens can focus the final provider")

let pinned = TouchBarTrioView(style: .touchLens)
pinned.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                      height: TouchBarTrioView.viewHeight)
pinned.layoutSubtreeIfNeeded()
pinned.setPinnedProvider(.codex, animated: false)
pinned.layoutSubtreeIfNeeded()
expect(pinned.pinnedProvider == .codex, "A provider tap pins the selected lane")
expect(pinned.codexCell.frame.width == 300,
       "The pinned lane stays expanded after the tap completes")
pinned.kimiCell.onFocusChange?(true)
pinned.layoutSubtreeIfNeeded()
expect(pinned.kimiCell.frame.width == 300,
       "Press-and-hold temporarily previews another provider")
pinned.kimiCell.onFocusChange?(false)
pinned.layoutSubtreeIfNeeded()
expect(pinned.pinnedProvider == .codex && pinned.codexCell.frame.width == 300,
       "Releasing a temporary preview restores the pinned provider")

let toggle = TouchBarTrioView(style: .touchLens)
toggle.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                      height: TouchBarTrioView.viewHeight)
toggle.layoutSubtreeIfNeeded()
var codexActions = 0
toggle.onCodexTap = { codexActions += 1 }
expect(toggle.codexCell.accessibilityPerformPress(),
       "First Codex tap performs the desktop action")
expect(toggle.pinnedProvider == .codex && toggle.focusedProvider == .codex,
       "First Codex tap focuses and pins the lane")
expect(codexActions == 1, "First Codex tap launches Codex exactly once")
expect(toggle.codexCell.accessibilityPerformPress(),
       "Second Codex tap performs the collapse action")
toggle.layoutSubtreeIfNeeded()
expect(toggle.pinnedProvider == nil && toggle.focusedProvider == nil,
       "Second Codex tap unpins the provider and returns to the equal-lane target")
expect(codexActions == 1,
       "Collapse tap does not reopen the desktop app")

let markPath = ProcessInfo.processInfo.environment["QS_RESOURCE_DIR"]! + "/kimi-logo-mark.png"
expect(FileManager.default.fileExists(atPath: markPath),
       "Kimi uses the transparent K-and-dot mark without its circular tile")

let reference = Date()
expect(["1h 23m", "1时23分"].contains(TouchBarProviderCell.resetText(reference.addingTimeInterval(4_980), now: reference).0),
       "5h reset uses the real future reset timestamp")
expect(["3d 2h", "3天2时"].contains(TouchBarProviderCell.resetText(reference.addingTimeInterval(266_400), now: reference).0),
       "7d reset keeps both day and hour")
expect(["resetting", "重置中"].contains(TouchBarProviderCell.resetText(reference.addingTimeInterval(-1), now: reference).0),
       "expired reset reports resetting rather than a negative countdown")
expect(TouchBarProviderCell.compactResetText(reference.addingTimeInterval(7 * 86_400 + 23 * 3_600),
                                             now: reference).0 == "7d23h",
       "compact Touch Bar reset keeps the worst-case week duration short")
expect(TouchBarProviderCell.compactResetText(reference.addingTimeInterval(1 * 3_600 + 22 * 60),
                                             now: reference).0 == "1h22m",
       "compact Touch Bar reset preserves hours and minutes")
check.codexCell.data = providerData(five: 72, week: 67,
    fiveReset: reference.addingTimeInterval(4_980),
    weekReset: reference.addingTimeInterval(266_400))
let voiceOver = check.codexCell.accessibilityValue() as? String ?? ""
expect((voiceOver.contains("1h") || voiceOver.contains("1时")) && voiceOver.contains(L("resets in", "后重置")),
       "VoiceOver announces the 5h reset countdown")
expect(voiceOver.contains("3d") || voiceOver.contains("3天"),
       "VoiceOver announces the 7d reset countdown")

check.codexCell.data = providerData(five: nil, week: 2.4, stale: true)
check.kimiCell.data = providerData(five: 100, week: nil, unavailable: false)
check.magpieCell.data = providerData(token: nil, today: nil, unavailable: true)
let edge = render(check)
try! edge.representation(using: .png, properties: [:])!.write(
    to: folder.appendingPathComponent("edge-states.png")
)

let extremeCheck = TouchBarTrioView(style: .focusComplication)
extremeCheck.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                            height: TouchBarTrioView.viewHeight)
extremeCheck.layoutSubtreeIfNeeded()
extremeCheck.codexCell.data = providerData(
    five: 99.9, week: 99.9,
    fiveReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600),
    weekReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600))
extremeCheck.kimiCell.data = providerData(
    five: 99.9, week: 99.9,
    fiveReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600),
    weekReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600))
extremeCheck.magpieCell.data = providerData(token: 99.9, today: 999_999_999)
let extreme = render(extremeCheck)
try! extreme.representation(using: .png, properties: [:])!.write(
    to: folder.appendingPathComponent("extreme-values.png")
)

// Dot Matrix shares the same edge and extreme fixtures so the production
// theme is reviewed under failure and worst-case data, not only happy path.
let dotEdge = TouchBarTrioView(style: .dotMatrix)
dotEdge.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                       height: TouchBarTrioView.viewHeight)
dotEdge.layoutSubtreeIfNeeded()
dotEdge.codexCell.data = providerData(five: nil, week: 2.4, stale: true)
dotEdge.kimiCell.data = providerData(five: 100, week: nil, unavailable: true)
dotEdge.magpieCell.data = providerData(token: nil, today: nil, unavailable: true)
try! render(dotEdge).representation(using: .png, properties: [:])!.write(
    to: folder.appendingPathComponent("dot-matrix-edge.png")
)
let dotExtreme = TouchBarTrioView(style: .dotMatrix)
dotExtreme.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                          height: TouchBarTrioView.viewHeight)
dotExtreme.layoutSubtreeIfNeeded()
dotExtreme.codexCell.data = providerData(
    five: 99.9, week: 99.9,
    fiveReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600),
    weekReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600))
dotExtreme.kimiCell.data = providerData(
    five: 99.9, week: 99.9,
    fiveReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600),
    weekReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600))
dotExtreme.magpieCell.data = providerData(token: 99.9, today: 999_999_999)
try! render(dotExtreme).representation(using: .png, properties: [:])!.write(
    to: folder.appendingPathComponent("dot-matrix-extreme.png")
)

// The three surviving 5H directions are checked across realistic quota and
// failure states, not only the happy-path sample above.
let finalistStyles: [TouchBarTrioStyle] = [.focusSidecar, .twinInset, .centerpiece]
let stateNames = ["72 / 67", "5H constrained", "99.9% extreme", "stale / unavailable"]
var finalistRows: [(String, NSBitmapImageRep)] = []

for style in finalistStyles {
    for stateIndex in 0..<stateNames.count {
        let view = TouchBarTrioView(style: style)
        view.frame = NSRect(x: 0, y: 0, width: TouchBarTrioView.viewWidth,
                            height: TouchBarTrioView.viewHeight)
        view.layoutSubtreeIfNeeded()
        switch stateIndex {
        case 0:
            fill(view)
        case 1:
            view.codexCell.data = providerData(
                five: 4, week: 88,
                fiveReset: Date().addingTimeInterval(1_680),
                weekReset: Date().addingTimeInterval(5 * 86_400 + 6 * 3_600))
            view.kimiCell.data = providerData(
                five: 17, week: 74,
                fiveReset: Date().addingTimeInterval(4_200),
                weekReset: Date().addingTimeInterval(3 * 86_400 + 8 * 3_600))
            view.magpieCell.data = providerData(token: 35.4, today: 130_000_000)
        case 2:
            view.codexCell.data = providerData(
                five: 99.9, week: 99.9,
                fiveReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600),
                weekReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600))
            view.kimiCell.data = providerData(
                five: 99.9, week: 99.9,
                fiveReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600),
                weekReset: Date().addingTimeInterval(7 * 86_400 + 23 * 3_600))
            view.magpieCell.data = providerData(token: 99.9, today: 999_999_999)
        default:
            view.codexCell.data = providerData(five: nil, week: 2.4, stale: true)
            view.kimiCell.data = providerData(five: 100, week: nil, unavailable: true)
            view.magpieCell.data = providerData(token: nil, today: nil, unavailable: true)
        }
        let suffix = style.rawValue.replacingOccurrences(
            of: "([A-Z])", with: "-$1", options: .regularExpression
        ).trimmingCharacters(in: CharacterSet(charactersIn: "-")).lowercased()
        let image2x = render(view)
        let image1x = render(view, scale: 1)
        try! image2x.representation(using: .png, properties: [:])!.write(
            to: folder.appendingPathComponent("\(suffix)-state-\(stateIndex + 1).png")
        )
        try! image1x.representation(using: .png, properties: [:])!.write(
            to: folder.appendingPathComponent("\(suffix)-state-\(stateIndex + 1)-1x.png")
        )
        finalistRows.append(("\(style.title) · \(stateNames[stateIndex])", image2x))
    }
}

let rowHeight: CGFloat = 53
let pad: CGFloat = 14
let sheetSize = NSSize(width: TouchBarTrioView.viewWidth + pad * 2,
                       height: pad * 2 + rowHeight * CGFloat(rendered.count + 2))
let sheet = blank(sheetSize)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheet)
NSColor(calibratedWhite: 0.075, alpha: 1).setFill()
NSRect(origin: .zero, size: sheetSize).fill()

let rows = rendered + [(TouchBarTrioStyle.metricStack, edge),
                       (TouchBarTrioStyle.focusComplication, extreme)]
for (index, item) in rows.enumerated() {
    let y = pad + CGFloat(rows.count - index - 1) * rowHeight
    let title = index < rendered.count ? item.0.title
        : (index == rendered.count ? "Edge states" : "Extreme values")
    (title as NSString).draw(
        at: NSPoint(x: pad, y: y + 36),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .medium),
            .foregroundColor: NSColor(white: 0.64, alpha: 1),
        ]
    )
    image(item.1).draw(
        in: NSRect(x: pad, y: y + 3, width: TouchBarTrioView.viewWidth,
                   height: TouchBarTrioView.viewHeight),
        from: .zero, operation: .sourceOver, fraction: 1,
        respectFlipped: true, hints: nil
    )
}
NSGraphicsContext.restoreGraphicsState()
try! sheet.representation(using: .png, properties: [:])!.write(
    to: folder.appendingPathComponent("trio-sheet.png")
)

let finalistSheetHeight = pad * 2 + rowHeight * CGFloat(finalistRows.count)
let finalistSheetSize = NSSize(width: TouchBarTrioView.viewWidth + pad * 2,
                               height: finalistSheetHeight)
let finalistSheet = blank(finalistSheetSize)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: finalistSheet)
NSColor(calibratedWhite: 0.075, alpha: 1).setFill()
NSRect(origin: .zero, size: finalistSheetSize).fill()
for (index, row) in finalistRows.enumerated() {
    let y = pad + CGFloat(finalistRows.count - index - 1) * rowHeight
    (row.0 as NSString).draw(
        at: NSPoint(x: pad, y: y + 36),
        withAttributes: [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .medium),
            .foregroundColor: NSColor(white: 0.64, alpha: 1),
        ]
    )
    image(row.1).draw(
        in: NSRect(x: pad, y: y + 3, width: TouchBarTrioView.viewWidth,
                   height: TouchBarTrioView.viewHeight),
        from: .zero, operation: .sourceOver, fraction: 1,
        respectFlipped: true, hints: nil
    )
}
NSGraphicsContext.restoreGraphicsState()
try! finalistSheet.representation(using: .png, properties: [:])!.write(
    to: folder.appendingPathComponent("five-hour-finalists-sheet.png")
)
print("PASS: \(checks) trio layout, hit testing and accessibility checks")
print("rendered \(rendered.count) production styles + edge states")
'''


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

    with tempfile.TemporaryDirectory(prefix="quotastrip-trio-check-") as folder:
        work = pathlib.Path(folder)
        (work / "QuotaStripBody.swift").write_text(body, encoding="utf-8")
        (work / "QwenTouchBarView.swift").write_text(qwen, encoding="utf-8")
        (work / "main.swift").write_text(MAIN, encoding="utf-8")
        skip = {"main.swift", "QwenTouchBarView.swift"}
        extras = sorted(path for path in SOURCES.glob("*.swift") if path.name not in skip)
        files = [work / "QuotaStripBody.swift", work / "QwenTouchBarView.swift"] + extras
        binary = work / "trio-check"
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

        run_result = subprocess.run(
            [str(binary), str(OUTPUT)],
            env={
                "QS_RESOURCE_DIR": str(ROOT / "Resources"),
                "PATH": "/usr/bin:/bin",
            },
            capture_output=True,
            text=True,
            timeout=120,
        )
        sys.stdout.write(run_result.stdout)
        sys.stderr.write(run_result.stderr)
        return run_result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
