import SwiftUI
import ReplayKit

struct ContentView: View {
    @State private var size = 416
    @State private var fps = 120
    @State private var rotation = 90
    @State private var probe = ""
    @State private var timer: Timer?

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("输出尺寸").font(.subheadline).foregroundColor(.secondary)
                    Picker("尺寸", selection: $size) {
                        Text("320").tag(320)
                        Text("416").tag(416)
                        Text("640").tag(640)
                    }.pickerStyle(.segmented)

                    Text("帧率").font(.subheadline).foregroundColor(.secondary)
                    Picker("帧率", selection: $fps) {
                        Text("60 fps").tag(60)
                        Text("120 fps").tag(120)
                    }.pickerStyle(.segmented)

                    Text("画面旋转").font(.subheadline).foregroundColor(.secondary)
                    Picker("旋转", selection: $rotation) {
                        Text("90°").tag(90)
                        Text("180°").tag(180)
                        Text("270°").tag(270)
                    }.pickerStyle(.segmented)

                    HStack(spacing: 16) {
                        BroadcastPicker().frame(width: 44, height: 44)
                        Text("设置好参数 → 点这里开始广播").font(.footnote).foregroundColor(.secondary)
                    }

                    Divider()

                    HStack {
                        Text("扩展状态").font(.headline)
                        Spacer()
                        Button("刷新") { probe = SettingsStore.probe() + "\n---\n" + Status.read() }
                            .buttonStyle(.bordered)
                    }
                    Text(probe)
                        .font(.system(.caption2, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.secondary.opacity(0.1))
                        .cornerRadius(8)
                }
                .padding()
            }
            .navigationBarTitle("NDI Cast", displayMode: .inline)
            .onAppear {
                let cfg = SettingsStore.load()
                size = cfg.size; fps = cfg.fps; rotation = cfg.rotation
                NDIPermission.warmup()
                probe = SettingsStore.probe()
                timer?.invalidate()
                timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
                    probe = SettingsStore.probe()
                }
            }
            .onDisappear { timer?.invalidate() }
            .onChange(of: size) { _ in persist() }
            .onChange(of: fps) { _ in persist() }
            .onChange(of: rotation) { _ in persist() }
        }
    }

    private func persist() {
        SettingsStore.save(Settings(size: size, fps: fps, rotation: rotation))
    }
}

struct BroadcastPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let v = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        v.showsMicrophoneButton = false
        return v
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View { ContentView() }
}
