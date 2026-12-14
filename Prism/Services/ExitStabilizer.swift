import Foundation

struct ExitStabilizer: Sendable {
    enum Decision: Equatable, Sendable {
        case unchanged
        case pending(ExitObservation)
        case confirmed(ExitObservation)
        case cancelled
    }

    private var pending: ExitObservation?
    private var pendingCount = 0

    mutating func evaluate(
        _ observation: ExitObservation,
        currentInfo: NetworkInfo?
    ) -> Decision {
        guard let currentInfo else {
            return advancePending(observation)
        }

        // Reachability can change even if both endpoints see the same IP (for example, global proxying).
        // A path change must never take the same-address or same-route fast path.
        if currentInfo.exitSource != .unknown, observation.source != .unknown,
           (currentInfo.exitSource == .domesticFallback) != (observation.source == .domesticFallback) {
            return advancePending(observation)
        }

        if currentInfo.addresses.preferredForLookup == observation.primaryAddress {
            if currentInfo.routeMode == .unknown, observation.routeMode != .unknown {
                resetPending()
                return .confirmed(observation)
            }
            let hadPending = pending != nil
            resetPending()
            return hadPending ? .cancelled : .unchanged
        }

        // 仅 IPv4 瞬时超时而 IPv6 仍指向同一出口时，视为不完整观测而非出口切换。
        if currentInfo.addresses.representsSameExit(as: observation.addresses),
           currentInfo.addresses.ipv4 != nil,
           observation.addresses.ipv4 == nil {
            let hadPending = pending != nil
            resetPending()
            return hadPending ? .cancelled : .unchanged
        }

        // 实时探针通常不提供路由模式。同一探测来源的 IP 轮换无需等待重复地址。
        let sameProbe = observation.source != .unknown && observation.source == currentInfo.exitSource
        if currentInfo.routeMode == observation.routeMode,
           observation.routeMode != .unknown || sameProbe {
            resetPending()
            return .confirmed(observation)
        }

        return advancePending(observation)
    }

    mutating func reset() {
        resetPending()
    }

    private mutating func advancePending(_ observation: ExitObservation) -> Decision {
        if pending?.routeMode == observation.routeMode,
           pending?.source == observation.source,
           pending?.primaryAddress == observation.primaryAddress {
            pending = observation
            pendingCount += 1
        } else {
            pending = observation
            pendingCount = 1
        }

        guard pendingCount >= 2 else { return .pending(observation) }
        resetPending()
        return .confirmed(observation)
    }

    private mutating func resetPending() {
        pending = nil
        pendingCount = 0
    }
}
