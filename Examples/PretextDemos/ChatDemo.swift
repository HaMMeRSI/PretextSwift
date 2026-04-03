import SwiftUI
import PretextSwift

// MARK: - Model

private enum ChatSender: Equatable { case me, them }

private struct ChatMessage: Identifiable, Equatable {
    let id: Int
    let text: String
    let sender: ChatSender
}

private enum ChatMutation {
    case reloadAll
    case append(range: Range<Int>)
    case update(index: Int)
}

private let chatPTFont = PretextSwift.Font(family: "HelveticaNeue", size: 15)
private let chatLineHeight: Double = 22
private let bubblePadH: Double = 24
private let bubblePadV: Double = 16
private let bubbleSpacing: Double = 6
private let bubbleMaxWidthFraction: Double = 0.72
private let mockReplyTexts: [String] = [
    "This reply is mocked, but it is streaming into a single remote bubble so you can watch the layout update live.",
    "Yep. The remote turn is appended once, then its prepared text is rebuilt as new chunks arrive.",
    "If you stay pinned to the bottom, the chat follows the stream. If you scroll up, it leaves your read position alone.",
    "The nice part is that the same wrapping path keeps working while the message is still growing.",
    "Here is an intentionally oversized streamed reply meant to push the virtualization math harder than a normal chat bubble would. It keeps going long after the point where a realistic person would probably hit send, because the goal here is not realism but pressure on the layout cache, pressure on the prefix-height bookkeeping, pressure on the scroll pinning logic, and pressure on the visible-range calculation while the message is still expanding in place. If any part of the demo is still brittle, this kind of response should make it obvious very quickly.",
    "And here is another long one, mostly to exercise a different wrapping shape. Imagine a remote user dumping a full design review into the thread in one continuous answer: they mention that the viewport should remain stable while reading history, that the scrollbar thumb should continue to reflect the total content height as the message grows, that the bubble should keep reflowing cleanly when the window width changes mid-stream, that the final height should match the rendered lines once the stream completes, and that no intermediate update should ever let the virtualized list read past the end of its caches. This is excessive on purpose, but that is exactly what makes it useful for a demo like this."
]

// MARK: - Pre-seeded conversation

private let seedTexts: [String] = [
    "Hey, have you seen the new layout engine?",
    "Yeah! The text measurement is surprisingly accurate. CoreText under the hood, right?",
    "Exactly. It handles CJK, Arabic, soft hyphens \u{2014} the whole Unicode mess.",
    "Nice. Does it do inline flow too? Like chips and mixed fonts?",
    "Yep, there\u{2019}s a full inline-flow API. Atomic items that never break, gap calculations, the works.",
    "That\u{2019}s wild. I spent weeks on something similar and it was nowhere near as clean.",
    "The trick is splitting analysis from measurement from layout. Each phase is pure and cacheable.",
    "Makes sense. So you measure once and re-layout on width changes without re-measuring?",
    "Exactly. The prepared handle holds the widths. Layout just walks the cached measurements.",
    "What about virtualization? If you have thousands of messages\u{2026}",
    "That\u{2019}s what this demo is for \u{1F604} Only the visible messages get rendered.",
    "Oh, so you pre-compute all the heights and then just offset?",
    "Right. Each message height = lines \u{00D7} lineHeight + padding. The scroll container is sized to total height, but only a window of views exists.",
    "Smart. What about auto-scroll? Chat apps always mess that up.",
    "If you\u{2019}re pinned to the bottom, new messages scroll you down. If you\u{2019}ve scrolled up to read history, it freezes.",
    "And when you scroll back down to the bottom it re-pins?",
    "Exactly. There\u{2019}s a small threshold so it doesn\u{2019}t fight you.",
    "Does it handle resize? Like if you drag the window wider?",
    "Yeah, all heights get recalculated and the scroll offset adjusts proportionally. Your read position stays stable.",
    "This is solid. Ship it \u{1F680}",
]

// MARK: - Chat State

@MainActor
private final class ChatState: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published private(set) var isStreamingReply = false
    @Published private(set) var latestMutation: ChatMutation?

    private(set) var nextId: Int = 0
    private let measurer = CoreTextMeasurer()
    private var nextMockReplyIndex: Int = 0
    private var streamingReplyID: Int?
    private var streamingReplyTask: Task<Void, Never>?

    var prepared: [Int: PreparedTextWithSegments] = [:]

    init() {
        resetConversation()
    }

    func resetConversation() {
        resetState()
        replaceMessages(with: makeSeedConversation())
    }

    func loadStressConversation(messageCount: Int) {
        guard messageCount > 0 else { return }
        resetState()
        replaceMessages(with: makeStressBatch(count: messageCount, startIndex: 0))
    }

    func appendStressMessages(_ count: Int) {
        guard count > 0 else { return }
        cancelStreamingReply()
        let startIndex = messages.count
        messages.append(contentsOf: makeStressBatch(count: count, startIndex: startIndex))
        latestMutation = .append(range: startIndex..<messages.count)
    }

    func send(_ text: String) {
        append(text, sender: .me)
        startMockStreamingReply()
    }

    deinit {
        streamingReplyTask?.cancel()
    }

    @discardableResult
    private func append(_ text: String, sender: ChatSender) -> ChatMessage {
        let msg = makeMessage(text, sender: sender)
        messages.append(msg)
        latestMutation = .append(range: (messages.count - 1)..<messages.count)
        return msg
    }

    private func makeMessage(_ text: String, sender: ChatSender) -> ChatMessage {
        let msg = ChatMessage(id: nextId, text: text, sender: sender)
        prepared[msg.id] = prepareWithSegments(text, font: chatPTFont, measurer: measurer)
        nextId += 1
        return msg
    }

    private func makeSeedConversation() -> [ChatMessage] {
        seedTexts.enumerated().map { index, text in
            makeMessage(text, sender: index.isMultiple(of: 2) ? .me : .them)
        }
    }

    private func replaceMessages(with newMessages: [ChatMessage]) {
        messages = newMessages
        latestMutation = .reloadAll
    }

    private func updateMessage(id: Int, text: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index] = ChatMessage(id: id, text: text, sender: messages[index].sender)
        prepared[id] = prepareWithSegments(text, font: chatPTFont, measurer: measurer)
        latestMutation = .update(index: index)
    }

    private func makeStressBatch(count: Int, startIndex: Int) -> [ChatMessage] {
        var batch: [ChatMessage] = []
        batch.reserveCapacity(count)

        for offset in 0..<count {
            let ordinal = startIndex + offset
            let sender: ChatSender = ordinal % 2 == 0 ? .me : .them
            batch.append(makeMessage(stressMessageText(at: ordinal, sender: sender), sender: sender))
        }

        return batch
    }

    private func stressMessageText(at index: Int, sender: ChatSender) -> String {
        let lead = seedTexts[index % seedTexts.count]
        let followUp = seedTexts[(index * 7 + 3) % seedTexts.count]
        let longReply = mockReplyTexts[index % mockReplyTexts.count]

        switch index % 6 {
        case 0:
            return "Stress row \(index + 1). \(lead)"
        case 1:
            return "Stress row \(index + 1). \(lead) \(followUp)"
        case 2:
            return "Stress row \(index + 1). Unicode sweep: مرحبا بالعالم. 漢字かな交じり文。 \(lead)"
        case 3:
            return "Stress row \(index + 1). \(longReply)"
        case 4:
            return "Stress row \(index + 1). \(lead) \(followUp) \(longReply)"
        default:
            let role = sender == .me ? "local" : "remote"
            return "Stress row \(index + 1), \(role) checkpoint. Visible rows should stay small even when total messages keep climbing. \(lead)"
        }
    }

    private func cancelStreamingReply() {
        streamingReplyTask?.cancel()
        streamingReplyTask = nil
        streamingReplyID = nil
        isStreamingReply = false
    }

    private func resetState() {
        cancelStreamingReply()
        nextId = 0
        nextMockReplyIndex = 0
        prepared.removeAll(keepingCapacity: true)
    }

    private func startMockStreamingReply() {
        cancelStreamingReply()

        let reply = nextMockReply()
        let slices = streamingSlices(for: reply)
        guard let firstSlice = slices.first else { return }

        let msg = append(firstSlice, sender: .them)
        isStreamingReply = true
        streamingReplyID = msg.id

        streamingReplyTask = Task { [weak self] in
            guard let self else { return }
            await self.streamMockReply(slices.dropFirst(), into: msg.id)
            self.finishStreamingReply(messageID: msg.id)
        }
    }

    private func nextMockReply() -> String {
        let reply = mockReplyTexts[nextMockReplyIndex]
        nextMockReplyIndex = (nextMockReplyIndex + 1) % mockReplyTexts.count
        return reply
    }

    private func streamingSlices(for text: String) -> [String] {
        let words = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard !words.isEmpty else { return [] }

        let chunkPattern = [1, 1, 2, 1, 2]
        var slices: [String] = []
        var upperBound = 0
        var patternIndex = 0

        while upperBound < words.count {
            upperBound = min(words.count, upperBound + chunkPattern[patternIndex % chunkPattern.count])
            slices.append(words[..<upperBound].joined(separator: " "))
            patternIndex += 1
        }

        return slices
    }

    private func streamMockReply(_ slices: ArraySlice<String>, into messageID: Int) async {
        for slice in slices {
            try? await Task.sleep(nanoseconds: 55_000_000)
            guard !Task.isCancelled else { return }
            updateMessage(id: messageID, text: slice)
        }
    }

    private func finishStreamingReply(messageID: Int) {
        guard streamingReplyID == messageID else { return }
        cancelStreamingReply()
    }

    func messageHeight(_ msg: ChatMessage, bubbleTextWidth: Double) -> Double {
        guard let p = prepared[msg.id] else { return chatLineHeight + bubblePadV + bubbleSpacing }
        let result = layout(p, maxWidth: bubbleTextWidth, lineHeight: chatLineHeight)
        return result.height + bubblePadV + bubbleSpacing
    }
}

// MARK: - Virtualized Chat View

struct ChatDemo: View {
    private struct ScrollAnchor {
        let messageIndex: Int
        let offsetInMessage: Double
    }

    @StateObject private var chat = ChatState()
    @State private var inputText = ""
    @State private var scrollOffset: Double = 0
    @State private var viewportHeight: Double = 0
    @State private var viewportWidth: Double = 0
    @State private var isPinnedToBottom = true
    @State private var isDragging = false
    @State private var totalContentHeight: Double = 0
    @State private var cachedHeights: [Double] = []
    @State private var cachedPrefixHeights: [Double] = []
    @State private var lastDragY: Double = 0
    @State private var thumbDragStart: Double? = nil
    @FocusState private var isInputFocused: Bool

    private let pinThreshold: Double = 40

    private var renderedMessageCount: Int {
        min(chat.messages.count, cachedHeights.count, cachedPrefixHeights.count)
    }

    private var currentVisibleRange: Range<Int> {
        visibleMessageRange(for: viewportHeight)
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                header.padding(.bottom, 12)
                chatArea
                inputBar
            }
            .padding(.horizontal, 28)
            .padding(.top, 32)
            .padding(.bottom, 16)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
            .onAppear {
                viewportWidth = geo.size.width
                rebuildHeights()
                scrollToBottom()
                isInputFocused = true
            }
            .onChange(of: geo.size.width, perform: handleWidthChange)
            .onReceive(chat.$latestMutation) { mutation in
                guard let mutation else { return }
                applyMutation(mutation)
            }
        }
        .background(Color.pageBg)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("DEMO")
                .font(.system(size: 12, design: .monospaced).weight(.semibold))
                .tracking(1)
                .foregroundColor(.demoAccent)
                .padding(.bottom, 8)

            Text("Virtualized Chat")
                .font(.custom("Georgia", size: 30).weight(.bold))
                .foregroundColor(.ink)

            Text("Only visible messages are rendered. Auto-scrolls when pinned to bottom; freezes when you scroll up to read history.")
                .font(.system(size: 15))
                .foregroundColor(.muted)
                .lineSpacing(4)
                .padding(.top, 10)
                .frame(maxWidth: 500, alignment: .leading)

            statsRow
                .padding(.top, 14)

            stressToolbar
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statsRow: some View {
        HStack(spacing: 8) {
            statChip(label: "Messages", value: "\(chat.messages.count)")
            statChip(label: "Rendered", value: "\(currentVisibleRange.count)")
            statChip(label: "Window", value: currentVisibleWindowLabel)
        }
    }

    private var stressToolbar: some View {
        ViewThatFits(in: .horizontal) {
            stressButtonsRow

            ScrollView(.horizontal, showsIndicators: false) {
                stressButtonsRow
                .padding(.vertical, 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var currentVisibleWindowLabel: String {
        guard !currentVisibleRange.isEmpty else { return "0" }
        return "\(currentVisibleRange.lowerBound + 1)-\(currentVisibleRange.upperBound)"
    }

    private func stressButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, design: .monospaced).weight(.semibold))
                .foregroundColor(.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(Color.panelBg)
                        .overlay(Capsule().stroke(Color.rule, lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }

    private var stressButtonsRow: some View {
        HStack(spacing: 8) {
            stressButton("Reset", action: resetConversation)
            stressButton("Load 2K") { loadStressConversation(2_000) }
            stressButton("Load 10K") { loadStressConversation(10_000) }
            stressButton("+1K") { appendStressMessages(1_000) }
            stressButton("Top", action: scrollToTop)
            stressButton("Middle", action: scrollToMiddle)
            stressButton("Bottom", action: scrollToBottom)
        }
    }

    // MARK: Chat Area

    private var chatArea: some View {
        GeometryReader { chatGeo in
            let vh = chatGeo.size.height
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color.panelBg)
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.rule, lineWidth: 1)

                virtualizedContent(viewportH: vh)
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                scrollbar(viewportH: vh)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .onAppear { viewportHeight = vh }
            .onChange(of: vh) { newVH in
                viewportHeight = newVH
                if isPinnedToBottom {
                    scrollToBottom()
                } else {
                    scrollOffset = clampScrollOffset(scrollOffset, viewportHeight: newVH)
                }
            }
        }
    }

    // MARK: Virtualized Content

    private func virtualizedContent(viewportH: Double) -> some View {
        let btw = bubbleTextWidth
        let visible = visibleMessageRange(for: viewportH)

        return ZStack(alignment: .topLeading) {
            Color.clear.frame(height: max(totalContentHeight, viewportH))

            ForEach(visible, id: \.self) { idx in
                let msg = chat.messages[idx]
                let y = cachedPrefixHeights[idx] - scrollOffset

                chatBubble(msg: msg, maxTextWidth: btw)
                    .frame(height: cachedHeights[idx], alignment: .top)
                    .offset(y: y)
            }
        }
        .frame(height: viewportH, alignment: .topLeading)
        .clipped()
        .contentShape(Rectangle())
        .gesture(dragScrollGesture)
        .onScrollWheelGesture { delta in
            applyScroll(delta: delta)
        }
    }

    // MARK: Scroll Logic

    private var dragScrollGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                let delta = -(value.translation.height - lastDragY)
                lastDragY = value.translation.height
                isDragging = true
                applyScroll(delta: delta)
            }
            .onEnded { _ in
                lastDragY = 0
                isDragging = false
            }
    }

    private func applyScroll(delta: Double) {
        let maxScroll = maxScrollOffset()
        scrollOffset = clampScrollOffset(scrollOffset + delta)

        if delta > 0 {
            isPinnedToBottom = (maxScroll - scrollOffset) < pinThreshold
        } else if delta < 0 {
            isPinnedToBottom = false
        }
    }

    private func scrollToBottom() {
        scrollOffset = maxScrollOffset()
        isPinnedToBottom = true
    }

    private func scrollToTop() {
        scrollOffset = 0
        isPinnedToBottom = false
    }

    private func scrollToMiddle() {
        scrollOffset = maxScrollOffset() / 2
        isPinnedToBottom = false
    }

    // MARK: Visible Range

    private func visibleMessageRange(for viewportH: Double) -> Range<Int> {
        visibleMessageRange(viewportH: viewportH, messageCount: renderedMessageCount)
    }

    private func visibleMessageRange(viewportH: Double, messageCount: Int) -> Range<Int> {
        guard messageCount > 0, viewportH > 0 else { return 0..<0 }
        let top = scrollOffset
        let bottom = scrollOffset + viewportH

        guard let firstVisibleIndex = firstVisibleMessageIndex(for: top, messageCount: messageCount) else {
            return 0..<0
        }

        var last = firstVisibleIndex
        while last < messageCount, cachedPrefixHeights[last] < bottom {
            last += 1
        }

        return max(0, firstVisibleIndex - 2) ..< min(messageCount, last + 2)
    }

    // MARK: Height Cache

    private func firstVisibleMessageIndex(for top: Double, messageCount: Int) -> Int? {
        guard messageCount > 0 else { return nil }

        var lo = 0
        var hi = messageCount - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if cachedPrefixHeights[mid] + cachedHeights[mid] <= top {
                lo = mid + 1
            } else {
                hi = mid
            }
        }

        return lo
    }

    private func currentScrollAnchor() -> ScrollAnchor? {
        let top = clampScrollOffset(scrollOffset)
        guard let messageIndex = firstVisibleMessageIndex(for: top, messageCount: renderedMessageCount) else {
            return nil
        }

        return ScrollAnchor(
            messageIndex: messageIndex,
            offsetInMessage: top - cachedPrefixHeights[messageIndex]
        )
    }

    private func restoreScrollPosition(from anchor: ScrollAnchor) {
        guard anchor.messageIndex < cachedHeights.count, anchor.messageIndex < cachedPrefixHeights.count else {
            scrollOffset = clampScrollOffset(scrollOffset)
            return
        }

        let clampedOffsetInMessage = min(anchor.offsetInMessage, cachedHeights[anchor.messageIndex])
        scrollOffset = clampScrollOffset(cachedPrefixHeights[anchor.messageIndex] + clampedOffsetInMessage)
    }

    private func handleWidthChange(_ newWidth: Double) {
        let scrollAnchor = currentScrollAnchor()
        viewportWidth = newWidth
        rebuildHeights()

        if isPinnedToBottom {
            scrollToBottom()
        } else if let scrollAnchor {
            restoreScrollPosition(from: scrollAnchor)
        } else {
            scrollOffset = clampScrollOffset(scrollOffset)
        }
    }

    private var bubbleTextWidth: Double {
        max(60, (min(780, viewportWidth) - 56) * bubbleMaxWidthFraction - bubblePadH * 2)
    }

    private func rebuildHeights() {
        let btw = bubbleTextWidth
        var heights: [Double] = []
        var prefixes: [Double] = []
        var cumulative: Double = 0
        for msg in chat.messages {
            let h = chat.messageHeight(msg, bubbleTextWidth: btw)
            prefixes.append(cumulative)
            heights.append(h)
            cumulative += h
        }
        cachedHeights = heights
        cachedPrefixHeights = prefixes
        totalContentHeight = cumulative
    }

    private func appendHeights(in range: Range<Int>) {
        guard range.lowerBound == cachedHeights.count, range.upperBound <= chat.messages.count else {
            rebuildHeights()
            return
        }

        for index in range {
            let height = chat.messageHeight(chat.messages[index], bubbleTextWidth: bubbleTextWidth)
            cachedPrefixHeights.append(totalContentHeight)
            cachedHeights.append(height)
            totalContentHeight += height
        }
    }

    private func updateHeight(at index: Int) {
        guard index < chat.messages.count, index < cachedHeights.count, index < cachedPrefixHeights.count else {
            rebuildHeights()
            return
        }

        let newHeight = chat.messageHeight(chat.messages[index], bubbleTextWidth: bubbleTextWidth)
        let delta = newHeight - cachedHeights[index]
        guard abs(delta) > 0.001 else { return }

        cachedHeights[index] = newHeight
        totalContentHeight += delta

        guard index + 1 < cachedPrefixHeights.count else { return }
        for nextIndex in (index + 1)..<cachedPrefixHeights.count {
            cachedPrefixHeights[nextIndex] += delta
        }
    }

    private func applyMutation(_ mutation: ChatMutation) {
        let wasPinned = isPinnedToBottom

        switch mutation {
        case .reloadAll:
            rebuildHeights()
        case let .append(range):
            appendHeights(in: range)
        case let .update(index):
            updateHeight(at: index)
        }

        reconcileScrollPosition(wasPinned: wasPinned)
    }

    private func reconcileScrollPosition(wasPinned: Bool) {
        if wasPinned {
            scrollToBottom()
            return
        }

        scrollOffset = clampScrollOffset(scrollOffset)
    }

    private func maxScrollOffset(viewportHeight overrideHeight: Double? = nil) -> Double {
        max(0, totalContentHeight - (overrideHeight ?? viewportHeight))
    }

    private func clampScrollOffset(_ offset: Double, viewportHeight overrideHeight: Double? = nil) -> Double {
        min(max(0, offset), maxScrollOffset(viewportHeight: overrideHeight))
    }

    // MARK: Scrollbar

    private func scrollbar(viewportH: Double) -> some View {
        let trackH = viewportH - 24
        let contentH = max(1, totalContentHeight)
        let thumbH = max(30, trackH * min(1, viewportH / contentH))
        let scrollRange = max(1, contentH - viewportH)
        let thumbTravel = trackH - thumbH
        let thumbY = scrollRange > 0 ? (scrollOffset / scrollRange) * thumbTravel : 0

        return Group {
            if totalContentHeight > viewportH {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.ink.opacity(isDragging ? 0.25 : 0.12))
                    .frame(width: 6, height: thumbH)
                    .offset(y: 12 + thumbY)
                    .padding(.trailing, 4)
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                if thumbDragStart == nil { thumbDragStart = scrollOffset }
                                let scrollDelta = thumbTravel > 0 ? (value.translation.height / thumbTravel) * scrollRange : 0
                                let newOffset = max(0, min(scrollRange, (thumbDragStart ?? 0) + scrollDelta))
                                scrollOffset = newOffset
                                isPinnedToBottom = (scrollRange - newOffset) < pinThreshold
                                isDragging = true
                            }
                            .onEnded { _ in
                                thumbDragStart = nil
                                isDragging = false
                            }
                    )
            }
        }
    }

    // MARK: Chat Bubble

    private func chatBubble(msg: ChatMessage, maxTextWidth: Double) -> some View {
        let isMe = msg.sender == .me
        let lines = chat.prepared[msg.id].map {
            layoutWithLines($0, maxWidth: maxTextWidth, lineHeight: chatLineHeight).lines
        } ?? []

        return HStack {
            if isMe { Spacer(minLength: 0) }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines.indices, id: \.self) { i in
                    Text(lines[i].text)
                        .font(.custom("HelveticaNeue", size: 15))
                        .foregroundColor(isMe ? .white : .ink)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(height: chatLineHeight, alignment: .leading)
                }
            }
            .padding(.horizontal, bubblePadH / 2)
            .padding(.vertical, bubblePadV / 2)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isMe ? Color.demoAccent : Color.ink.opacity(0.07))
            )

            if !isMe { Spacer(minLength: 0) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, bubbleSpacing / 2)
    }

    // MARK: Input Bar

    private var inputBar: some View {
        let isEmpty = inputText.trimmingCharacters(in: .whitespaces).isEmpty
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Color.panelBg)
                RoundedRectangle(cornerRadius: 14).stroke(Color.rule, lineWidth: 1)
                TextField("Type a message\u{2026}", text: $inputText)
                    .textFieldStyle(.plain)
                    .font(.custom("HelveticaNeue", size: 15))
                    .focused($isInputFocused)
                    .onSubmit { sendMessage() }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .fixedSize(horizontal: false, vertical: true)

            Button(action: sendMessage) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 30))
                    .foregroundColor(isEmpty || chat.isStreamingReply ? .muted : .demoAccent)
            }
            .buttonStyle(.plain)
            .disabled(isEmpty || chat.isStreamingReply)
        }
        .padding(.top, 12)
    }

    private func sendMessage() {
        let trimmed = inputText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !chat.isStreamingReply else { return }
        chat.send(trimmed)
        inputText = ""
        isInputFocused = true
    }

    private func resetConversation() {
        isPinnedToBottom = true
        chat.resetConversation()
        isInputFocused = true
    }

    private func loadStressConversation(_ count: Int) {
        isPinnedToBottom = true
        chat.loadStressConversation(messageCount: count)
        isInputFocused = true
    }

    private func appendStressMessages(_ count: Int) {
        chat.appendStressMessages(count)
        isInputFocused = true
    }
}

// MARK: - Scroll Wheel (macOS)

private struct ScrollWheelModifier: ViewModifier {
    let handler: (Double) -> Void
    func body(content: Content) -> some View {
        content.background(ScrollWheelView(handler: handler))
    }
}

#if os(macOS)
private struct ScrollWheelView: NSViewRepresentable {
    let handler: (Double) -> Void

    func makeNSView(context: Context) -> ScrollWheelNSView { ScrollWheelNSView(handler: handler) }
    func updateNSView(_ nsView: ScrollWheelNSView, context: Context) { nsView.handler = handler }

    class ScrollWheelNSView: NSView {
        var handler: (Double) -> Void
        private var monitor: Any?

        init(handler: @escaping (Double) -> Void) {
            self.handler = handler
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil, monitor == nil {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                    guard let self, self.window != nil else { return event }
                    let loc = self.convert(event.locationInWindow, from: nil)
                    guard self.bounds.contains(loc) else { return event }
                    let scale: Double = event.hasPreciseScrollingDeltas ? 1 : 10
                    self.handler(-event.scrollingDeltaY * scale)
                    return nil
                }
            } else if window == nil, let m = monitor {
                NSEvent.removeMonitor(m)
                monitor = nil
            }
        }

        override func removeFromSuperview() {
            if let m = monitor { NSEvent.removeMonitor(m) ; monitor = nil }
            super.removeFromSuperview()
        }
    }
}
#else
private struct ScrollWheelView: UIViewRepresentable {
    let handler: (Double) -> Void
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
#endif

private extension View {
    func onScrollWheelGesture(handler: @escaping (Double) -> Void) -> some View {
        modifier(ScrollWheelModifier(handler: handler))
    }
}
