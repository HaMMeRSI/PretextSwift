# PretextSwift

**LazyVStack can't handle dynamic text.** Heights shift, frames drop, prefetch lies about sizes, and your scroll position jumps. The workarounds — geometry readers, invisible re-renders, preference keys — add complexity without fixing the root cause: text gets re-measured on every width change.

PretextSwift fixes this. Measure text once, cache the glyph widths, then re-layout at any width for near-zero cost. Deterministic heights, no view measurement, no layout passes.

A Swift port of [pretext](https://github.com/chenglou/pretext) by [Cheng Lou](https://github.com/chenglou).

![Platform](https://img.shields.io/badge/platforms-iOS%2016%2B%20%7C%20macOS%2013%2B%20%7C%20Mac%20Catalyst%2016%2B%20%7C%20tvOS%2016%2B%20%7C%20watchOS%209%2B-blue)
![Swift](https://img.shields.io/badge/Swift-6.0-orange)

## Demos

Open the package in Xcode and select the **PretextDemos** scheme, or:

```bash
open Package.swift  # opens in Xcode
```

| Firecracker | Infinite Virtualization | Matrix Rain |
|:-:|:-:|:-:|
| ![Firecracker demo](assets/firework.webp) | ![Chat demo](assets/chat.webp) | ![Matrix demo](assets/matrix.webp) |

| Rich Inline Text | Newspaper Layout | Text Explosion |
|:-:|:-:|:-:|
| ![Rich Note demo](assets/rich_text.webp) | ![Newspaper demo](assets/paper.webp) | ![Text Explosion demo](assets/expl.webp) |

The chat demo is a fully virtualized conversation — 10K messages, streaming replies, window resizing mid-stream — with scroll position that stays locked. Heights come from cached text measurements, not the view tree. No `GeometryReader`, no estimated heights.

## How It Works

Standard `Text` and `UILabel` re-measure on every width change. In a scrolling list with hundreds of cells, that cost adds up — dropped frames, layout thrash, incorrect prefetch heights.

PretextSwift splits the work into two phases:

1. **Prepare** — analyze text and measure glyph widths (expensive, done once)
2. **Layout** — line-break at any width using cached measurements (near-free, repeat as needed)

The text analysis, segmentation, and line-breaking algorithms are ported from the original TypeScript implementation. The measurement backend uses CoreText.

## Install

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/HaMMeRSI/PretextSwift", from: "0.1.0")
]
```

Or in Xcode: **File > Add Package Dependencies** and paste the repository URL.

## Quick Start

### SwiftUI

```swift
import PretextSwift

PretextText("Hello, world",
            font: .init(family: "Helvetica", size: 16),
            lineHeight: 24)
```

### UIKit / AppKit

```swift
let label = PretextLabel()
label.text = "Hello, world"
label.pretextFont = .init(family: "Helvetica", size: 16)
label.lineHeight = 24
```

### Prepare + Layout

For full control, prepare text yourself and layout at arbitrary widths:

```swift
let measurer = CoreTextMeasurer()
let font = Font(family: "HelveticaNeue", size: 16)

// Do once:
let prepared = prepareWithSegments(
    "Ship rich text once, then re-layout when the container width changes.",
    font: font,
    measurer: measurer
)

// Repeat at any width:
let result = layout(prepared, maxWidth: 320, lineHeight: 22)
print(result.lineCount, result.height)
```

## Collection View Sizing

`PretextSizingCache` provides thread-safe preparation and height lookup for `prefetchItemsAt` / `sizeForItemAt`:

```swift
let cache = PretextSizingCache()

// Background (prefetch):
cache.prepare(key: item.id, text: item.body, font: bodyFont)

// Main thread (sizing):
let height = cache.height(for: item.id, maxWidth: cellWidth, lineHeight: 22)
```

## API

### Preparation

| Function | Returns | Use when |
|---|---|---|
| `prepare(_:font:measurer:)` | `PreparedText` | Only need line count and height |
| `prepareWithSegments(_:font:measurer:)` | `PreparedTextWithSegments` | Need line text, cursors, or rendering |

### Layout

| Function | Description |
|---|---|
| `layout(_:maxWidth:lineHeight:)` | Line count and total height |
| `layoutWithLines(_:maxWidth:lineHeight:)` | Line strings, widths, and cursors |
| `layoutNextLine(_:start:maxWidth:)` | Incremental line-by-line iteration |
| `walkLineRanges(_:maxWidth:onLine:)` | Callback-based line walking without string materialization |
| `measureNaturalWidth(_:)` | Single-line unwrapped width |

### Views

| Type | Description |
|---|---|
| `PretextText` | SwiftUI view (wraps UIView on iOS/tvOS, NSView on macOS, pure SwiftUI on watchOS) |
| `PretextLabel` | UIView / NSView subclass with direct CoreText rendering |
| `PretextSizingCache` | Thread-safe cache for collection view cell heights |

### Configuration

| Function | Description |
|---|---|
| `setLocale(_:)` | Override NLTokenizer language for word segmentation |
| `clearCache()` | Flush shared measurement caches |

### Inline Flow (experimental)

Mixed-font inline runs with per-fragment measurement:

```swift
let items = [
    InlineFlowItem(text: "Hello ", font: bodyFont),
    InlineFlowItem(text: "@maya", font: chipFont, extraWidth: 22),
]
let flow = prepareInlineFlow(items: items, measurer: measurer)
let result = measureInlineFlow(flow, maxWidth: 300, lineHeight: 34)
```

## Text Features

- Whitespace normalization (`.normal`) and preserved whitespace (`.preWrap`)
- Word segmentation via NLTokenizer with locale support
- Break opportunities at spaces, tabs, zero-width breaks, and soft hyphens
- CJK-aware segmentation and kinsoku line breaking
- RTL and bidirectional text
- URL detection (URLs kept as non-breaking runs)
- Numeric run merging (`123,456.78` stays together)
- Script-specific punctuation attachment (Arabic, Devanagari, Myanmar)

## Credits

Ported from [pretext](https://github.com/chenglou/pretext) by [Cheng Lou](https://github.com/chenglou).

## License

MIT -- same license as the original [pretext](https://github.com/chenglou/pretext). See [LICENSE](LICENSE) for details.
