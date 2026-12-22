// Gesten-Regeln ohne Oberfläche (Zeiten in Sekunden, Wege in Punkten)

/// Tippmuster: 2× schnell – Pause – 2× schnell – Pause – 2× schnell
public struct SecretPattern: Sendable {
    static let fast = 0.4
    static let pauseMax = 1.5

    private var times: [Double] = []

    public init() {}

    /// Merkt sich einen Tipp. true = Muster vollständig.
    public mutating func tap(at time: Double) -> Bool {
        times = (times + [time]).suffix(6)
        guard Self.matches(times) else { return false }
        times = []
        return true
    }

    public static func matches(_ times: [Double]) -> Bool {
        guard times.count >= 6 else { return false }
        let t = Array(times.suffix(6))
        let gaps = zip(t.dropFirst(), t).map { $0 - $1 }
        // auf ganze Millisekunden gerundet, damit die Grenzwerte exakt gelten
        let ms = gaps.map { ($0 * 1000).rounded() }
        return zip(ms.indices, ms).allSatisfy { i, gap in
            i.isMultiple(of: 2) ? gap < fast * 1000 : gap >= fast * 1000 && gap <= pauseMax * 1000
        }
    }
}

/// „Zwei Finger, dreimal tippen“ irgendwo auf dem Bildschirm
public struct TwoFingerTripleTap: Sendable {
    private var taps: [Double] = []
    private var maxTouches = 0
    private var downAt = 0.0

    public init() {}

    public mutating func touchesBegan(count: Int, at time: Double) {
        if maxTouches == 0 { downAt = time }
        maxTouches = max(maxTouches, count)
    }

    /// `remaining`: Finger, die noch auf dem Bildschirm liegen. true = Geste erkannt.
    public mutating func touchesEnded(remaining: Int, at time: Double) -> Bool {
        guard remaining == 0 else { return false }
        defer { maxTouches = 0 }
        guard maxTouches == 2 && time - downAt < 0.4 else {
            taps = []
            return false
        }
        taps = taps.filter { time - $0 < 1.3 } + [time]
        guard taps.count >= 3 else { return false }
        taps = []
        return true
    }
}

/// Karte beim Verteilen: Was passiert beim Loslassen?
public enum CardRelease: Sendable, Equatable {
    case up, down

    /// Ab dieser Geschwindigkeit (Punkte/s) gilt ein Wisch als Schnippen
    static let flickSpeed = 500.0

    /// Antippen hebt die Karte an bzw. legt sie hin; nach oben geschnippt bleibt sie oben, sonst fällt sie zurück.
    public static func decide(moved: Bool, lifted: Bool, velocity: Double) -> CardRelease {
        if !moved { return lifted ? .down : .up }
        return velocity < -flickSpeed ? .up : .down
    }
}

/// Geschwindigkeit eines Fingers beim Loslassen, gemittelt über die letzten 100 ms
public struct FlickMeter: Sendable {
    static let window = 0.1

    private var samples: [(y: Double, t: Double)] = []

    public init() {}

    public mutating func add(_ y: Double, at time: Double) {
        samples.append((y, time))
        while samples.count > 2, time - samples[0].t > Self.window { samples.removeFirst() }
    }

    /// Punkte/s, negativ = nach oben. Hat der Finger zuletzt geruht, ist sie 0.
    public func velocity(at time: Double) -> Double {
        guard samples.count >= 2, let last = samples.last, time - last.t <= Self.window,
            let first = samples.first(where: { last.t - $0.t <= Self.window }), last.t > first.t
        else { return 0 }
        return (last.y - first.y) / (last.t - first.t)
    }
}
