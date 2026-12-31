import Foundation

/// A little chiptune and the sound effects, all made from scratch
struct Sound {
    enum Wave { case square, triangle, noise }

    static let rate = 44100.0
    private var samples: [Float]
    private var noise = Cast.Dice()

    init(seconds: Double) {
        samples = Array(repeating: 0, count: Int(seconds * Self.rate))
    }

    // midi numbers, 60 is middle c
    static func pitch(_ note: Int) -> Double { 440 * pow(2, Double(note - 69) / 12) }

    mutating func play(
        _ wave: Wave, _ frequency: Double, at start: Double, for length: Double, volume: Double, slideTo end: Double? = nil
    ) {
        let first = Int(start * Self.rate), count = Int(length * Self.rate)
        var phase = 0.0, held = 0.0
        for index in 0..<count where first + index < samples.count {
            let along = Double(index) / Double(count)
            phase += (frequency + ((end ?? frequency) - frequency) * along) / Self.rate
            if phase >= 1 {
                phase -= 1
                held = Double(noise.next() % 2000) / 1000 - 1
            }
            let value = switch wave {
            case .square: phase < 0.25 ? 0.75 : -0.25
            case .triangle: 4 * abs(phase - 0.5) - 1
            case .noise: held
            }
            // the first few samples fade in, otherwise every note clicks
            let level = min(1, Double(index) / 90) * (1 - along) * (1 - along * 0.4)
            samples[first + index] += Float(value * level * volume)
        }
    }

    mutating func music(from start: Double, full: Double, calm: Double, end: Double) {
        let chords = [[60, 64, 67, 71], [57, 60, 64, 67], [53, 57, 60, 64], [55, 59, 62, 65]]
        let tune: [Int?] = [
            76, nil, 79, nil, nil, 76, 74, nil, 72, nil, 76, nil, 74, nil, nil, nil,
            69, nil, 72, nil, nil, 76, 74, nil, 74, nil, 71, nil, 67, nil, nil, nil,
        ]
        let eighth = 0.25
        for step in 0..<Int((end - start) / eighth) {
            let at = start + Double(step) * eighth
            let chord = chords[step / 8 % 4]
            let quiet = at < full || at >= calm
            if !quiet || step.isMultiple(of: 2) {
                let note = chord[[0, 1, 2, 3, 2, 1, 2, 3][step % 8]]
                play(quiet ? .triangle : .square, Self.pitch(note), at: at, for: quiet ? 0.6 : 0.22, volume: quiet ? 0.12 : 0.07)
            }
            guard !quiet else { continue }
            if [0, 3, 4, 6].contains(step % 8) {
                play(.triangle, Self.pitch(chord[0] - 24 + (step % 8 == 6 ? 7 : 0)), at: at, for: 0.24, volume: 0.3)
            }
            if step.isMultiple(of: 4) { play(.triangle, 130, at: at, for: 0.12, volume: 0.4, slideTo: 40) }
            if step % 4 == 2 { play(.noise, 9000, at: at, for: 0.09, volume: 0.07) }
            play(.noise, 20000, at: at + eighth / 2, for: 0.03, volume: 0.035)
            if let note = tune[step % 32], at > full + 7.9 {
                play(.square, Self.pitch(note), at: at, for: 0.4, volume: 0.06)
            }
        }
    }

    func write(to file: URL) throws {
        let loudest = samples.lazy.map(abs).max() ?? 1
        var data = Data("RIFF".utf8)
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let size = UInt32(samples.count * 2)
        add(36 + size)
        data.append(Data("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(Self.rate)); add(UInt32(Self.rate) * 2); add(UInt16(2)); add(UInt16(16))
        data.append(Data("data".utf8))
        add(size)
        let fade = Self.rate * 1.2
        for (index, sample) in samples.enumerated() {
            let out = min(1, Double(samples.count - index) / fade)
            add(Int16(Double(sample / loudest) * out * 26000))
        }
        try data.write(to: file)
    }
}
