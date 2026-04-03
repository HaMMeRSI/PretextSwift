import Foundation

package enum BidiType: UInt8, Sendable {
    case L, R, AL, EN, ES, ET, AN, CS, NSM, BN, B, S, WS, ON
}

package struct BidiInfo: Sendable {
    package let levels: [UInt8]
    package let types: [BidiType]
    package let baseLevel: UInt8
    package let segmentLevels: [UInt8]?
}

private let strongBidiTypes: Set<BidiType> = [.R, .AL, .AN]

/// Returns `nil` only for empty text. Purely LTR input still yields base LTR levels,
/// with `segmentLevels == nil` to indicate no bidi reordering is needed.
package func computeBidiForPrepared(_ prepared: PreparedTextWithSegments) -> BidiInfo? {
    let fullText = prepared.segments.joined()
    guard !fullText.isEmpty else { return nil }

    let graphemeTypes = graphemes(of: fullText).map(bidiTypeOf)
    let resolved = resolveBidiLevels(graphemeTypes)
    let levels = resolved?.levels ?? [UInt8](repeating: 0, count: graphemeTypes.count)
    let baseLevel = resolved?.baseLevel ?? 0

    let segmentLevels = prepared.segmentLevels ?? computeSegmentLevels(
        normalized: fullText,
        segmentStarts: computeSegmentStarts(prepared.segments)
    )

    return BidiInfo(
        levels: levels,
        types: graphemeTypes,
        baseLevel: baseLevel,
        segmentLevels: segmentLevels
    )
}

func computeSegmentLevels(normalized: String, segmentStarts: [Int]) -> [UInt8]? {
    let types = graphemes(of: normalized).map(bidiTypeOf)
    guard let resolved = resolveBidiLevels(types) else { return nil }
    guard !segmentStarts.isEmpty else { return nil }

    var levels: [UInt8] = []
    levels.reserveCapacity(segmentStarts.count)
    for start in segmentStarts {
        let clamped = max(0, min(start, resolved.levels.count - 1))
        levels.append(resolved.levels[clamped])
    }
    return levels
}

private struct ResolvedBidiLevels {
    let levels: [UInt8]
    let baseLevel: UInt8
}

private func paragraphBaseLevel(for types: [BidiType]) -> UInt8 {
    for type in types {
        switch type {
        case .L:
            return 0
        case .R, .AL:
            return 1
        default:
            continue
        }
    }
    return 0
}

private func computeSegmentStarts(_ segments: [String]) -> [Int] {
    var starts: [Int] = []
    starts.reserveCapacity(segments.count)
    var offset = 0
    for segment in segments {
        starts.append(offset)
        offset += segment.count
    }
    return starts
}

private func bidiTypeOf(_ grapheme: String) -> BidiType {
    guard let scalar = grapheme.unicodeScalars.first else { return .ON }
    let value = scalar.value

    if CharacterSet.newlines.contains(scalar) { return .B }
    if scalar == "\t" { return .S }

    if (value >= 0x0600 && value <= 0x06FF) ||
        (value >= 0x0750 && value <= 0x077F) ||
        (value >= 0x08A0 && value <= 0x08FF) ||
        (value >= 0xFB50 && value <= 0xFDFF) ||
        (value >= 0xFE70 && value <= 0xFEFF) {
        return .AL
    }

    if (value >= 0x0590 && value <= 0x05FF) || (value >= 0xFB1D && value <= 0xFB4E) {
        return .R
    }

    if value >= 0x30 && value <= 0x39 { return .EN }
    if value >= 0x0660 && value <= 0x0669 { return .AN }

    if CharacterSet.nonBaseCharacters.contains(scalar) ||
        (value >= 0x0300 && value <= 0x036F) ||
        (value >= 0x0483 && value <= 0x0487) ||
        (value >= 0x0591 && value <= 0x05BD) ||
        value == 0x05BF ||
        (value >= 0x064B && value <= 0x065F) {
        return .NSM
    }

    if CharacterSet.whitespaces.contains(scalar) || value == 0x00A0 || value == 0x1680 {
        return .WS
    }

    if CharacterSet.letters.contains(scalar) {
        return .L
    }

    switch grapheme {
    case "+", "-":
        return .ES
    case "#", "$", "%":
        return .ET
    case ",", ".", "/", ":":
        return .CS
    default:
        return .ON
    }
}

private func resolveBidiLevels(_ sourceTypes: [BidiType]) -> ResolvedBidiLevels? {
    guard !sourceTypes.isEmpty else { return nil }

    var types = sourceTypes
    guard types.contains(where: { strongBidiTypes.contains($0) }) else { return nil }

    let baseLevel = paragraphBaseLevel(for: types)
    var levels = [UInt8](repeating: baseLevel, count: types.count)
    let embeddingDirection: BidiType = (baseLevel & 1) == 1 ? .R : .L
    let sor = embeddingDirection

    var lastType = sor
    for index in types.indices {
        if types[index] == .NSM {
            types[index] = lastType
        } else {
            lastType = types[index]
        }
    }

    lastType = sor
    for index in types.indices {
        let type = types[index]
        if type == .EN {
            types[index] = lastType == .AL ? .AN : .EN
        } else if type == .R || type == .L || type == .AL {
            lastType = type
        }
    }

    for index in types.indices where types[index] == .AL {
        types[index] = .R
    }

    if types.count >= 3 {
        for index in 1 ..< (types.count - 1) {
            if types[index] == .ES, types[index - 1] == .EN, types[index + 1] == .EN {
                types[index] = .EN
            }
            if types[index] == .CS,
                (types[index - 1] == .EN || types[index - 1] == .AN),
                types[index + 1] == types[index - 1] {
                types[index] = types[index - 1]
            }
        }
    }

    for index in types.indices where types[index] == .EN {
        var left = index - 1
        while left >= 0, types[left] == .ET {
            types[left] = .EN
            left -= 1
        }

        var right = index + 1
        while right < types.count, types[right] == .ET {
            types[right] = .EN
            right += 1
        }
    }

    for index in types.indices {
        let type = types[index]
        if type == .WS || type == .ES || type == .ET || type == .CS {
            types[index] = .ON
        }
    }

    lastType = sor
    for index in types.indices {
        let type = types[index]
        if type == .EN {
            types[index] = lastType == .L ? .L : .EN
        } else if type == .R || type == .L {
            lastType = type
        }
    }

    var index = 0
    while index < types.count {
        if types[index] != .ON {
            index += 1
            continue
        }

        var end = index + 1
        while end < types.count, types[end] == .ON {
            end += 1
        }

        let before = index > 0 ? types[index - 1] : sor
        let after = end < types.count ? types[end] : sor
        let beforeDir: BidiType = before == .L ? .L : .R
        let afterDir: BidiType = after == .L ? .L : .R
        if beforeDir == afterDir {
            for fill in index ..< end {
                types[fill] = beforeDir
            }
        }
        index = end
    }

    for index in types.indices where types[index] == .ON {
        types[index] = embeddingDirection
    }

    for index in types.indices {
        let type = types[index]
        if (levels[index] & 1) == 0 {
            if type == .R {
                levels[index] += 1
            } else if type == .AN || type == .EN {
                levels[index] += 2
            }
        } else if type == .L || type == .AN || type == .EN {
            levels[index] += 1
        }
    }

    return ResolvedBidiLevels(levels: levels, baseLevel: baseLevel)
}
