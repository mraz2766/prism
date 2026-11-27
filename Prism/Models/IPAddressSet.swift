import Foundation

struct IPAddressSet: Codable, Equatable, Sendable {
    let ipv4: String?
    let ipv6: String?

    var preferredForLookup: String? { ipv4 ?? ipv6 }
    var isEmpty: Bool { ipv4 == nil && ipv6 == nil }

    func representsSameExit(as other: IPAddressSet) -> Bool {
        let lhsV4 = Self.normalizedKey(ipv4)
        let rhsV4 = Self.normalizedKey(other.ipv4)
        if let lhsV4, let rhsV4, lhsV4 != rhsV4 {
            return false
        }

        let lhsV6 = Self.normalizedKey(ipv6)
        let rhsV6 = Self.normalizedKey(other.ipv6)
        if let lhsV6, let rhsV6, lhsV6 != rhsV6 {
            return false
        }

        return (lhsV4 != nil && lhsV4 == rhsV4) || (lhsV6 != nil && lhsV6 == rhsV6)
    }

    func preservingMissingFamily(from previous: IPAddressSet) -> IPAddressSet {
        guard representsSameExit(as: previous) else { return self }
        return IPAddressSet(ipv4: ipv4 ?? previous.ipv4, ipv6: ipv6 ?? previous.ipv6)
    }

    private static func normalizedKey(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return IPAddressKey.normalized(trimmed) ?? trimmed
    }
}
