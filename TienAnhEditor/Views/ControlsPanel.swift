import SwiftUI
import PhotosUI

struct PropRow<T: KFObject>: View {
    @ObservedObject var obj: T
    @ObservedObject var vm: EditorViewModel
    let prop: String
    let label: String
    let range: ClosedRange<Double>
    let local: Double

    var body: some View {
        let value = obj.sampleValue(prop, at: local)
        let hasKF = obj.hasKF(prop, at: local)
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(.caption)
                Spacer()
                Text(String(format: "%.2f", value)).font(.caption2).monospacedDigit().foregroundColor(.gray)
                Button(hasKF ? "◆" : "◇") {
                    obj.toggleKF(prop, at: local)
                    vm.touch()
                }.font(.caption)
            }
            Slider(value: Binding(get: { obj.sampleValue(prop, at: local) }, set: { v in
                obj.setValue(v, for: prop, at: local)
                vm.touch()
            }), in: range)
        }
    }
}

struct ControlsPanel: View {
    @ObservedObject var vm: EditorViewModel
    @Binding var shareItem: ShareItem?
    @Binding var showAudioPicker: Bool
    @State private var tab = 0
    private let tabs = ["Cắt", "Màu", "Chữ", "Nhạc", "Nhịp", "Xuất"]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(tabs.indices, id: \.self) { i in
                        Button(tabs[i]) { tab = i }
                            .buttonStyle(.bordered)
                            .tint(tab == i ? .blue : .gray)
                            .font(.caption)
                    }
                }.padding(.horizontal, 8).padding(.vertical, 6)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch tab {
                    case 0: clipTab
                    case 1: filterTab
                    case 2: textTab
                    case 3: audioTab
                    case 4: beatTab
                    default: exportTab
                    }
                }.padding(10)
            }
        }
        .background(Color(red: 0.1, green: 0.1, blue: 0.13))
    }

    private func localClip(_ c: Clip) -> Double {
        max(0, min(vm.playhead - c.startTime, c.clipLength - 0.001))
    }
    private func localText(_ t: TextOverlay) -> Double {
        max(0, min(vm.playhead - t.start, t.duration - 0.001))
    }

    @ViewBuilder private var clipTab: some View {
        if let c = vm.selectedClip() ?? vm.clips.first {
            Text(c.name).font(.caption).foregroundColor(.gray)
            Text("Cắt đầu").font(.caption)
            Slider(value: Binding(get: { c.inPoint }, set: { v in
                c.inPoint = min(v, c.outPoint - 0.1)
                vm.objectWillChange.send()
            }), in: 0...max(0.11, c.outPoint - 0.1), onEditingChanged: { editing in
                if !editing { vm.rebuildAndSeek() }
            })
            Text("Cắt cuối").font(.caption)
            Slider(value: Binding(get: { c.outPoint }, set: { v in
                c.outPoint = max(v, c.inPoint + 0.1)
                vm.objectWillChange.send()
            }), in: min(c.duration, c.inPoint + 0.1)...max(c.duration, c.inPoint + 0.11),
                   onEditingChanged: { editing in
                if !editing { vm.rebuildAndSeek() }
            })
            Text("Tốc độ: \(String(format: "%.2f", c.speed))×").font(.caption)
            Slider(value: Binding(get: { c.speed }, set: { v in
                c.speed = v
                vm.objectWillChange.send()
            }), in: 0.25...4, onEditingChanged: { editing in
                if !editing { vm.rebuildAndSeek() }
            })

            let lt = localClip(c)
            PropRow(obj: c, vm: vm, prop: "x", label: "Trục X", range: -1280...1280, local: lt)
            PropRow(obj: c, vm: vm, prop: "y", label: "Trục Y", range: -1280...1280, local: lt)
            PropRow(obj: c, vm: vm, prop: "scale", label: "Thu phóng", range: 0.1...4, local: lt)
            PropRow(obj: c, vm: vm, prop: "rotation", label: "Xoay", range: -180...180, local: lt)
            PropRow(obj: c, vm: vm, prop: "opacity", label: "Mờ", range: 0...1, local: lt)

            HStack {
                Text("Âm lượng").font(.caption)
                Spacer()
                Text("\(Int(c.volume * 100))%").font(.caption2).foregroundColor(.gray)
            }
            Slider(value: Binding(get: { c.volume }, set: { v in
                c.volume = v
                vm.touch()
                vm.refreshAudioMix()
            }), in: 0...1.5)

            HStack {
                Button("Reset biến đổi") {
                    c.clearKFs()
                    c.x = 0; c.y = 0; c.scale = 1; c.rotation = 0; c.opacity = 1
                    vm.touch()
                }.buttonStyle(.bordered).font(.caption)
                Button("Xóa keyframe") {
                    c.clearKFs()
                    vm.touch()
                }.buttonStyle(.bordered).font(.caption)
            }
        } else {
            Text("Chọn clip trên timeline").foregroundColor(.gray).font(.caption)
        }
    }

    @ViewBuilder private var filterTab: some View {
        if let c = vm.selectedClip() ?? vm.clips.first {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 82))], spacing: 6) {
                ForEach(FilterType.allCases) { f in
                    Button(f.displayName) {
                        c.filter = f
                        vm.touch()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(c.filter == f ? .blue : .gray)
                    .font(.caption)
                }
            }
            let lt = localClip(c)
            PropRow(obj: c, vm: vm, prop: "filterAmount", label: "Cường độ", range: 0...1, local: lt)
        } else {
            Text("Chọn clip").foregroundColor(.gray).font(.caption)
        }
    }

    @ViewBuilder private var textTab: some View {
        Button("＋ Thêm chữ tại playhead") { vm.addText() }
            .buttonStyle(.borderedProminent).font(.caption)
        if let tx = vm.selectedText() {
            TextField("Nội dung", text: Binding(get: { tx.text }, set: { v in
                tx.text = v
                vm.touch()
            }))
            .textFieldStyle(.roundedBorder)

            ColorPicker("Màu chữ", selection: Binding(get: { Color(uiColor: tx.color) }, set: { c in
                tx.color = UIColor(c)
                vm.touch()
            }))

            Text("Cỡ chữ: \(Int(tx.fontSize))").font(.caption)
            Slider(value: Binding(get: { tx.fontSize }, set: { v in
                tx.fontSize = v
                vm.touch()
            }), in: 16...220)

            let total = max(1, vm.totalDuration)
            Text("Bắt đầu: \(String(format: "%.2f", tx.start))s").font(.caption)
            Slider(value: Binding(get: { tx.start }, set: { v in
                tx.start = min(v, tx.end - 0.1)
                vm.touch()
            }), in: 0...total)
            Text("Kết thúc: \(String(format: "%.2f", tx.end))s").font(.caption)
            Slider(value: Binding(get: { tx.end }, set: { v in
                tx.end = max(v, tx.start + 0.1)
                vm.touch()
            }), in: 0.1...max(total + 5, 5))

            let lt = localText(tx)
            PropRow(obj: tx, vm: vm, prop: "x", label: "Trục X", range: -1280...1280, local: lt)
            PropRow(obj: tx, vm: vm, prop: "y", label: "Trục Y", range: -1280...1280, local: lt)
            PropRow(obj: tx, vm: vm, prop: "scale", label: "Thu phóng", range: 0.1...4, local: lt)
            PropRow(obj: tx, vm: vm, prop: "rotation", label: "Xoay", range: -180...180, local: lt)
            PropRow(obj: tx, vm: vm, prop: "opacity", label: "Mờ", range: 0...1, local: lt)

            Button("Xóa chữ") {
                vm.deleteSelected()
            }.buttonStyle(.bordered).tint(.red).font(.caption)
        }
    }

    @ViewBuilder private var audioTab: some View {
        if let c = vm.selectedClip() ?? vm.clips.first {
            Button("Xuất nhạc clip đã chọn (M4A)") {
                AudioManager.shared.extractAudio(clip: c) { url in
                    if let url { shareItem = ShareItem(url: url) }
                }
            }.buttonStyle(.bordered).font(.caption)
        }
        Button("Xuất toàn bộ tiếng (M4A)") {
            vm.exportAudio { result in
                if case .success(let url) = result {
                    shareItem = ShareItem(url: url)
                }
            }
        }.buttonStyle(.bordered).font(.caption)

        Divider()

        if let bgm = vm.bgmURL {
            Text("Nhạc nền: \(bgm.lastPathComponent)").font(.caption).lineLimit(1)
            Text("Âm lượng BGM: \(Int(vm.bgmVolume * 100))%").font(.caption)
            Slider(value: Binding(get: { vm.bgmVolume }, set: { v in
                vm.bgmVolume = v
            }), in: 0...1.5)
            Button("Xóa nhạc nền") { vm.clearBGM() }
                .buttonStyle(.bordered).tint(.red).font(.caption)
        } else {
            Button("＋ Thêm nhạc nền") { showAudioPicker = true }
                .buttonStyle(.borderedProminent).font(.caption)
        }
    }

    @ViewBuilder private var beatTab: some View {
        Button("Phân tích nhịp (BPM)") { vm.analyzeBeats() }
            .buttonStyle(.borderedProminent).font(.caption)
        Text(vm.bpm > 0 ? "BPM ≈ \(Int(vm.bpm)) · \(vm.beats.count) nhịp" : "Chưa phân tích")
            .font(.caption).foregroundColor(.gray)
        Button("✂ Cắt clip theo nhịp") { vm.cutAtBeats() }
            .buttonStyle(.bordered).font(.caption)
        Button("⚡ Nhịp zoom (keyframe scale)") { vm.beatZoomPulse() }
            .buttonStyle(.bordered).font(.caption)
    }

    @ViewBuilder private var exportTab: some View {
        Button("Xuất MP4 & lưu vào Photos") {
            vm.exportMessage = nil
            vm.exportVideo { result in
                switch result {
                case .success(let url):
                    ExportManager.saveToPhotos(url) { msg in
                        vm.exportMessage = msg
                    }
                case .failure(let err):
                    vm.exportMessage = "Lỗi xuất: \(err.localizedDescription)"
                }
            }
        }
        .buttonStyle(.borderedProminent)
        .font(.caption)
        .disabled(vm.exporting)

        if vm.exporting {
            ProgressView("Đang render...")
        }
        if let msg = vm.exportMessage {
            Text(msg).font(.caption).foregroundColor(.green)
        }
        Text("Render bằng AVAssetExportSession + AVVideoComposition CoreImage. Keyframe transform, filter, text áp dụng vào xuất.")
            .font(.caption2).foregroundColor(.gray)
    }
}
