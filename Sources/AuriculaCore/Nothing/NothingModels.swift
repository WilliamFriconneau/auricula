// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum NothingEQFamily: Sendable { case nothing, cmf }

public struct NothingModel: Equatable, Sendable {
    public var base: String
    public var name: String
    /// ancLevel bits: 0x04 high+low, 0x02 + mid, 0x08 + adaptive, 0x10 transparency. 0 = no ANC.
    public var ancLevel: UInt8
    public var hasInEar: Bool
    public var eqFamily: NothingEQFamily

    public var supportedANCModes: [NothingANCMode] {
        guard ancLevel != 0 else { return [] }
        var modes: [NothingANCMode] = [.off]
        if ancLevel & 0x04 != 0 { modes += [.high, .low] }
        if ancLevel & 0x02 != 0 { modes.append(.mid) }
        if ancLevel & 0x08 != 0 { modes.append(.adaptive) }
        if ancLevel & 0x10 != 0 { modes.append(.transparency) }
        return modes
    }

    public var eqPresets: [(UInt8, String)] {
        switch eqFamily {
        case .nothing: return [(0, "Balanced"), (1, "More voice"), (2, "More treble"), (3, "More bass")]
        case .cmf: return [(1, "Rock"), (2, "Electronic"), (3, "Pop"), (4, "Enhance vocals"), (5, "Classical")]
        }
    }
}

/// Where the equalizer a Nothing device reports comes from.
public enum NothingEqualizer: Equatable, Sendable {
    /// One of the presets this model knows: Auricula can set it and name it.
    case preset(UInt8, String)
    /// A setting Auricula did not make, so the phone app keeps it: "Personal Sound", or a profile
    /// of its own. Whether Personal Sound is on cannot be asked to the earbuds: this is the only
    /// trace of it that Auricula can read.
    case setOutsideAuricula(UInt8)
    /// Not read yet.
    case unread
}

extension NothingModel {
    public func equalizer(_ index: UInt8?) -> NothingEqualizer {
        guard let index else { return .unread }
        guard let preset = eqPresets.first(where: { $0.0 == index }) else { return .setOutsideAuricula(index) }
        return .preset(preset.0, preset.1)
    }
}

public enum EqualizerStacking {
    /// What the equalizer stored on the earbuds does to the sound they play.
    public enum Effect: Equatable, Sendable {
        /// The earphones' equalizer leaves the sound as it is: "Balanced" on Nothing models.
        case neutral
        /// The earbuds' equalizer shapes the sound: every other named preset, and a setting the
        /// phone app left behind. Two equalizers then add up.
        case modifiesSound
        /// Not read yet, so nothing can be said.
        case unread
    }

    /// Reads the effect from the presets the model knows: "Balanced" (index 0) is the neutral one;
    /// the other Nothing presets, every CMF preset (indices 1 to 5) and a value outside the list
    /// (set by the phone app) change the sound.
    public static func effect(_ equalizer: NothingEqualizer) -> Effect {
        switch equalizer {
        case .unread: return .unread
        case .preset(let index, _): return index == 0 ? .neutral : .modifiesSound
        case .setOutsideAuricula: return .modifiesSound
        }
    }

    /// True only when the earbuds hold an equalizer the phone app set, which the note names.
    public static func warns(_ equalizer: NothingEqualizer) -> Bool {
        if case .setOutsideAuricula = equalizer { return true }
        return false
    }
}

/// Model table keyed by the Fast Pair model id (3 bytes, upper-case hex).
public enum NothingCatalog {
    static let cmfListening: Set<String> = ["B172", "B195", "B168", "B179", "B197", "B184", "B185", "B175", "B189"]
    static let noInEar: Set<String> = ["B174", "B185", "B175", "B189", "B186"]
    static let ancLevels: [String: UInt8] = {
        var t: [String: UInt8] = [:]
        for b in ["B155", "B171", "B162", "B164", "B172", "B179", "B197", "B184", "B195", "B170", "B173", "B175", "B186", "B190", "B192"] { t[b] = 63 }
        t["B181"] = 53; t["B163"] = 55; t["B168"] = 49; t["B185"] = 49
        t["B174"] = 0; t["B189"] = 0; t["B157"] = 0
        return t
    }()

    static let names: [String: String] = [
        "B181": "Nothing Ear (1)", "B157": "Nothing Ear (stick)", "B155": "Nothing Ear (2)",
        "B171": "Nothing Ear", "B162": "Nothing Ear (a)", "B174": "Nothing Ear (open)",
        "B173": "Nothing Ear (3)", "B190": "Nothing Ear (3a)", "B163": "CMF Buds Pro",
        "B168": "CMF Buds", "B172": "CMF Buds Pro 2", "B195": "CMF Buds Pro 2",
        "B179": "CMF Buds 2", "B197": "CMF Buds 2", "B184": "CMF Buds 2 Plus", "B185": "CMF Buds 2a",
        "B164": "Nothing Neckband Pro", "B175": "CMF Headphone Pro", "B189": "CMF Clip Pro",
        "B170": "Nothing Headphone (1)", "B186": "Nothing Headphone (a)", "B192": "Nothing Headphone (1) Pro",
    ]

    /// Fast Pair model id -> base.
    public static let fastPair: [String: String] = [
        "31D53D": "B181", "624011": "B181", "1016DD": "B157", "ACC520": "B155", "DEE8C0": "B155",
        "FEB1C7": "B171", "A20444": "B171", "5E3FBC": "B162", "03464E": "B162", "8B6380": "B162",
        "C34F3B": "B162", "404D6D": "B162", "839E9A": "B162", "FC3AAF": "B174", "CC3444": "B174",
        "7D46E5": "B173", "C1EBFD": "B173", "056133": "B173", "77FDD8": "B173",
        "5F8F82": "B163", "2EB1CA": "B163", "ADD2C4": "B163", "D35E18": "B168", "ACCE54": "B168", "150A27": "B168",
        "F29566": "B172", "CA36A6": "B172", "A7B220": "B172", "2B353E": "B172",
        "19EF24": "B179", "FF2AB0": "B179", "D9AB5D": "B179", "3B1320": "B197", "359A7D": "B197", "00FDED": "B197",
        "5C587F": "B184", "4AEB6E": "B184", "70F8E3": "B185", "ED5412": "B185", "509CAE": "B185",
        "C19ECD": "B170", "2D6FDA": "B170", "CDFDEC": "B192", "086485": "B192",
    ]

    public static func model(base: String) -> NothingModel? {
        guard let name = names[base], let anc = ancLevels[base] else { return nil }
        return NothingModel(base: base, name: name, ancLevel: anc, hasInEar: !noInEar.contains(base),
                            eqFamily: cmfListening.contains(base) ? .cmf : .nothing)
    }

    public static func model(fastPairId: String) -> NothingModel? {
        fastPair[fastPairId.uppercased()].flatMap { model(base: $0) }
    }

    /// Fast Pair service: first 7-byte frame, bytes [4..6] = model id.
    public static func fastPairModelId(fromFirstFrame bytes: [UInt8]) -> String? {
        guard bytes.count >= 7 else { return nil }
        return bytes[4...6].map { String(format: "%02X", $0) }.joined()
    }
}
