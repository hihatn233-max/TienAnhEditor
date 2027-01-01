import Foundation
import AVFoundation
import CoreImage
import UIKit
import CoreText

struct Keyframe: Codable, Equatable {
    var time: Double
    var value: Double
}

func concat(_ A: CGAffineTransform, _ B: CGAffineTransform) -> CGAffineTransform {
    CGAffineTransform(
        a: A.a * B.a + A.c * B.b,
        b: A.b * B.a + A.d * B.b,
        c: A.a * B.c + A.c * B.d,
        d: A.b * B.c + A.d * B.d,
        tx: A.a * B.tx + A.c * B.ty + A.tx,
        ty: A.b * B.tx + A.d * B.ty + A.ty
    )
}

func sampleKeyframes(prop: String, base: Double, keyframes: [String: [Keyframe]], at t: Double) -> Double {
    guard let kfs = keyframes[prop], !kfs.isEmpty else { return base }
    let sorted = kfs.sorted { $0.time < $1.time }
    if t <= sorted[0].time { return sorted[0].value }
    if let last = sorted.last, t >= last.time { return last.value }
    for i in 0..<(sorted.count - 1) {
        let a = sorted[i], b = sorted[i + 1]
        if t >= a.time && t <= b.time {
            let u = (t - a.time) / max(1e-6, b.time - a.time)
            return a.value + (b.value - a.value) * u
        }
    }
    return base
}

enum FilterType: String, CaseIterable, Identifiable {
    case none, warm, cool, vivid, mono, vintage, dramatic, bright
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "Gốc"
        case .warm: return "Ấm"
        case .cool: return "Lạnh"
        case .vivid: return "Rực"
        case .mono: return "Đen trắng"
        case .vintage: return "Cổ"
        case .dramatic: return "Gắt"
        case .bright: return "Sáng"
        }
    }

    func apply(to image: CIImage, amount: Double) -> CIImage {
        let a = max(0, min(1, amount))
        switch self {
        case .none: return image
        case .warm:
            guard let f = CIFilter(name: "CITemperatureAndTint") else { return image }
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            f.setValue(CIVector(x: 6500 - 1500 * a, y: 0), forKey: "inputTargetNeutral")
            return f.outputImage ?? image
        case .cool:
            guard let f = CIFilter(name: "CITemperatureAndTint") else { return image }
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            f.setValue(CIVector(x: 6500 + 1500 * a, y: 0), forKey: "inputTargetNeutral")
            return f.outputImage ?? image
        case .vivid:
            guard let f = CIFilter(name: "CIColorControls") else { return image }
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(1.0 + 0.6 * a, forKey: kCIInputSaturationKey)
            f.setValue(1.0 + 0.2 * a, forKey: kCIInputContrastKey)
            return f.outputImage ?? image
        case .mono:
            guard let f = CIFilter(name: "CIColorControls") else { return image }
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(0.0, forKey: kCIInputSaturationKey)
            f.setValue(1.0 + 0.15 * a, forKey: kCIInputContrastKey)
            return f.outputImage ?? image
        case .vintage:
            guard let f = CIFilter(name: "CISepiaTone") else { return image }
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(0.6 * a, forKey: kCIInputIntensityKey)
            return f.outputImage ?? image
        case .dramatic:
            guard let f = CIFilter(name: "CIColorControls") else { return image }
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(1.0 + 0.3 * a, forKey: kCIInputContrastKey)
            f.setValue(1.0 - 0.1 * a, forKey: kCIInputBrightnessKey)
            return f.outputImage ?? image
        case .bright:
            guard let f = CIFilter(name: "CIColorControls") else { return image }
            f.setValue(image, forKey: kCIInputImageKey)
            f.setValue(1.0 + 0.35 * a, forKey: kCIInputBrightnessKey)
            return f.outputImage ?? image
        }
    }
}

protocol KFObject: AnyObject, ObservableObject {
    var keyframes: [String: [Keyframe]] { get set }
    func baseValue(_ prop: String) -> Double
    func setBase(_ prop: String, _ v: Double)
}

extension KFObject {
    func sampleValue(_ prop: String, at t: Double) -> Double {
        sampleKeyframes(prop: prop, base: baseValue(prop), keyframes: keyframes, at: t)
    }

    func setValue(_ v: Double, for prop: String, at t: Double) {
        if var kfs = keyframes[prop], !kfs.isEmpty {
            if let i = kfs.firstIndex(where: { abs($0.time - t) <= 0.025 }) {
                kfs[i].value = v
            } else {
                kfs.append(Keyframe(time: t, value: v))
                kfs.sort { $0.time < $1.time }
            }
            keyframes[prop] = kfs
        } else {
            setBase(prop, v)
        }
        objectWillChange.send()
    }

    func hasKF(_ prop: String, at t: Double) -> Bool {
        keyframes[prop]?.contains(where: { abs($0.time - t) <= 0.025 }) ?? false
    }

    func toggleKF(_ prop: String, at t: Double) {
        if var kfs = keyframes[prop] {
            if let i = kfs.firstIndex(where: { abs($0.time - t) <= 0.025 }) {
                kfs.remove(at: i)
                if kfs.isEmpty { keyframes.removeValue(forKey: prop) } else { keyframes[prop] = kfs }
            } else {
                kfs.append(Keyframe(time: t, value: sampleValue(prop, at: t)))
                keyframes[prop] = kfs.sorted { $0.time < $1.time }
            }
        } else {
            keyframes[prop] = [Keyframe(time: t, value: sampleValue(prop, at: t))]
        }
        objectWillChange.send()
    }

    func addKeyframe(_ prop: String, at t: Double, value: Double) {
        var kfs = keyframes[prop] ?? []
        if let i = kfs.firstIndex(where: { abs($0.time - t) <= 0.02 }) {
            kfs[i].value = value
        } else {
            kfs.append(Keyframe(time: t, value: value))
            kfs.sort { $0.time < $1.time }
        }
        keyframes[prop] = kfs
        objectWillChange.send()
    }

    func clearKFs() {
        keyframes.removeAll()
        objectWillChange.send()
    }
}

final class Clip: Identifiable, ObservableObject, KFObject {
    let id = UUID()
    let url: URL
    let asset: AVAsset
    let duration: Double
    let name: String
    let rawSize: CGSize
    let preferredTransform: CGAffineTransform

    @Published var inPoint: Double
    @Published var outPoint: Double
    @Published var speed: Double = 1.0
    @Published var startTime: Double = 0.0
    @Published var volume: Double = 1.0
    @Published var filter: FilterType = .none
    @Published var filterAmount: Double = 1.0
    @Published var x: Double = 0
    @Published var y: Double = 0
    @Published var scale: Double = 1.0
    @Published var rotation: Double = 0
    @Published var opacity: Double = 1.0
    var keyframes: [String: [Keyframe]] = [:]

    init(url: URL, asset: AVAsset, duration: Double, name: String) {
        self.url = url
        self.asset = asset
        self.duration = max(0.1, duration)
        self.name = name
        let vTrack = asset.tracks(withMediaType: .video).first
        self.rawSize = vTrack?.naturalSize ?? .zero
        self.preferredTransform = vTrack?.preferredTransform ?? .identity
        self.inPoint = 0
        self.outPoint = max(0.1, duration)
    }

    var clipLength: Double {
        max(0.05, (outPoint - inPoint) / max(0.05, speed))
    }

    func baseValue(_ prop: String) -> Double {
        switch prop {
        case "x": return x
        case "y": return y
        case "scale": return scale
        case "rotation": return rotation
        case "opacity": return opacity
        case "filterAmount": return filterAmount
        case "volume": return volume
        default: return 0
        }
    }

    func setBase(_ prop: String, _ v: Double) {
        switch prop {
        case "x": x = v
        case "y": y = v
        case "scale": scale = v
        case "rotation": rotation = v
        case "opacity": opacity = v
        case "filterAmount": filterAmount = v
        case "volume": volume = v
        default: break
        }
    }

    func state() -> ClipState {
        ClipState(id: id, start: startTime, length: clipLength,
                  x: x, y: y, scale: scale, rotation: rotation, opacity: opacity,
                  filterAmount: filterAmount, volume: volume, filter: filter,
                  keyframes: keyframes, rawSize: rawSize, preferredTransform: preferredTransform)
    }
}

final class TextOverlay: Identifiable, ObservableObject, KFObject {
    let id = UUID()
    @Published var text: String
    @Published var start: Double
    @Published var end: Double
    @Published var x: Double = 0
    @Published var y: Double = 0
    @Published var scale: Double = 1
    @Published var rotation: Double = 0
    @Published var opacity: Double = 1
    @Published var color: UIColor = .white
    @Published var fontSize: Double = 72
    var keyframes: [String: [Keyframe]] = [:]

    init(text: String, start: Double) {
        self.text = text
        self.start = start
        self.end = start + 3
    }

    var duration: Double { max(0.1, end - start) }

    func baseValue(_ prop: String) -> Double {
        switch prop {
        case "x": return x
        case "y": return y
        case "scale": return scale
        case "rotation": return rotation
        case "opacity": return opacity
        default: return 0
        }
    }

    func setBase(_ prop: String, _ v: Double) {
        switch prop {
        case "x": x = v
        case "y": y = v
        case "scale": scale = v
        case "rotation": rotation = v
        case "opacity": opacity = v
        default: break
        }
    }

    func state() -> TextState {
        TextState(id: id, text: text, start: start, end: end,
                  x: x, y: y, scale: scale, rotation: rotation, opacity: opacity,
                  color: color, fontSize: fontSize, keyframes: keyframes)
    }
}

struct ClipState {
    var id: UUID
    var start: Double
    var length: Double
    var x, y, scale, rotation, opacity, filterAmount, volume: Double
    var filter: FilterType
    var keyframes: [String: [Keyframe]]
    var rawSize: CGSize
    var preferredTransform: CGAffineTransform

    func baseValue(_ prop: String) -> Double {
        switch prop {
        case "x": return x
        case "y": return y
        case "scale": return scale
        case "rotation": return rotation
        case "opacity": return opacity
        case "filterAmount": return filterAmount
        case "volume": return volume
        default: return 0
        }
    }

    func sampleValue(_ prop: String, at t: Double) -> Double {
        sampleKeyframes(prop: prop, base: baseValue(prop), keyframes: keyframes, at: t)
    }
}

struct TextState {
    var id: UUID
    var text: String
    var start: Double
    var end: Double
    var x, y, scale, rotation, opacity: Double
    var color: UIColor
    var fontSize: Double
    var keyframes: [String: [Keyframe]]

    var baseValue(_ prop: String) -> Double {
        switch prop {
        case "x": return x
        case "y": return y
        case "scale": return scale
        case "rotation": return rotation
        case "opacity": return opacity
        default: return 0
        }
    }

    func sampleValue(_ prop: String, at t: Double) -> Double {
        sampleKeyframes(prop: prop, base: baseValue(prop), keyframes: keyframes, at: t)
    }
}

struct RenderSnapshot {
    var clips: [ClipState]
    var texts: [TextState]

    func clip(at t: Double) -> ClipState? {
        clips.first { t >= $0.start && t < $0.start + $0.length }
    }
}

final class RenderBox {
    private let lock = NSLock()
    private var snapshot: RenderSnapshot
    init(_ s: RenderSnapshot) { snapshot = s }
    func set(_ s: RenderSnapshot) { lock.lock(); snapshot = s; lock.unlock() }
    func get() -> RenderSnapshot { lock.lock(); defer { lock.unlock() }; return snapshot }
}

func renderComposite(snapshot: RenderSnapshot, time t: Double, source: CIImage, renderSize: CGSize) -> CIImage {
    let canvas = CGRect(origin: .zero, size: renderSize)
    let black = CIImage(color: .black).cropped(to: canvas)
    let W = renderSize.width, H = renderSize.height
    guard let clip = snapshot.clip(at: t) else { return black }
    let local = t - clip.start
    var img = source

    if clip.rawSize.width > 0 && clip.rawSize.height > 0 {
        let sz = img.extent.size
        if abs(sz.width - clip.rawSize.width) < 2 && abs(sz.height - clip.rawSize.height) < 2 {
            let rect = CGRect(origin: .zero, size: clip.rawSize).applying(clip.preferredTransform)
            let t0 = concat(CGAffineTransform(translationX: -rect.minX, y: -rect.minY), clip.preferredTransform)
            img = img.transformed(by: t0)
        }
    }
    img = img.transformed(by: CGAffineTransform(translationX: -img.extent.origin.x, y: -img.extent.origin.y))

    let vw = img.extent.width, vh = img.extent.height
    if vw > 0 && vh > 0 {
        let s0 = max(W / vw, H / vh)
        let fit = CGAffineTransform(a: s0, b: 0, c: 0, d: s0,
                                    tx: W / 2 - vw * s0 / 2,
                                    ty: H / 2 - vh * s0 / 2)
        img = img.transformed(by: fit)
    }

    let x = CGFloat(clip.sampleValue("x", at: local))
    let y = CGFloat(clip.sampleValue("y", at: local))
    let sc = CGFloat(clip.sampleValue("scale", at: local))
    let rot = CGFloat(clip.sampleValue("rotation", at: local)) * .pi / 180
    let op = clip.sampleValue("opacity", at: local)
    let amt = clip.sampleValue("filterAmount", at: local)

    let transTo = CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: W / 2 + x, ty: H / 2 - y)
    let rotate = CGAffineTransform(a: cos(-rot), b: sin(-rot), c: -sin(-rot), d: cos(-rot), tx: 0, ty: 0)
    let scale = CGAffineTransform(a: sc, b: 0, c: 0, d: sc, tx: 0, ty: 0)
    let transFrom = CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: -W / 2, ty: -H / 2)
    let user = concat(transTo, concat(rotate, concat(scale, transFrom)))
    img = img.transformed(by: user)

    img = clip.filter.apply(to: img, amount: amt)
    if op < 0.999 {
        img = img.applyingFilter("CIColorMatrix", parameters: [
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(max(0, min(1, op))))
        ])
    }
    img = img.cropped(to: canvas).composited(over: black)

    for tx in snapshot.texts where t >= tx.start && t < tx.end {
        if let ti = makeTextImage(tx, at: t - tx.start, canvasSize: renderSize) {
            img = ti.composited(over: img).cropped(to: canvas)
        }
    }
    return img.cropped(to: canvas)
}

func makeTextImage(_ tx: TextState, at t: Double, canvasSize: CGSize) -> CIImage? {
    let op = tx.sampleValue("opacity", at: t)
    guard op > 0.01, !tx.text.isEmpty else { return nil }
    let W = canvasSize.width, H = canvasSize.height
    let x = tx.sampleValue("x", at: t)
    let y = tx.sampleValue("y", at: t)
    let sc = tx.sampleValue("scale", at: t)
    let rot = tx.sampleValue("rotation", at: t) * .pi / 180
    let fontSize = CGFloat(tx.fontSize) * CGFloat(sc)
    guard fontSize > 1 else { return nil }

    let color = tx.color.withAlphaComponent(CGFloat(op) * (tx.color.cgColor.alpha))
    let font = CTFontCreateWithName("AvenirNext-Bold" as CFString, fontSize, nil)
    let attrs: [CFString: Any] = [
        kCTFontAttributeName: font,
        kCTForegroundColorAttributeName: color.cgColor
    ]
    guard let attr = CFAttributedStringCreate(nil, tx.text as CFString, attrs as CFDictionary) else { return nil }
    let line = CTLineCreateWithAttributedString(attr)
    var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
    let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
    let height = ascent + descent

    guard let ctx = CGContext(data: nil, width: Int(W), height: Int(H),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.clear(CGRect(x: 0, y: 0, width: W, height: H))
    let cx = W / 2 + CGFloat(x)
    let cy = H / 2 - CGFloat(y)
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: -CGFloat(rot))
    ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 8,
                  color: UIColor.black.withAlphaComponent(0.65 * CGFloat(op)).cgColor)
    ctx.textPosition = CGPoint(x: -width / 2, y: -height / 2 + descent)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
    guard let cg = ctx.makeImage() else { return nil }
    return CIImage(cgImage: cg)
}
