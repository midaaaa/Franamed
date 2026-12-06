//
//  TicketSounds.swift
//  Franamed
//
//  Created by Claude on 22.11.2026.
//

import AVFoundation
import os

/// Short ticket sounds: a perforation tooth giving way, the ticket flying off, the ticket turning over.
///
/// Every file is decoded into memory once and played through a small pool of voices on one
/// `AVAudioEngine`, so a fast swipe can overlap several teeth with no start-up latency. Each play gets a
/// slightly different pitch and level, and successive teeth climb a little in pitch, so a run of them
/// sounds like paper giving way rather than one sample on repeat.
///
/// The files live in `Resources/Sounds` and can be swapped for any mono or stereo .caf/.wav with the
/// same name; extra variations (`_4`, `_5`…) are picked up automatically.
@MainActor
final class TicketSounds {
    static let shared = TicketSounds()

    enum Sound: String, CaseIterable {
        /// One tooth of the perforation tearing through.
        case tooth = "ticket_tooth"
        /// The ticket thrown off to the next mode or media type.
        case flight = "ticket_flight"
        /// The PvP ticket turning over.
        case flip = "ticket_flip"

        var voices: Int { self == .tooth ? 6 : 2 }
        var volume: Float {
            switch self {
            case .tooth: 0.8
            case .flight: 0.55
            case .flip: 0.5
            }
        }
    }

    private let engine = AVAudioEngine()
    private var buffers: [Sound: [AVAudioPCMBuffer]] = [:]
    private var voices: [Sound: [Voice]] = [:]
    private var nextVoice: [Sound: Int] = [:]
    private var toothRun = 0
    private var lastTooth: CFTimeInterval = 0
    private var isReady = false
    private var format: AVAudioFormat?
    private let log = Logger(subsystem: "Franamed", category: "TicketSounds")

    private struct Voice {
        let player: AVAudioPlayerNode
        let pitch: AVAudioUnitVarispeed
    }

    private init() {}

    /// Loads the files and starts the engine; call early so the first tear has no hitch.
    func prepare() {
        guard !isReady else { return }
        isReady = true
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        } catch {
            log.error("audio session: \(error.localizedDescription)")
        }
        // One fixed format for every buffer and connection: the mixer's own output format isn't
        // reliable before the engine runs (it can be 0 Hz on a device), and a buffer whose format
        // differs from its player's connection is a hard crash.
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1) else { return }
        self.format = format
        for sound in Sound.allCases {
            let loaded = Self.files(for: sound).compactMap { Self.load($0, format: format) }
                .filter { $0.format == format && $0.frameLength > 0 }
            guard !loaded.isEmpty else { continue }
            buffers[sound] = loaded
            voices[sound] = (0..<sound.voices).map { _ in
                let voice = Voice(player: AVAudioPlayerNode(), pitch: AVAudioUnitVarispeed())
                engine.attach(voice.player)
                engine.attach(voice.pitch)
                engine.connect(voice.player, to: voice.pitch, format: format)
                engine.connect(voice.pitch, to: engine.mainMixerNode, format: format)
                return voice
            }
        }
        engine.prepare()
        start()
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                               queue: .main) { _ in
            MainActor.assumeIsolated { TicketSounds.shared.start() }
        }
    }

    func play(_ sound: Sound) {
        prepare()
        guard let pool = voices[sound], let options = buffers[sound], !pool.isEmpty else { return }
        start()
        guard engine.isRunning else { return }

        var rate = Float.random(in: 0.96...1.04)
        var gain = sound.volume * Float.random(in: 0.88...1)
        if sound == .tooth {
            // A quick run of teeth climbs a few semitones; a pause starts the run over.
            let now = CACurrentMediaTime()
            toothRun = now - lastTooth < 0.18 ? min(toothRun + 1, 10) : 0
            lastTooth = now
            rate *= 1 + Float(toothRun) * 0.018
            gain *= 1 - Float(toothRun) * 0.025
        }

        let index = nextVoice[sound, default: 0]
        nextVoice[sound] = (index + 1) % pool.count
        let voice = pool[index]
        voice.player.stop()
        voice.pitch.rate = rate
        voice.player.volume = gain
        guard let buffer = options.randomElement(), buffer.format == format else { return }
        voice.player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        voice.player.play()
    }

    private func start() {
        guard !engine.isRunning, !voices.isEmpty else { return }
        do {
            try engine.start()
        } catch {
            log.error("engine: \(error.localizedDescription)")
        }
    }

    private static func files(for sound: Sound) -> [URL] {
        let bundle = Bundle.main
        var urls: [URL] = []
        for ext in ["caf", "wav"] {
            if let single = bundle.url(forResource: sound.rawValue, withExtension: ext) { urls.append(single) }
            for index in 1...9 {
                if let url = bundle.url(forResource: "\(sound.rawValue)_\(index)", withExtension: ext) { urls.append(url) }
            }
        }
        return urls
    }

    /// Reads a file and converts it to the mixer's format, so every voice shares one connection format.
    private static func load(_ url: URL, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url),
              let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: source)) != nil else { return nil }
        guard source.format != format else { return source }
        guard let converter = AVAudioConverter(from: source.format, to: format) else { return nil }
        let ratio = format.sampleRate / source.format.sampleRate
        guard let output = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(Double(source.frameLength) * ratio) + 64) else { return nil }
        var fed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if fed {
                status.pointee = .endOfStream
                return nil
            }
            fed = true
            status.pointee = .haveData
            return source
        }
        return error == nil ? output : nil
    }
}

/// The PvP ticket's sounds go through the same player.
typealias PvPSounds = TicketSounds
