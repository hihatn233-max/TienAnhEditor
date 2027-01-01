import SwiftUI

struct TimelineView: View {
    @ObservedObject var vm: EditorViewModel
    private let pps: CGFloat = 60

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Button("✂ Cắt") { vm.splitAtPlayhead() }
                    .buttonStyle(.bordered).font(.caption)
                Button("🗑 Xóa") { vm.deleteSelected() }
                    .buttonStyle(.bordered).font(.caption)
                Spacer()
                Text(vm.bpm > 0 ? "\(Int(vm.bpm)) BPM · \(vm.beats.count) nhịp" : "Chưa phân tích nhịp")
                    .font(.caption2).foregroundColor(.gray)
            }
            .padding(.horizontal, 8)

            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 2) {
                            ForEach(vm.clips) { c in
                                ZStack(alignment: .topLeading) {
                                    Rectangle().fill(vm.selectedType == .clip && vm.selectedClipID == c.id
                                                     ? Color.yellow.opacity(0.75) : Color.blue.opacity(0.6))
                                    Text(c.name).font(.system(size: 9)).lineLimit(1).padding(2)
                                }
                                .frame(width: max(24, CGFloat(c.clipLength) * pps), height: 24)
                                .cornerRadius(3)
                                .onTapGesture {
                                    vm.selectedType = .clip
                                    vm.selectedClipID = c.id
                                    vm.touch()
                                }
                            }
                        }
                        ZStack(alignment: .topLeading) {
                            ForEach(vm.texts) { t in
                                ZStack(alignment: .topLeading) {
                                    Rectangle().fill(vm.selectedType == .text && vm.selectedTextID == t.id
                                                     ? Color.yellow.opacity(0.7) : Color.purple.opacity(0.6))
                                    Text("T: \(t.text)").font(.system(size: 9)).lineLimit(1).padding(2)
                                }
                                .frame(width: max(24, CGFloat(t.duration) * pps), height: 22)
                                .cornerRadius(3)
                                .offset(x: CGFloat(t.start) * pps)
                                .onTapGesture {
                                    vm.selectedType = .text
                                    vm.selectedTextID = t.id
                                    vm.touch()
                                }
                            }
                        }
                        .frame(height: 22, alignment: .topLeading)
                    }

                    ForEach(Array(vm.beats.enumerated()), id: \.offset) { _, b in
                        Rectangle().fill(Color.yellow.opacity(0.45))
                            .frame(width: 1, height: 52)
                            .offset(x: CGFloat(b) * pps)
                    }
                    Rectangle().fill(Color.white)
                        .frame(width: 2, height: 56)
                        .offset(x: CGFloat(vm.playhead) * pps)
                }
                .frame(width: max(200, CGFloat(vm.totalDuration) * pps + 80),
                       height: 56, alignment: .topLeading)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let t = Double(v.location.x / pps)
                    vm.seek(to: t)
                })
            }
            .frame(height: 62)
        }
    }
}
