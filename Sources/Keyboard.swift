import Foundation

enum Finger: Int, CaseIterable {
    case little, ring, middle, index, thumb
}

struct Hand {
    let palm: CGPoint
    let tips: [Finger: CGPoint]
}

struct Key: Identifiable {
    let id: String
    let center: CGPoint
    let width: CGFloat
    let height: CGFloat

    func distance(to point: CGPoint) -> CGFloat {
        let dx = max(0, abs(point.x - center.x) - (width - height) / 2)
        return hypot(dx, point.y - center.y) / height
    }
}

struct Keyboard {
    static let practice = Keyboard(left: CGPoint(x: 410, y: 443),
                                   right: CGPoint(x: 870, y: 443), pitch: 91)
    let left: CGPoint
    let right: CGPoint
    let pitch: CGFloat
    var split: CGFloat { (left.x + right.x) / 2 }

    // F and J anchor independent halves so the user can spread their hands.
    var keys: [Key] {
        var result: [Key] = []
        let rows = [("QWERT", "YUIOP", -0.24), ("ASDFG", "HJKL⌫", 0.0),
                    ("ZXCVB", "NM,.'", 0.34)]
        for (row, (lhs, rhs, offset)) in rows.enumerated() {
            for (letters, anchor, index) in [(lhs, left, 3), (rhs, right, 1)] {
                for (i, letter) in letters.enumerated() {
                    let point = CGPoint(x: anchor.x + (CGFloat(i - index) + offset) * pitch,
                                        y: anchor.y + CGFloat(row - 1) * pitch)
                    result.append(Key(id: String(letter), center: point, width: pitch, height: pitch))
                }
            }
        }
        let space = CGPoint(x: split, y: (left.y + right.y) / 2 + pitch * 2)
        result.append(Key(id: "space", center: space, width: right.x - left.x + pitch, height: pitch))
        return result
    }

    func nearest(_ tip: CGPoint) -> Key? {
        guard let key = keys.min(by: { $0.distance(to: tip) < $1.distance(to: tip) }),
              key.distance(to: tip) < 0.72 else { return nil }
        return key
    }

    static func fit(_ hands: [Hand]) -> Keyboard? {
        guard hands.count == 2 else { return nil }
        let fingers: [Finger] = [.little, .ring, .middle, .index]
        let lhs = fingers.compactMap { hands[0].tips[$0] }
        let rhs = fingers.reversed().compactMap { hands[1].tips[$0] }
        guard lhs.count == 4, rhs.count == 4 else { return nil }
        let pitch = (lhs[3].x - lhs[0].x + rhs[3].x - rhs[0].x) / 6
        guard pitch > 15, rhs[0].x - lhs[3].x >= 2.8 * pitch,
              [lhs, rhs].allSatisfy({ points in
                  zip(points, points.dropFirst()).allSatisfy { $1.x - $0.x > 0.25 * pitch }
              }) else { return nil }
        func anchor(_ points: [CGPoint], offset: CGFloat) -> CGPoint {
            let x = points.map(\.x).reduce(0,+) / 4 + pitch * offset
            return CGPoint(x: x, y: points.map(\.y).reduce(0,+) / 4)
        }
        let result = Keyboard(left: anchor(lhs, offset: 1.5), right: anchor(rhs, offset: -1.5), pitch: pitch)
        guard result.right.x - result.left.x >= 2.95 * pitch else { return nil }
        return result
    }
}

struct Calibration {
    private var samples: [Keyboard] = []
    var progress: Double { Double(samples.count) / 16 }

    mutating func add(_ hands: [Hand], size: CGSize) -> Keyboard? {
        guard let layout = Keyboard.fit(hands),
              layout.keys.allSatisfy({ CGRect(origin: .zero, size: size).contains($0.center) })
        else { samples.removeAll(); return nil }
        if let first = samples.first,
           max(first.left.distance(layout.left), first.right.distance(layout.right)) > first.pitch * 0.35 {
            samples.removeAll()
        }
        samples.append(layout)
        guard samples.count >= 16 else { return nil }
        func mean(_ key: KeyPath<Keyboard, CGFloat>) -> CGFloat {
            samples.map { $0[keyPath: key] }.reduce(0,+) / CGFloat(samples.count)
        }
        return Keyboard(left: CGPoint(x: mean(\.left.x), y: mean(\.left.y)),
                        right: CGPoint(x: mean(\.right.x), y: mean(\.right.y)), pitch: mean(\.pitch))
    }
}

extension CGPoint {
    func distance(_ p: CGPoint) -> CGFloat { hypot(x - p.x, y - p.y) }
}

// A single overhead camera cannot measure desk contact. Look for a quick
// flex and return relative to the palm, ignoring slow motion and hand travel.
struct TapDetector {
    private struct Stroke {
        let start: TimeInterval
        let anchor: CGPoint
        var peak: CGFloat
        var target: CGPoint
    }
    private struct Track {
        var baseline: CGPoint
        var stroke: Stroke?
        var lastSeen: TimeInterval
    }
    private var tracks: [Int: Track] = [:]
    private var lastHit: TimeInterval = 0
    var threshold: CGFloat = 0.22

    mutating func update(_ hands: [Hand], keyboard: Keyboard, now: TimeInterval) -> String? {
        var hits: [(String, CGFloat)] = []
        let pitch = keyboard.pitch
        for hand in hands {
            let side = hand.palm.x < keyboard.split ? 0 : 1
            for (finger, tip) in hand.tips {
                let id = side * 5 + finger.rawValue
                let relative = CGPoint(x: tip.x - hand.palm.x, y: tip.y - hand.palm.y)
                guard var track = tracks[id], now - track.lastSeen < 0.16 else {
                    tracks[id] = Track(baseline: relative, lastSeen: now)
                    continue
                }
                track.lastSeen = now
                let delta = relative.distance(track.baseline) / pitch
                if var stroke = track.stroke {
                    let age = now - stroke.start
                    if age > 0.32 || delta > 0.95 || hand.palm.distance(stroke.anchor) > pitch * 0.48 {
                        track.stroke = nil
                        track.baseline = relative
                    } else if delta < stroke.peak * 0.5 {
                        if age >= 0.025, let key = keyboard.nearest(stroke.target),
                           (finger == .thumb) == (key.id == "space") {
                            hits.append((key.id, stroke.peak))
                        }
                        track.stroke = nil
                        track.baseline = relative
                    } else if delta > stroke.peak {
                        stroke.peak = delta
                        stroke.target = tip
                        track.stroke = stroke
                    }
                } else if delta > threshold && delta < 0.95 {
                    track.stroke = Stroke(start: now, anchor: hand.palm, peak: delta, target: tip)
                } else {
                    track.baseline.x += (relative.x - track.baseline.x) * 0.4
                    track.baseline.y += (relative.y - track.baseline.y) * 0.4
                }
                tracks[id] = track
            }
        }
        guard now - lastHit > 0.12, let hit = hits.max(by: { $0.1 < $1.1 }) else { return nil }
        lastHit = now
        return hit.0
    }
}
