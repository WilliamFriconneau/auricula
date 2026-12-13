// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The brand of a detected headphone or earbud.
public enum HeadphoneBrand: Equatable, Sendable {
    case airReps  // Airoha chip
    case nothing  // Nothing / CMF
    case unknown
}

/// Detects the brand of a connected Bluetooth device from the information
/// that macOS exposes: the device name and the service UUIDs.
///
/// The service UUIDs are the most reliable signal; the device name is a fallback
/// for devices that do not announce the service in a way macOS can read.
public enum HeadphoneDetection {
    /// The GATT service UUID of Airoha (AirReps) devices.
    public static let airRepsService = "5052494D-2DAB-0341-6972-6F6861424C45"
    /// The RFCOMM service UUID of Nothing / CMF devices.
    public static let nothingService = "aeac4a03-dff5-498f-843a-34487cf133eb"

    /// Detects the brand from the device name and the service UUIDs.
    public static func detect(name: String, services: [String]) -> HeadphoneBrand {
        let lowerServices = services.map { $0.lowercased() }
        if lowerServices.contains(airRepsService.lowercased()) { return .airReps }
        if lowerServices.contains(nothingService.lowercased()) { return .nothing }
        // Fallback to the device name.
        let lowerName = name.lowercased()
        if lowerName.contains("airreps") || lowerName.contains("airoha") { return .airReps }
        if lowerName.contains("nothing") || lowerName.contains("cmf") { return .nothing }
        return .unknown
    }
}
