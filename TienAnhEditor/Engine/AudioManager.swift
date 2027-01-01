import Foundation
import AVFoundation

final class AudioManager {
    static let shared = AudioManager()
    private init() {}

    func detectBeat(for url: URL, completion: @escaping (Double, [Double]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let asset = AVURLAsset(url: url)
            guard let track = asset.tracks(withMediaType: .audio).first,
                  let reader = try? AVAssetReader(asset: asset) else {
                DispatchQueue.main.async { completion(0, []) }
                return
            }
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 22050,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false
            ]
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
            output.alwaysCopiesSampleData = false
            if reader.canAdd(output) { reader.add(output) }
            reader.startReading()

            var samples: [Float] = []
            while reader.status == .reading, let sb = output.copyNextSampleBuffer() {
                if let block = CMSampleBufferGetDataBuffer(sb) {
                    var length = 0
                    var ptr: UnsafeMutablePointer<Int8>?
                    CMBlockBufferGetDataPointer(block, atOffset: 0,
                                                lengthAtOffsetOut: nil,
                                                totalLengthOut: &length,
                                                dataPointerOut: &ptr)
                    if let p = ptr {
                        let count = length / MemoryLayout<Int16>.size
                        p.withMemoryRebound(to: Int16.self, capacity: count) { int16Ptr in
                            samples.reserveCapacity(samples.count + count)
                            for i in 0..<count {
                                samples.append(Float(int16Ptr[i]) / 32768.0)
                            }
                        }
                    }
                }
                CMSampleBufferInvalidate(sb)
            }

            let sr = 22050.0
            let hop = 512
            let frames = samples.count / hop
            guard frames > 64 else {
                DispatchQueue.main.async { completion(0, []) }
                return
            }
            var energy = [Float](repeating: 0, count: frames)
            for i in 0..<frames {
                var sum: Float = 0
                let base = i * hop
                for j in 0..<hop {
                    let s = samples[base + j]
                    sum += s * s
                }
                energy[i] = sqrt(sum / Float(hop))
            }
            var onset = [Float](repeating: 0, count: frames)
            for i in 1..<frames {
                onset[i] = max(0, energy[i] - energy[i - 1])
            }
            let envRate = sr / Double(hop)
            let minLag = max(1, Int(envRate * 60.0 / 200.0))
            let maxLag = min(frames - 1, Int(envRate * 60.0 / 60.0))
            guard maxLag > minLag else {
                DispatchQueue.main.async { completion(0, []) }
                return
            }
            var bestLag = minLag
            var best: Float = 0
            for lag in minLag...maxLag {
                var sum: Float = 0
                for i in 0..<(frames - lag) {
                    sum += onset[i] * onset[i + lag]
                }
                if sum > best {
                    best = sum
                    bestLag = lag
                }
            }
            let period = Double(bestLag) / envRate
            let bpm = period > 0 ? 60.0 / period : 0
            var times: [Double] = []
            var t = 0.0
            let duration = Double(samples.count) / sr
            while t < duration {
                times.append(t)
                t += max(period, 0.05)
            }
            DispatchQueue.main.async { completion(bpm, times) }
        }
    }

    func extractAudio(clip: Clip, completion: @escaping (URL?) -> Void) {
        let asset = AVURLAsset(url: clip.url)
        guard let session = AVAssetExportSession(asset: asset,
                                                 presetName: AVAssetExportPresetAppleM4A) else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("nhac_\(Int(Date().timeIntervalSince1970)).m4a")
        try? FileManager.default.removeItem(at: out)
        session.outputURL = out
        session.outputFileType = .m4a
        session.timeRange = CMTimeRange(
            start: CMTime(seconds: clip.inPoint, preferredTimescale: 600),
            end: CMTime(seconds: clip.outPoint, preferredTimescale: 600)
        )
        session.exportAsynchronously {
            DispatchQueue.main.async {
                completion(session.status == .completed ? out : nil)
            }
        }
    }
}
