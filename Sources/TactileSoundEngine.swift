import Foundation
import AVFoundation

enum TactileSoundKind: CaseIterable {
    case toggleOn      // Crisp micro-switch snap ON
    case toggleOff     // Warmer damped micro-switch return OFF
    case keyPress      // Mechanical keycap thock + contact click
    case segmentClick  // Tight precision detent tick
    case sliderTick    // Subtle stepped potentiometer tick
    case softTap       // Muted tactile confirm tap
}

/// Low-latency procedural mechanical switch sound synthesizer.
/// Generates physically-modeled transient PCM WAV buffers in memory and plays
/// them via a polyphonic round-robin pool of pre-warmed AVAudioPlayers.
final class TactileSoundEngine {
    static let shared = TactileSoundEngine()

    private let sampleRate: Double = 44_100
    private let voicesPerKind = 3
    private var pools: [TactileSoundKind: [AVAudioPlayer]] = [:]
    private var nextVoiceIndex: [TactileSoundKind: Int] = [:]
    private var lastSliderTickTime: CFAbsoluteTime = 0
    private var isPrepared = false

    private init() {}

    func prewarmIfNeeded() {
        guard !isPrepared else { return }
        isPrepared = true
        for kind in TactileSoundKind.allCases {
            let wav = synthesizeWAV(for: kind)
            var players: [AVAudioPlayer] = []
            for _ in 0..<voicesPerKind {
                if let p = try? AVAudioPlayer(data: wav) {
                    p.volume = gain(for: kind)
                    p.prepareToPlay()
                    players.append(p)
                }
            }
            pools[kind] = players
            nextVoiceIndex[kind] = 0
        }
    }

    func play(_ kind: TactileSoundKind, force: Bool = false) {
        if !force && !AppState.shared.enableKeySound {
            return
        }
        if kind == .sliderTick {
            let now = CFAbsoluteTimeGetCurrent()
            if now - lastSliderTickTime < 0.038 { return }
            lastSliderTickTime = now
        }

        prewarmIfNeeded()
        guard let players = pools[kind], !players.isEmpty else { return }
        let idx = nextVoiceIndex[kind] ?? 0
        nextVoiceIndex[kind] = (idx + 1) % players.count

        let player = players[idx]
        player.currentTime = 0
        player.volume = gain(for: kind)
        player.play()
    }

    private func gain(for kind: TactileSoundKind) -> Float {
        switch kind {
        case .toggleOn:     return 0.62
        case .toggleOff:    return 0.56
        case .keyPress:     return 0.65
        case .segmentClick: return 0.48
        case .sliderTick:   return 0.28
        case .softTap:      return 0.42
        }
    }

    // MARK: - Physically-Inspired Mechanical Transient Synthesis

    private func synthesizeWAV(for kind: TactileSoundKind) -> Data {
        let samples: [Float]
        switch kind {
        case .toggleOn:
            samples = makeToggleOn()
        case .toggleOff:
            samples = makeToggleOff()
        case .keyPress:
            samples = makeKeyPress()
        case .segmentClick:
            samples = makeSegmentClick()
        case .sliderTick:
            samples = makeSliderTick()
        case .softTap:
            samples = makeSoftTap()
        }
        return encodePCM16WAV(samples: samples, sampleRate: Int(sampleRate))
    }

    /// Deterministic lightweight PRNG so sound timbre is consistent across runs.
    private struct SeededNoise {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let val = Double((state >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
            return val * 2.0 - 1.0
        }
    }

    /// Two-stage hardware micro-switch ON: brief pre-travel tick + crisp spring latch + hollow housing body.
    private func makeToggleOn() -> [Float] {
        let dur = 0.044
        let count = Int(sampleRate * dur)
        var out = [Float](repeating: 0, count: count)
        var rng = SeededNoise(state: 0xA1B2_C3D4_E5F6_0101)
        var lp: Double = 0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let noise = rng.next()
            lp = lp * 0.68 + noise * 0.32
            let hp = noise - lp

            var s = 0.0

            // Stage 1: pre-travel plastic slide tick (0..4ms)
            if t < 0.005 {
                let env = exp(-t / 0.0012)
                s += 0.20 * env * (sin(2 * .pi * 1750 * t) * 0.6 + hp * 0.4)
            }

            // Stage 2: crisp micro-switch latch snap starting at 5.5ms
            let t2 = t - 0.0055
            if t2 >= 0 {
                let attack = min(1.0, t2 / 0.00035)
                // Bright metallic leaf spring snap
                let snapEnv = attack * exp(-t2 / 0.0024)
                let snap = sin(2 * .pi * 2850 * t2) * 0.55
                         + sin(2 * .pi * 4650 * t2) * 0.30
                         + hp * 0.45

                // Solid ABS/aluminum housing thump
                let bodyEnv = attack * exp(-t2 / 0.0085)
                let bodyFreq = 320.0 + 180.0 * exp(-t2 / 0.003)
                let body = sin(2 * .pi * bodyFreq * t2) * 0.62
                         + sin(2 * .pi * 890 * t2) * 0.25 * exp(-t2 / 0.004)

                s += snapEnv * snap * 0.62 + bodyEnv * body * 0.52
            }

            // Soft limiter + tail fade
            let tail = t > (dur - 0.005) ? max(0, (dur - t) / 0.005) : 1.0
            out[i] = Float(tanh(s * 1.15) * tail)
        }
        return out
    }

    /// Damped micro-switch OFF: deeper pitch, slightly softer high-frequency snap.
    private func makeToggleOff() -> [Float] {
        let dur = 0.042
        let count = Int(sampleRate * dur)
        var out = [Float](repeating: 0, count: count)
        var rng = SeededNoise(state: 0xB3C4_D5E6_F708_0202)
        var lp: Double = 0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let noise = rng.next()
            lp = lp * 0.78 + noise * 0.22
            let bp = (noise - lp) * 0.6 + lp * 0.4

            var s = 0.0
            let attack = min(1.0, t / 0.00045)

            // Primary muted latch release
            let clickEnv = attack * exp(-t / 0.0026)
            let click = sin(2 * .pi * 1680 * t) * 0.50
                      + sin(2 * .pi * 2950 * t) * 0.22
                      + bp * 0.36

            // Deeper hollow housing thud
            let bodyEnv = attack * exp(-t / 0.0095)
            let bodyFreq = 235.0 + 110.0 * exp(-t / 0.0035)
            let body = sin(2 * .pi * bodyFreq * t) * 0.68
                     + sin(2 * .pi * 620 * t) * 0.24 * exp(-t / 0.0045)

            s += clickEnv * click * 0.54 + bodyEnv * body * 0.56

            // Subtle secondary settle bounce at 11ms
            let t2 = t - 0.011
            if t2 >= 0 {
                let env2 = exp(-t2 / 0.0022)
                s += 0.14 * env2 * (sin(2 * .pi * 1240 * t2) * 0.6 + lp * 0.4)
            }

            let tail = t > (dur - 0.005) ? max(0, (dur - t) / 0.005) : 1.0
            out[i] = Float(tanh(s * 1.15) * tail)
        }
        return out
    }

    /// Mechanical tactile keycap press ("thock"): crisp top-out click + resonant PBT keycap body.
    private func makeKeyPress() -> [Float] {
        let dur = 0.052
        let count = Int(sampleRate * dur)
        var out = [Float](repeating: 0, count: count)
        var rng = SeededNoise(state: 0xC5D6_E7F8_091A_0303)
        var lp: Double = 0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let noise = rng.next()
            lp = lp * 0.72 + noise * 0.28
            let hp = noise - lp

            let attack = min(1.0, t / 0.0003)

            // Crisp keycap impact transient
            let topEnv = attack * exp(-t / 0.0018)
            let top = sin(2 * .pi * 3150 * t) * 0.45
                    + sin(2 * .pi * 5100 * t) * 0.20
                    + hp * 0.50

            // Deep PBT "thock" cavity resonance
            let thockEnv = attack * exp(-t / 0.0115)
            let f0 = 190.0 + 145.0 * exp(-t / 0.0038)
            let thock = sin(2 * .pi * f0 * t) * 0.72
                      + sin(2 * .pi * 540 * t) * 0.30 * exp(-t / 0.0055)
                      + sin(2 * .pi * 1120 * t) * 0.18 * exp(-t / 0.0035)

            var s = topEnv * top * 0.58 + thockEnv * thock * 0.62

            // Subtle switch rebound click at 18ms
            let t2 = t - 0.018
            if t2 >= 0 {
                let rebEnv = exp(-t2 / 0.0024)
                s += 0.15 * rebEnv * (sin(2 * .pi * 2300 * t2) * 0.5 + hp * 0.35 + sin(2 * .pi * 410 * t2) * 0.35)
            }

            let tail = t > (dur - 0.006) ? max(0, (dur - t) / 0.006) : 1.0
            out[i] = Float(tanh(s * 1.18) * tail)
        }
        return out
    }

    /// Tight precision rotary/segment detent click.
    private func makeSegmentClick() -> [Float] {
        let dur = 0.026
        let count = Int(sampleRate * dur)
        var out = [Float](repeating: 0, count: count)
        var rng = SeededNoise(state: 0xD7E8_F90A_1B2C_0404)
        var lp: Double = 0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let noise = rng.next()
            lp = lp * 0.65 + noise * 0.35
            let hp = noise - lp

            let attack = min(1.0, t / 0.00025)
            let envHigh = attack * exp(-t / 0.0017)
            let envBody = attack * exp(-t / 0.0050)

            let s = envHigh * (sin(2 * .pi * 2550 * t) * 0.52 + hp * 0.42) * 0.62
                  + envBody * (sin(2 * .pi * 490 * t) * 0.58 + sin(2 * .pi * 1080 * t) * 0.22) * 0.46

            let tail = t > (dur - 0.004) ? max(0, (dur - t) / 0.004) : 1.0
            out[i] = Float(tanh(s * 1.1) * tail)
        }
        return out
    }

    /// Ultra-short micro-detent tick for stepped volume faders.
    private func makeSliderTick() -> [Float] {
        let dur = 0.015
        let count = Int(sampleRate * dur)
        var out = [Float](repeating: 0, count: count)
        var rng = SeededNoise(state: 0xE9FA_0B1C_2D3E_0505)
        var lp: Double = 0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let noise = rng.next()
            lp = lp * 0.70 + noise * 0.30
            let hp = noise - lp

            let attack = min(1.0, t / 0.0002)
            let env = attack * exp(-t / 0.0014)
            let body = attack * exp(-t / 0.0032)
            let s = env * (sin(2 * .pi * 2900 * t) * 0.45 + hp * 0.35) * 0.52
                  + body * sin(2 * .pi * 640 * t) * 0.34

            let tail = t > (dur - 0.003) ? max(0, (dur - t) / 0.003) : 1.0
            out[i] = Float(tanh(s) * tail)
        }
        return out
    }

    /// Gentle muted tap for secondary footer buttons & pickers.
    private func makeSoftTap() -> [Float] {
        let dur = 0.028
        let count = Int(sampleRate * dur)
        var out = [Float](repeating: 0, count: count)
        var rng = SeededNoise(state: 0xFB0C_1D2E_3F40_0606)
        var lp: Double = 0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let noise = rng.next()
            lp = lp * 0.80 + noise * 0.20

            let attack = min(1.0, t / 0.0004)
            let env = attack * exp(-t / 0.0055)
            let s = env * (sin(2 * .pi * 380 * t) * 0.55 + sin(2 * .pi * 1350 * t) * 0.24 * exp(-t / 0.0022) + lp * 0.22)

            let tail = t > (dur - 0.004) ? max(0, (dur - t) / 0.004) : 1.0
            out[i] = Float(tanh(s) * tail)
        }
        return out
    }

    // MARK: - Minimal RIFF/WAV Encoder (16-bit PCM Mono)

    private func encodePCM16WAV(samples: [Float], sampleRate: Int) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataSize = UInt32(samples.count * 2)
        let chunkSize = 36 + dataSize

        var data = Data(capacity: Int(44 + dataSize))
        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        appendLE(&data, chunkSize)
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        appendLE(&data, UInt32(16))                       // PCM fmt chunk size
        appendLE(&data, UInt16(1))                        // AudioFormat = 1 (PCM)
        appendLE(&data, numChannels)
        appendLE(&data, UInt32(sampleRate))
        appendLE(&data, byteRate)
        appendLE(&data, blockAlign)
        appendLE(&data, bitsPerSample)
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        appendLE(&data, dataSize)

        for sample in samples {
            let clamped = max(-1.0, min(1.0, sample))
            let int16Val = Int16(clamped * 32767.0)
            appendLE(&data, int16Val)
        }
        return data
    }

    private func appendLE<T: FixedWidthInteger>(_ data: inout Data, _ value: T) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}
