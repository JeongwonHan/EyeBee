import CoreGraphics

struct CardHitTarget {
    let identifier: String
    let frame: CGRect
}

class GazeHitTester {
    var paddingX: CGFloat = 20
    var paddingY: CGFloat = 40

    func hitTest(screenPoint: CGPoint, targets: [CardHitTarget]) -> CardHitTarget? {
        hitTest(
            screenPoint: screenPoint,
            targets: targets,
            currentFocusedIdentifier: nil,
            switchDistanceMargin: 0
        )
    }

    func hitTest(
        screenPoint: CGPoint,
        targets: [CardHitTarget],
        currentFocusedIdentifier: String?,
        switchDistanceMargin: CGFloat
    ) -> CardHitTarget? {
        let currentTarget = targets.first { $0.identifier == currentFocusedIdentifier }
        if let currentTarget, currentTarget.frame.contains(screenPoint) {
            return currentTarget
        }

        let actualHits = targets.filter { target in
            target.frame.contains(screenPoint)
        }
        let hits = targets.filter { target in
            target.frame.insetBy(dx: -paddingX, dy: -paddingY).contains(screenPoint)
        }

        if let currentTarget,
           currentTarget.frame.insetBy(dx: -paddingX, dy: -paddingY).contains(screenPoint),
           let nearestCandidate = nearestTarget(to: screenPoint, in: actualHits.isEmpty ? hits : actualHits),
           nearestCandidate.identifier != currentTarget.identifier {
            let currentDistance = distance(from: screenPoint, to: currentTarget)
            let candidateDistance = distance(from: screenPoint, to: nearestCandidate)
            return candidateDistance + switchDistanceMargin < currentDistance
                ? nearestCandidate
                : currentTarget
        }

        if let nearestActualHit = nearestTarget(to: screenPoint, in: actualHits) {
            return nearestActualHit
        }
        return nearestTarget(to: screenPoint, in: hits)
    }

    private func nearestTarget(to point: CGPoint, in targets: [CardHitTarget]) -> CardHitTarget? {
        targets.min(by: { a, b in
            let da = hypot(point.x - a.frame.midX, point.y - a.frame.midY)
            let db = hypot(point.x - b.frame.midX, point.y - b.frame.midY)
            return da < db
        })
    }

    private func distance(from point: CGPoint, to target: CardHitTarget) -> CGFloat {
        hypot(point.x - target.frame.midX, point.y - target.frame.midY)
    }
}
