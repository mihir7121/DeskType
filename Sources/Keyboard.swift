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

struct Keyboard: Equatable {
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

// Measure a short flex and reversal. Each hand can finish a tap in the
// same frame, but two fingers moving together on one hand compete.
struct TapDetector {
    private struct Stroke {
        let start: TimeInterval
        let palm: CGPoint
        var peak: CGFloat
        var target: CGPoint
    }

    private struct Track {
        var baseline: CGPoint
        var stroke: Stroke?
        var lastSeen: TimeInterval
        var lastTap: TimeInterval = -.infinity
    }

    private struct Hit {
        let id: Int
        let key: String
        let start: TimeInterval
        let strength: CGFloat
    }

    private var tracks: [Int: Track] = [:]
    private var lastHandTap: [Int: TimeInterval] = [:]
    private var lastSpace: TimeInterval = -.infinity
    var threshold: CGFloat = 0.2

    mutating func update(_ hands: [Hand], keyboard: Keyboard, now: TimeInterval) -> [String] {
        var hits: [Int: Hit] = [:]
        let pitch = keyboard.pitch
        for hand in hands {
            let side = hand.palm.x < keyboard.split ? 0 : 1
            let relative = hand.tips.mapValues { $0 - hand.palm }
            // An unstable knuckle shifts every relative fingertip together.
            // Remove the shared component without averaging away a single tap.
            let offsets = relative.compactMap { finger, point -> CGPoint? in
                guard let t = tracks[side * 5 + finger.rawValue],
                      now - t.lastSeen < 0.15, t.stroke == nil else { return nil }
                return point - t.baseline
            }
            var drift = CGPoint.zero
            if offsets.count >= 3 {
                let middle = offsets.count / 2
                drift = CGPoint(x: offsets.map(\.x).sorted()[middle], y: offsets.map(\.y).sorted()[middle])
            }

            for finger in Finger.allCases {
                guard let tip = hand.tips[finger], let point = relative[finger] else { continue }
                let id = side * 5 + finger.rawValue
                guard var track = tracks[id], now - track.lastSeen < 0.15 else {
                    tracks[id] = Track(baseline: point, lastSeen: now)
                    continue
                }
                track.lastSeen = now
                let thumb = finger == .thumb
                let trigger = thumb ? max(0.085, threshold * 0.64) : threshold
                let limit: CGFloat = thumb ? 1.1 : 1.65
                let delta = (point - drift).distance(track.baseline) / pitch
                let handAge = now - (lastHandTap[side] ?? -.infinity)
                if now - track.lastTap < 0.105 || handAge < 0.045 {
                    track.stroke = nil
                    track.baseline = point
                } else if var stroke = track.stroke {
                    let age = now - stroke.start
                    if age > 0.38 || delta > limit || hand.palm.distance(stroke.palm) > pitch * 0.6 {
                        track.stroke = nil
                        track.baseline = point
                    } else if delta <= stroke.peak * 0.66 {
                        // Thumbs only type space. Their natural resting positions
                        // rarely coincide with the center of the drawn spacebar.
                        let key = thumb ? "space" : keyboard.nearest(stroke.target)?.id
                        if age >= 0.015, let key, key != "space" || now - lastSpace >= 0.16 {
                            let hit = Hit(id: id, key: key, start: stroke.start, strength: stroke.peak)
                            if hit.strength > (hits[side]?.strength ?? 0) { hits[side] = hit }
                        }
                        track.stroke = nil
                        // Keep the resting baseline until the finger settles.
                    } else if delta > stroke.peak {
                        stroke.peak = delta
                        stroke.target = tip
                        track.stroke = stroke
                    }
                } else if delta >= trigger && delta < limit {
                    track.stroke = Stroke(start: now, palm: hand.palm, peak: delta, target: tip)
                } else {
                    let weight: CGFloat = delta >= limit ? 1 : 0.28
                    track.baseline.x += (point.x - track.baseline.x) * weight
                    track.baseline.y += (point.y - track.baseline.y) * weight
                }
                tracks[id] = track
            }
        }
        var keys: [String] = []
        for hit in hits.values.sorted(by: { ($0.start, $0.id) < ($1.start, $1.id) }) {
            let side = hit.id / 5
            lastHandTap[side] = now
            tracks[hit.id]?.lastTap = now
            // Cancel secondary motion even when the next frame is slow.
            for id in (side * 5)..<(side * 5 + 5) { tracks[id]?.stroke = nil }
            if hit.key == "space" {
                guard now - lastSpace >= 0.16 else { continue }
                lastSpace = now
            }
            keys.append(hit.key)
        }
        return keys
    }
}

private extension CGPoint {
    static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }
}
