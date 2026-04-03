# ``PretextSwift``

Deterministic text layout for Apple platforms.

## Overview

PretextSwift splits text rendering into two phases:

1. **Prepare** — analyze and measure glyph widths (expensive, once).
2. **Layout** — line-break at any width from cached measurements (near-free, repeat).

Ported from [pretext](https://github.com/chenglou/pretext) by Cheng Lou.

## Topics

### Preparation

- ``prepare(_:font:measurer:whiteSpaceMode:)``
- ``prepareWithSegments(_:font:measurer:whiteSpaceMode:)``
- ``PreparedText``
- ``PreparedTextWithSegments``

### Layout

- ``layout(_:maxWidth:lineHeight:)-50a4b``
- ``layoutWithLines(_:maxWidth:lineHeight:)``
- ``layoutNextLine(_:start:maxWidth:)``
- ``walkLineRanges(_:maxWidth:onLine:)``
- ``measureNaturalWidth(_:)``
- ``LayoutResult``
- ``LayoutWithLinesResult``
- ``LayoutLine``
- ``LayoutLineRange``
- ``LayoutCursor``

### Views

- ``PretextText``
- ``PretextLabel``
- ``PretextSizingCache``

### Inline Flow

- ``prepareInlineFlow(items:measurer:)``
- ``layoutNextInlineFlowLine(_:maxWidth:start:)``
- ``walkInlineFlowLines(_:maxWidth:onLine:)``
- ``measureInlineFlow(_:maxWidth:lineHeight:)``
- ``InlineFlowItem``
- ``InlineFlowLine``
- ``InlineFlowFragment``
- ``InlineFlowCursor``
- ``PreparedInlineFlow``

### Measurement

- ``Font``
- ``TextMeasurer``
- ``CoreTextMeasurer``

### Configuration

- ``setLocale(_:)``
- ``clearCache()``
- ``WhiteSpaceMode``
- ``BreakMode``
