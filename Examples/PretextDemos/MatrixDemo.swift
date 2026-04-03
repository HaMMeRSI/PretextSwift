import SwiftUI
import PretextSwift

// MARK: - Configuration

private let rainFontSize: Double = 15
private let cellHeight: Double = 20

private let rainPTFont  = PretextSwift.Font(family: "Menlo", size: rainFontSize)
private let termPTFont  = PretextSwift.Font(family: "Menlo", size: 14)
private let termLineHeight: Double = 20

private let rainSwiftUIFont = SwiftUI.Font.custom("Menlo", size: rainFontSize)
private let termSwiftUIFont = SwiftUI.Font.custom("Menlo", size: 14)

/// Column width measured by PretextSwift — pixel-accurate glyph metrics.
private let columnWidth: Double = {
    let m = CoreTextMeasurer()
    let p = prepareWithSegments("W", font: rainPTFont, measurer: m)
    return ceil(measureNaturalWidth(p)) + 3
}()

// MARK: - Character Pool

private let rainPool: [Character] = Array(
    "アイウエオカキクケコサシスセソタチツテト" +
    "ナニヌネノハヒフヘホマミムメモヤユヨラリ" +
    "ルレロワヲンガギグゲゴザジズゼゾダヂヅデド" +
    "バビブベボパピプペポ" +
    "0123456789" +
    "ABCDEFGHIJKLMNOPQRSTUVWXYZ" +
    "<>|/\\{}[]+=*:;"
)

private let charStrings: [Character: String] = {
    Dictionary(uniqueKeysWithValues: rainPool.map { ($0, String($0)) })
}()

private func randomChar() -> Character { rainPool.randomElement()! }

// MARK: - Brightness Quantization

private let brightnessLevels = 16
private let headColorLevel = brightnessLevels

private func quantize(_ b: Double) -> Int {
    min(brightnessLevels - 1, Int(b * Double(brightnessLevels)))
}

private let levelColors: [Color] = (0..<brightnessLevels).map { level in
    let b = Double(level + 1) / Double(brightnessLevels)
    return Color(red: 0, green: b * 0.88, blue: b * 0.24)
}

private let headColor = Color(red: 0.80, green: 1.0, blue: 0.80)

// MARK: - Decode Texts

private let decodeTexts: [String] = [
    "MEASURE ONCE. LAYOUT EVERYWHERE.",
    "THERE IS NO GEOMETRYREADER.",
    "PREPARED TEXT = CACHED WIDTHS",
    "10K MESSAGES. 0 RE-MEASUREMENTS.",
    "THE MATRIX HAS YOUR GLYPHS",
    "WAKE UP NEO. YOUR LAYOUT IS BROKEN.",
    "CJK \u{6F22}\u{5B57} ARABIC \u{0639}\u{0631}\u{0628}\u{064A} ALL MEASURED.",
    "FOLLOW THE PRETEXT",
]

// MARK: - Rain Column

private struct RainColumn {
    var x: Double
    var chars: [Character]
    var head: Int
    var speed: Double
    var trail: Int
    var rows: Int
    var acc: Double
    var live: Bool
    var wait: Int

    static func make(x: Double, rows: Int) -> RainColumn {
        RainColumn(
            x: x,
            chars: (0..<rows).map { _ in randomChar() },
            head: -Int.random(in: 0...rows),
            speed: Double.random(in: 0.3...1.2),
            trail: Int.random(in: 8...25),
            rows: rows,
            acc: 0, live: true, wait: 0
        )
    }

    mutating func tick() {
        guard live else {
            wait -= 1
            if wait <= 0 { reset() }
            return
        }
        acc += speed
        let steps = Int(acc)
        acc -= Double(steps)
        for s in 0..<steps {
            let r = head + s + 1
            if r >= 0 && r < rows { chars[r] = randomChar() }
        }
        head += steps

        if Bool.random() {
            let lo = max(0, head - trail)
            let hi = min(head, rows)
            if lo < hi { chars[Int.random(in: lo..<hi)] = randomChar() }
        }

        if head > rows + trail { live = false; wait = Int.random(in: 10...80) }
    }

    mutating func reset() {
        live = true
        head = -Int.random(in: 0...8)
        acc = 0
        speed = Double.random(in: 0.3...1.2)
        trail = Int.random(in: 8...25)
    }

    func brightness(atRow row: Int) -> Double {
        let d = head - row
        guard d >= 0 else { return 0 }
        if d == 0 { return 1.0 }
        return max(0, 1.0 - Double(d) / Double(trail))
    }

    var visibleCount: Int {
        let lo = max(0, head - trail + 1)
        let hi = min(rows, max(0, head + 1))
        return max(0, hi - lo)
    }
}

// MARK: - Decode Message Models

private struct DecodeChar {
    let target: Character
    var current: Character
    var locked: Bool
    var lockAt: Int
    let gx: Int
    let gy: Int
}

private enum DecodePhase { case scramble, lock, hold, fade }

private struct DecodeMessage {
    var chars: [DecodeChar]
    var age: Int = 0
    var fade: Double = 1
    var phase: DecodePhase = .scramble
}

// MARK: - Terminal Line

private struct TerminalLine: Identifiable {
    let id: Int
    let text: String
    var shown: Int = 0
    var done: Bool { shown >= text.count }
}

// MARK: - Rain State

@MainActor
private final class RainState: ObservableObject {

    var cols: [RainColumn] = []
    var decode: DecodeMessage?
    var decodePositions = Set<Int>()
    var frameTick: Int = 0
    var lastSize: CGSize = .zero

    @Published var terminalLines: [TerminalLine] = []
    @Published var activeCols: Int = 0
    @Published var visibleGlyphs: Int = 0

    private let measurer = CoreTextMeasurer()
    private var nextLineID = 0
    private var decodeIndex = 0
    private var decodeDelay = 90

    // MARK: Rain Simulation (called from Canvas)

    func advanceRain(size: CGSize) {
        if abs(size.width - lastSize.width) > 1 || abs(size.height - lastSize.height) > 1 {
            reconfig(size)
        }
        frameTick += 1
        for i in cols.indices { cols[i].tick() }
        advanceDecode()
    }

    // MARK: UI Tick (called from Timer)

    func advanceUI() {
        for i in terminalLines.indices {
            if !terminalLines[i].done { terminalLines[i].shown += 1; return }
        }
        activeCols = cols.lazy.filter(\.live).count
        visibleGlyphs = cols.reduce(0) { $0 + $1.visibleCount }
    }

    // MARK: Submit Text

    func submit(_ text: String) {
        let prepared = prepareWithSegments(text, font: termPTFont, measurer: measurer)
        let maxWidth = min(380.0, max(200, lastSize.width * 0.55))
        let result = layoutWithLines(prepared, maxWidth: maxWidth, lineHeight: termLineHeight)

        for line in result.lines {
            terminalLines.append(TerminalLine(id: nextLineID, text: line.text))
            nextLineID += 1
        }
        if terminalLines.count > 16 {
            terminalLines.removeFirst(terminalLines.count - 16)
        }

        spawnDecode(text: text.uppercased())
    }

    // MARK: - Internal

    private func reconfig(_ size: CGSize) {
        lastSize = size
        let numCols = max(1, Int(size.width / columnWidth))
        let numRows = max(1, Int(size.height / cellHeight) + 2)

        while cols.count < numCols {
            cols.append(.make(x: Double(cols.count) * columnWidth, rows: numRows))
        }
        if cols.count > numCols { cols.removeLast(cols.count - numCols) }

        for i in cols.indices {
            cols[i].x = Double(i) * columnWidth
            if cols[i].rows != numRows {
                let old = cols[i].chars
                cols[i].rows = numRows
                cols[i].chars = (0..<numRows).map { $0 < old.count ? old[$0] : randomChar() }
            }
        }
    }

    // MARK: Decode

    private func advanceDecode() {
        guard var msg = decode else {
            decodeDelay -= 1
            if decodeDelay <= 0 {
                spawnDecode(text: decodeTexts[decodeIndex % decodeTexts.count])
                decodeIndex += 1
            }
            return
        }
        msg.age += 1

        switch msg.phase {
        case .scramble:
            for i in msg.chars.indices { msg.chars[i].current = randomChar() }
            if msg.age > 25 { msg.phase = .lock; msg.age = 0 }

        case .lock:
            for i in msg.chars.indices where !msg.chars[i].locked {
                if msg.age >= msg.chars[i].lockAt {
                    msg.chars[i].locked = true
                    msg.chars[i].current = msg.chars[i].target
                } else {
                    msg.chars[i].current = randomChar()
                }
            }
            if msg.chars.allSatisfy(\.locked) { msg.phase = .hold; msg.age = 0 }

        case .hold:
            if msg.age > 120 { msg.phase = .fade; msg.age = 0 }

        case .fade:
            msg.fade = max(0, 1.0 - Double(msg.age) / 30.0)
            if msg.fade <= 0 {
                decode = nil
                decodePositions.removeAll(keepingCapacity: true)
                return
            }
        }

        decode = msg
    }

    private func spawnDecode(text: String) {
        decodeDelay = 200

        let gridCols = max(1, Int(lastSize.width / columnWidth))
        let textWidth = Double(max(10, gridCols - 6)) * columnWidth

        let prepared = prepareWithSegments(text, font: rainPTFont, measurer: measurer)
        let result = layoutWithLines(prepared, maxWidth: textWidth, lineHeight: cellHeight)

        let gridRows = max(1, Int(lastSize.height / cellHeight))
        let startRow = max(2, (gridRows - result.lines.count) / 3)

        var chars: [DecodeChar] = []
        for (lineIdx, line) in result.lines.enumerated() {
            let lineChars = Array(line.text)
            let startCol = max(0, (gridCols - lineChars.count) / 2)
            for (charIdx, ch) in lineChars.enumerated() where !ch.isWhitespace {
                chars.append(DecodeChar(
                    target: ch, current: randomChar(), locked: false,
                    lockAt: Int.random(in: 5...40),
                    gx: startCol + charIdx, gy: startRow + lineIdx
                ))
            }
        }

        decode = DecodeMessage(chars: chars)
        decodePositions = Set(chars.map { $0.gx << 16 | $0.gy })
    }
}

// MARK: - MatrixDemo View

struct MatrixDemo: View {

    @StateObject private var rain = RainState()
    @State private var input = ""
    @State private var cursorOn = true
    @FocusState private var focused: Bool

    private let uiTick = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()
    private let blink  = Timer.publish(every: 0.53, on: .main, in: .common).autoconnect()

    private var trimmedInput: String {
        input.trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        ZStack {
            canvas
            VStack(spacing: 0) {
                header.padding(.bottom, 4)
                Spacer()
                terminal.padding(.bottom, 8)
                inputBar
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        #if os(iOS)
        .preferredColorScheme(.dark)
        #endif
        .onReceive(uiTick) { _ in rain.advanceUI() }
        .onReceive(blink)  { _ in cursorOn.toggle() }
        .onAppear { focused = true }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("DEMO")
                .font(.system(size: 11, design: .monospaced).weight(.bold))
                .tracking(2)
                .foregroundColor(Color(red: 0, green: 0.65, blue: 0.2))

            Text("Code Rain")
                .font(.system(size: 26, weight: .bold, design: .monospaced))
                .foregroundColor(Color(red: 0.55, green: 1.0, blue: 0.55))

            Text("Every column width measured by PretextSwift. Type below to inject messages into the rain.")
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(Color(red: 0, green: 0.45, blue: 0.14))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 460, alignment: .leading)

            HStack(spacing: 8) {
                matrixStat("COLS", "\(rain.activeCols)")
                matrixStat("GLYPHS", "\(rain.visibleGlyphs)")
                matrixStat("COL\u{00A0}W", String(format: "%.1fpx", columnWidth))
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func matrixStat(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, design: .monospaced).weight(.semibold))
                .foregroundColor(Color(red: 0, green: 0.35, blue: 0.1))
            Text(value)
                .font(.system(size: 11, design: .monospaced).weight(.bold))
                .foregroundColor(Color(red: 0, green: 0.85, blue: 0.25))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.white.opacity(0.04))
                .overlay(RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.green.opacity(0.12), lineWidth: 1))
        )
    }

    // MARK: Canvas

    private var canvas: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { _ in
            Canvas { ctx, size in
                rain.advanceRain(size: size)
                drawRain(ctx: &ctx, size: size)
            }
            .ignoresSafeArea()
        }
    }

    // MARK: Drawing

    private func drawRain(ctx: inout GraphicsContext, size: CGSize) {
        var resolveCache = Dictionary<UInt32, GraphicsContext.ResolvedText>(minimumCapacity: 512)

        for (colIdx, col) in rain.cols.enumerated() {
            for row in 0..<col.rows {
                if rain.decodePositions.contains(colIdx << 16 | row) { continue }
                let b = col.brightness(atRow: row)
                guard b > 0.02 else { continue }

                let isHead = col.live && row == col.head
                let level = isHead ? headColorLevel : quantize(b)
                let scalar = col.chars[row].unicodeScalars.first?.value ?? 0
                let key = scalar << 5 | UInt32(level)

                if resolveCache[key] == nil {
                    let color = isHead ? headColor : levelColors[level]
                    let str = charStrings[col.chars[row]] ?? String(col.chars[row])
                    resolveCache[key] = ctx.resolve(
                        Text(str).font(rainSwiftUIFont).foregroundColor(color)
                    )
                }
                ctx.draw(resolveCache[key]!,
                         at: CGPoint(x: col.x + 1, y: Double(row) * cellHeight),
                         anchor: .topLeading)
            }
        }

        if let msg = rain.decode {
            // Soft glow behind decoded text
            if msg.phase == .hold || msg.phase == .lock || msg.phase == .fade {
                var minGx = Int.max, maxGx = Int.min
                var minGy = Int.max, maxGy = Int.min
                for ch in msg.chars {
                    minGx = min(minGx, ch.gx); maxGx = max(maxGx, ch.gx)
                    minGy = min(minGy, ch.gy); maxGy = max(maxGy, ch.gy)
                }
                if minGx <= maxGx {
                    ctx.drawLayer { glow in
                        glow.addFilter(.blur(radius: 18))
                        glow.fill(
                            Path(roundedRect: CGRect(
                                x: Double(minGx) * columnWidth - 10,
                                y: Double(minGy) * cellHeight - 6,
                                width: Double(maxGx - minGx + 1) * columnWidth + 20,
                                height: Double(maxGy - minGy + 1) * cellHeight + 12
                            ), cornerRadius: 4),
                            with: .color(Color.green.opacity(0.10 * msg.fade))
                        )
                    }
                }
            }

            if msg.phase == .lock {
                for ch in msg.chars where ch.locked {
                    let flashAge = msg.age - ch.lockAt
                    if flashAge >= 0, flashAge < 4 {
                        let alpha = 1.0 - Double(flashAge) / 4.0
                        ctx.fill(
                            Path(CGRect(
                                x: Double(ch.gx) * columnWidth,
                                y: Double(ch.gy) * cellHeight,
                                width: columnWidth, height: cellHeight
                            )),
                            with: .color(Color.green.opacity(0.25 * alpha))
                        )
                    }
                }
            }

            for ch in msg.chars {
                let x = Double(ch.gx) * columnWidth + 1
                let y = Double(ch.gy) * cellHeight
                let color: Color = ch.locked
                    ? Color(red: 0.88, green: 1.0, blue: 0.88).opacity(msg.fade)
                    : Color(red: 0, green: 1.0, blue: 0.3).opacity(msg.fade * 0.85)
                let resolved = ctx.resolve(
                    Text(String(ch.current)).font(rainSwiftUIFont).foregroundColor(color)
                )
                ctx.draw(resolved, at: CGPoint(x: x, y: y), anchor: .topLeading)
            }
        }

        // Vignette
        ctx.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .clear, location: 0.35),
                    .init(color: .black.opacity(0.45), location: 0.78),
                    .init(color: .black.opacity(0.85), location: 1.0),
                ]),
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.42),
                startRadius: 0,
                endRadius: max(size.width, size.height) * 0.72
            )
        )

        // CRT scanlines
        var scanPath = Path()
        for y in stride(from: 0.0, to: size.height, by: 4.0) {
            scanPath.addRect(CGRect(x: 0, y: y, width: size.width, height: 1))
        }
        ctx.fill(scanPath, with: .color(.black.opacity(0.06)))
    }

    // MARK: Terminal Overlay

    private var terminal: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Circle().fill(Color.red.opacity(0.5)).frame(width: 8, height: 8)
                Circle().fill(Color.yellow.opacity(0.5)).frame(width: 8, height: 8)
                Circle().fill(Color.green.opacity(0.5)).frame(width: 8, height: 8)
                Spacer()
                Text("pretext-terminal")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(Color.green.opacity(0.3))
                Spacer()
                Color.clear.frame(width: 26, height: 1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(red: 0.06, green: 0.06, blue: 0.06))

            VStack(alignment: .leading, spacing: 0) {
                if rain.terminalLines.isEmpty {
                    HStack(spacing: 0) {
                        Text("> awaiting input")
                            .font(termSwiftUIFont)
                            .foregroundColor(Color.green.opacity(0.22))
                        cursorView
                    }
                    .frame(height: termLineHeight)
                } else {
                    ForEach(rain.terminalLines.suffix(6)) { line in
                        termLineView(line)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 440)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.82))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.green.opacity(0.14), lineWidth: 1)
                )
        )
        .shadow(color: Color.green.opacity(0.07), radius: 18)
    }

    private func termLineView(_ line: TerminalLine) -> some View {
        HStack(spacing: 0) {
            Text("> ")
                .font(termSwiftUIFont)
                .foregroundColor(Color.green.opacity(0.3))
            Text(String(line.text.prefix(line.shown)))
                .font(termSwiftUIFont)
                .foregroundColor(Color(red: 0, green: 0.85, blue: 0.25))
            if !line.done { cursorView }
            Spacer(minLength: 0)
        }
        .frame(height: termLineHeight, alignment: .leading)
    }

    private var cursorView: some View {
        Rectangle()
            .fill(Color.green.opacity(cursorOn ? 0.7 : 0))
            .frame(width: 8, height: 15)
    }

    // MARK: Input Bar

    private var inputBar: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.white.opacity(0.04))
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.green.opacity(0.14), lineWidth: 1)

                HStack(spacing: 4) {
                    Text(">")
                        .font(termSwiftUIFont)
                        .foregroundColor(Color.green.opacity(0.28))
                    TextField("", text: $input)
                        .textFieldStyle(.plain)
                        .font(termSwiftUIFont)
                        .foregroundColor(Color(red: 0, green: 0.9, blue: 0.3))
                        .focused($focused)
                        .onSubmit { send() }
                }
                .padding(.horizontal, 10)
            }
            .frame(height: 34)

            Button(action: send) {
                Text("INJECT")
                    .font(.system(size: 11, design: .monospaced).weight(.bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(trimmedInput.isEmpty
                                  ? Color.green.opacity(0.22)
                                  : Color.green.opacity(0.72))
                    )
            }
            .buttonStyle(.plain)
            .disabled(trimmedInput.isEmpty)
        }
    }

    private func send() {
        guard !trimmedInput.isEmpty else { return }
        rain.submit(trimmedInput)
        input = ""
        focused = true
    }
}
