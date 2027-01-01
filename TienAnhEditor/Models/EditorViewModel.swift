import Foundation
import AVFoundation
import SwiftUI
import Combine

final class EditorViewModel: ObservableObject {
    @Published var clips: [Clip] = []
    @Published var texts: [TextOverlay] = []
    @Published var playhead: Double = 0
    @Published var isPlaying = false
    @Published var selectedType: SelType = .none
    @Published var selectedClipID: UUID?
    @Published var selectedTextID: UUID?
    @Published var beats: [Double] = []
    @Published var bpm: Double = 0
    @Published var aspect: Aspect = .portrait { didSet { if aspect != oldValue { rebuildAndSeek() } } }
    @Published var bgmURL: URL?
    @Published var bgmVolume: Double = 0.7 { didSet { refreshAudioMix() } }
    @Published var exporting = false
    @Published var exportMessage: String?

    let player = AVPlayer()
    let renderBox = RenderBox(RenderSnapshot(clips: [], texts: []))
    private var timeObserver: Any?
    private var previewAudioInfo: [(AVMutableCompositionTrack, UUID)] = []
    private var previewBgmTrack: AVMutableCompositionTrack?

    enum SelType { case none, clip, text }

    enum Aspect: String, CaseIterable, Identifiable {
        case portrait, landscape, square
        var id: String { rawValue }
        var size: CGSize {
            switch self {
            case .portrait: return CGSize(width: 720, height: 1280)
            case .landscape: return CGSize(width: 1280, height: 720)
            case .square: return CGSize(width: 1080, height: 1080)
            }
        }
        var title: String {
            switch self {
            case .portrait: return "9:16"
            case .landscape: return "16:9"
            case .square: return "1:1"
            }
        }
    }

    struct BuiltProject {
        let composition: AVMutableComposition
        let videoComposition: AVVideoComposition
        let audioMix: AVAudioMix
        let audioInfo: [(AVMutableCompositionTrack, UUID)]
        let bgmTrack: AVMutableCompositionTrack?
    }

    init() {
        player.actionAtItemEnd = .pause
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1.0 / 30.0, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self else { return }
            if self.isPlaying {
                let t = time.seconds
                guard t.isFinite else { return }
                let total = self.totalDuration
                if t >= total - 0.01 {
                    self.pause()
                    self.playhead = total
                } else {
                    self.playhead = t
                }
            }
        }
    }

    deinit {
        if let o = timeObserver { player.removeTimeObserver(o) }
    }

    var renderSize: CGSize { aspect.size }

    var totalDuration: Double {
        var d = 0.0
        for c in clips { d = max(d, c.startTime + c.clipLength) }
        for tx in texts { d = max(d, tx.end) }
        return d
    }

    func clipAt(_ t: Double) -> Clip? {
        clips.first { t >= $0.startTime && t < $0.startTime + $0.clipLength }
    }

    func selectedClip() -> Clip? {
        guard selectedType == .clip, let id = selectedClipID else { return nil }
        return clips.first { $0.id == id }
    }

    func selectedText() -> TextOverlay? {
        guard selectedType == .text, let id = selectedTextID else { return nil }
        return texts.first { $0.id == id }
    }

    func syncState() {
        let cs = clips.map { $0.state() }
        let ts = texts.map { $0.state() }
        renderBox.set(RenderSnapshot(clips: cs, texts: ts))
    }

    func touch() {
        syncState()
        objectWillChange.send()
        if !isPlaying { refreshPreview() }
    }

    func refreshPreview() {
        guard player.currentItem != nil else { return }
        let t = CMTime(seconds: max(0, min(playhead, totalDuration)), preferredTimescale: 600)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func seek(to t: Double) {
        let clamped = max(0, min(t, totalDuration))
        playhead = clamped
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func play() {
        if totalDuration <= 0.01 { return }
        if playhead >= totalDuration - 0.02 { seek(to: 0) }
        isPlaying = true
        player.play()
    }

    func pause() {
        isPlaying = false
        player.pause()
    }

    // MARK: import

    func addClip(url: URL, name: String) {
        let asset = AVURLAsset(url: url)
        asset.loadValuesAsynchronously(forKeys: ["duration"]) { [weak self] in
            var d = asset.duration.seconds
            if !d.isFinite || d <= 0 { d = 5 }
            DispatchQueue.main.async {
                self?.finishAddClip(url: url, asset: asset, duration: d, name: name)
            }
        }
    }

    private func finishAddClip(url: URL, asset: AVAsset, duration: Double, name: String) {
        let clip = Clip(url: url, asset: asset, duration: duration, name: name)
        clip.startTime = clips.reduce(0) { max($0, $1.startTime + $1.clipLength) }
        clips.append(clip)
        selectedType = .clip
        selectedClipID = clip.id
        playhead = clip.startTime
        rebuildAndSeek()
        touch()
    }

    func setBGM(url: URL) {
        bgmURL = url
        rebuildAndSeek()
        touch()
    }

    func clearBGM() {
        bgmURL = nil
        rebuildAndSeek()
        touch()
    }

    // MARK: composition

    func rebuildAndSeek() {
        syncState()
        guard let project = buildProject(live: true, frozen: nil) else { return }
        previewAudioInfo = project.audioInfo
        previewBgmTrack = project.bgmTrack
        let item = AVPlayerItem(asset: project.composition)
        item.videoComposition = project.videoComposition
        item.audioMix = project.audioMix
        player.replaceCurrentItem(with: item)
        let t = max(0, min(playhead, totalDuration))
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
        if isPlaying { player.play() }
    }

    func refreshAudioMix() {
        guard let item = player.currentItem else { return }
        item.audioMix = makeAudioMix(info: previewAudioInfo, bgm: previewBgmTrack)
    }

    private func makeAudioMix(info: [(AVMutableCompositionTrack, UUID)], bgm: AVMutableCompositionTrack?) -> AVAudioMix {
        let mix = AVMutableAudioMix()
        var params: [AVAudioMixInputParameters] = []
        for (track, id) in info {
            let p = AVMutableAudioMixInputParameters(track: track)
            let vol = clips.first(where: { $0.id == id })?.volume ?? 1
            p.setVolume(Float(vol), at: .zero)
            params.append(p)
        }
        if let bgm = bgm {
            let p = AVMutableAudioMixInputParameters(track: bgm)
            p.setVolume(Float(bgmVolume), at: .zero)
            params.append(p)
        }
        mix.inputParameters = params
        return mix
    }

    func buildProject(live: Bool, frozen: RenderSnapshot?) -> BuiltProject? {
        let comp = AVMutableComposition()
        guard let vTrack = comp.addMutableTrack(withMediaType: .video,
                                                preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        var info: [(AVMutableCompositionTrack, UUID)] = []

        for clip in clips.sorted(by: { $0.startTime < $1.startTime }) {
            let start = CMTime(seconds: clip.startTime, preferredTimescale: 600)
            let range = CMTimeRange(start: CMTime(seconds: clip.inPoint, preferredTimescale: 600),
                                    end: CMTime(seconds: clip.outPoint, preferredTimescale: 600))
            guard range.duration.seconds > 0.01 else { continue }
            if let srcV = clip.asset.tracks(withMediaType: .video).first {
                try? vTrack.insertTimeRange(range, of: srcV, at: start)
                let inserted = CMTimeRange(start: start, duration: range.duration)
                let target = CMTime(seconds: clip.clipLength, preferredTimescale: 600)
                vTrack.scaleTimeRange(inserted, toDuration: target)
            }
            if let srcA = clip.asset.tracks(withMediaType: .audio).first,
               let aTrack = comp.addMutableTrack(withMediaType: .audio,
                                                 preferredTrackID: kCMPersistentTrackID_Invalid) {
                try? aTrack.insertTimeRange(range, of: srcA, at: start)
                let inserted = CMTimeRange(start: start, duration: range.duration)
                let target = CMTime(seconds: clip.clipLength, preferredTimescale: 600)
                aTrack.scaleTimeRange(inserted, toDuration: target)
                info.append((aTrack, clip.id))
            }
        }

        var bgmTrack: AVMutableCompositionTrack?
        if let bgmURL = bgmURL {
            let asset = AVURLAsset(url: bgmURL)
            if let srcA = asset.tracks(withMediaType: .audio).first {
                let total = totalDuration
                let d = min(asset.duration.seconds, total)
                if d > 0.05,
                   let t = comp.addMutableTrack(withMediaType: .audio,
                                                preferredTrackID: kCMPersistentTrackID_Invalid) {
                    try? t.insertTimeRange(CMTimeRange(start: .zero,
                                                       duration: CMTime(seconds: d, preferredTimescale: 600)),
                                           of: srcA, at: .zero)
                    bgmTrack = t
                }
            }
        }

        let size = renderSize
        let vc: AVVideoComposition
        if live {
            vc = AVVideoComposition(asset: comp) { [weak self] req in
                guard let self else { req.finish(with: req.sourceImage, context: nil); return }
                let snap = self.renderBox.get()
                let out = renderComposite(snapshot: snap,
                                          time: req.compositionTime.seconds,
                                          source: req.sourceImage,
                                          renderSize: size)
                req.finish(with: out, context: nil)
            }
        } else {
            let snap = frozen ?? renderBox.get()
            vc = AVVideoComposition(asset: comp) { req in
                let out = renderComposite(snapshot: snap,
                                          time: req.compositionTime.seconds,
                                          source: req.sourceImage,
                                          renderSize: size)
                req.finish(with: out, context: nil)
            }
        }
        vc.renderSize = size
        vc.frameDuration = CMTime(value: 1, timescale: 30)

        let mix = makeAudioMix(info: info, bgm: bgmTrack)
        return BuiltProject(composition: comp, videoComposition: vc, audioMix: mix,
                            audioInfo: info, bgmTrack: bgmTrack)
    }

    // MARK: editing

    func splitAt(time t: Double) {
        guard let clip = clipAt(t) else { return }
        let local = t - clip.startTime
        guard local > 0.06, local < clip.clipLength - 0.06 else { return }
        let cutContent = clip.inPoint + local * clip.speed
        let second = Clip(url: clip.url, asset: clip.asset, duration: clip.duration, name: clip.name)
        second.inPoint = cutContent
        second.outPoint = clip.outPoint
        second.speed = clip.speed
        second.startTime = t
        second.filter = clip.filter
        second.filterAmount = clip.filterAmount
        second.volume = clip.volume
        second.x = clip.x; second.y = clip.y; second.scale = clip.scale
        second.rotation = clip.rotation; second.opacity = clip.opacity
        clip.outPoint = cutContent
        clips.append(second)
        clips.sort { $0.startTime < $1.startTime }
    }

    func splitAtPlayhead() {
        splitAt(time: playhead)
        rebuildAndSeek()
        touch()
    }

    func deleteSelected() {
        switch selectedType {
        case .clip:
            if let id = selectedClipID { clips.removeAll { $0.id == id } }
            selectedClipID = nil
        case .text:
            if let id = selectedTextID { texts.removeAll { $0.id == id } }
            selectedTextID = nil
        case .none: break
        }
        selectedType = .none
        rebuildAndSeek()
        touch()
    }

    func addText() {
        let tx = TextOverlay(text: "Chữ mới", start: playhead)
        texts.append(tx)
        selectedType = .text
        selectedTextID = tx.id
        touch()
    }

    // MARK: beats

    func analyzeBeats() {
        let clip = selectedClip() ?? clips.first
        if let clip = clip {
            AudioManager.shared.detectBeat(for: clip.url) { [weak self] bpm, times in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.bpm = bpm
                    self.beats = times.compactMap { t in
                        let local = (t - clip.inPoint) / max(0.05, clip.speed)
                        guard local >= 0 && local <= clip.clipLength else { return nil }
                        return clip.startTime + local
                    }
                    self.objectWillChange.send()
                }
            }
        } else if let bgmURL = bgmURL {
            AudioManager.shared.detectBeat(for: bgmURL) { [weak self] bpm, times in
                DispatchQueue.main.async {
                    self?.bpm = bpm
                    self?.beats = times
                    self?.objectWillChange.send()
                }
            }
        }
    }

    func cutAtBeats() {
        guard let clip = selectedClip() ?? clips.first else { return }
        let end = clip.startTime + clip.clipLength
        let points = beats.filter { $0 > clip.startTime + 0.08 && $0 < end - 0.08 }.sorted()
        for p in points { splitAt(time: p) }
        rebuildAndSeek()
        touch()
    }

    func beatZoomPulse() {
        guard let clip = selectedClip() ?? clips.first else { return }
        let base = clip.scale
        for b in beats {
            let local = b - clip.startTime
            guard local > 0.08, local < clip.clipLength - 0.2 else { continue }
            clip.addKeyframe("scale", at: local - 0.06, value: base)
            clip.addKeyframe("scale", at: local, value: base * 1.08)
            clip.addKeyframe("scale", at: local + 0.14, value: base)
        }
        touch()
    }

    // MARK: export

    func exportVideo(completion: @escaping (Result<URL, Error>) -> Void) {
        syncState()
        let snap = renderBox.get()
        guard let project = buildProject(live: false, frozen: snap) else {
            completion(.failure(NSError(domain: "export", code: 1,
                                        userInfo: [NSLocalizedDescriptionKey: "Không dựng được composition"])))
            return
        }
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("tienanh_\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: out)
        guard let session = AVAssetExportSession(asset: project.composition,
                                                 presetName: AVAssetExportPresetHighestQuality) else {
            completion(.failure(NSError(domain: "export", code: 2,
                                        userInfo: [NSLocalizedDescriptionKey: "Không tạo được export session"])))
            return
        }
        session.videoComposition = project.videoComposition
        session.audioMix = project.audioMix
        session.outputURL = out
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        exporting = true
        session.exportAsynchronously { [weak self] in
            DispatchQueue.main.async {
                self?.exporting = false
                switch session.status {
                case .completed:
                    completion(.success(out))
                case .failed:
                    completion(.failure(session.error ?? NSError(domain: "export", code: 3)))
                case .cancelled:
                    completion(.failure(NSError(domain: "export", code: 4)))
                default:
                    completion(.failure(NSError(domain: "export", code: 5)))
                }
            }
        }
    }

    func exportAudio(completion: @escaping (Result<URL, Error>) -> Void) {
        let comp = AVMutableComposition()
        var info: [(AVMutableCompositionTrack, UUID)] = []
        for clip in clips.sorted(by: { $0.startTime < $1.startTime }) {
            guard let srcA = clip.asset.tracks(withMediaType: .audio).first else { continue }
            let start = CMTime(seconds: clip.startTime, preferredTimescale: 600)
            let range = CMTimeRange(start: CMTime(seconds: clip.inPoint, preferredTimescale: 600),
                                    end: CMTime(seconds: clip.outPoint, preferredTimescale: 600))
            guard range.duration.seconds > 0.01,
                  let aTrack = comp.addMutableTrack(withMediaType: .audio,
                                                    preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            try? aTrack.insertTimeRange(range, of: srcA, at: start)
            aTrack.scaleTimeRange(CMTimeRange(start: start, duration: range.duration),
                                  toDuration: CMTime(seconds: clip.clipLength, preferredTimescale: 600))
            info.append((aTrack, clip.id))
        }
        var bgmTrack: AVMutableCompositionTrack?
        if let bgmURL = bgmURL {
            let asset = AVURLAsset(url: bgmURL)
            if let srcA = asset.tracks(withMediaType: .audio).first {
                let total = totalDuration
                let d = min(asset.duration.seconds, total)
                if d > 0.05,
                   let t = comp.addMutableTrack(withMediaType: .audio,
                                                preferredTrackID: kCMPersistentTrackID_Invalid) {
                    try? t.insertTimeRange(CMTimeRange(start: .zero,
                                                       duration: CMTime(seconds: d, preferredTimescale: 600)),
                                           of: srcA, at: .zero)
                    bgmTrack = t
                }
            }
        }
        let mix = makeAudioMix(info: info, bgm: bgmTrack)
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("tienanh_audio_\(Int(Date().timeIntervalSince1970)).m4a")
        try? FileManager.default.removeItem(at: out)
        guard let session = AVAssetExportSession(asset: comp,
                                                 presetName: AVAssetExportPresetAppleM4A) else {
            completion(.failure(NSError(domain: "audio", code: 1)))
            return
        }
        session.outputURL = out
        session.outputFileType = .m4a
        session.audioMix = mix
        session.exportAsynchronously {
            DispatchQueue.main.async {
                if session.status == .completed {
                    completion(.success(out))
                } else {
                    completion(.failure(session.error ?? NSError(domain: "audio", code: 2)))
                }
            }
        }
    }
}
