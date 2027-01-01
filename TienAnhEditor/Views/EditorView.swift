import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

func fmt(_ s: Double) -> String {
    let t = max(0, s)
    let m = Int(t) / 60
    let sec = Int(t) % 60
    return String(format: "%d:%02d", m, sec)
}

struct EditorView: View {
    @StateObject private var vm = EditorViewModel()
    @State private var showPhotoPicker = false
    @State private var showAudioPicker = false
    @State private var shareItem: ShareItem?

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                PreviewView(player: vm.player)
                if vm.clips.isEmpty {
                    VStack(spacing: 8) {
                        Text("Chưa có video").foregroundColor(.gray)
                        Button("Chọn video") { showPhotoPicker = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .frame(height: UIScreen.main.bounds.height * 0.34)
            .background(Color.black)

            transport
            TimelineView(vm: vm)
            ControlsPanel(vm: vm, shareItem: $shareItem, showAudioPicker: $showAudioPicker)
                .sheet(item: $shareItem) { item in
                    ShareSheet(items: [item.url])
                }
        }
        .background(Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea())
        .fileImporter(isPresented: $showAudioPicker, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result {
                let access = url.startAccessingSecurityScopedResource()
                let dst = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString + "_" + url.lastPathComponent)
                try? FileManager.default.copyItem(at: url, to: dst)
                if access { url.stopAccessingSecurityScopedResource() }
                vm.setBGM(url: dst)
            }
        }
    }

    private var header: some View {
        HStack {
            Text("TienAnh Editor").font(.headline)
            Spacer()
            Picker("", selection: $vm.aspect) {
                ForEach(EditorViewModel.Aspect.allCases) { a in
                    Text(a.title).tag(a)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 150)
            Button("＋ Video") { showPhotoPicker = true }
                .buttonStyle(.borderedProminent)
                .font(.caption)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .sheet(isPresented: $showPhotoPicker) {
            PHPickerView { url in
                showPhotoPicker = false
                vm.addClip(url: url, name: url.lastPathComponent)
            }
        }
    }

    private var transport: some View {
        HStack(spacing: 8) {
            Button {
                vm.isPlaying ? vm.pause() : vm.play()
            } label: {
                Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.borderedProminent)

            Slider(value: Binding(get: { vm.playhead }, set: { vm.seek(to: $0) }),
                   in: 0...max(0.1, vm.totalDuration))

            Text("\(fmt(vm.playhead)) / \(fmt(vm.totalDuration))")
                .font(.caption2)
                .monospacedDigit()
                .frame(width: 86, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct PHPickerView: UIViewControllerRepresentable {
    var onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .videos
        config.selectionLimit = 1
        let vc = PHPickerViewController(configuration: config)
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PHPickerView
        init(_ parent: PHPickerView) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider else { return }
            let type = UTType.movie.identifier
            guard provider.hasItemConformingToTypeIdentifier(type) else { return }
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                guard let url else { return }
                let dst = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
                try? FileManager.default.copyItem(at: url, to: dst)
                DispatchQueue.main.async { self.parent.onPick(dst) }
            }
        }
    }
}
