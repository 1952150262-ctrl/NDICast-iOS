import SwiftUI
import ReplayKit

struct ContentView: View {
    private let extensions: [String] = {
        var list: [String] = []
        for size in [320, 416, 640] {
            for fps in [60, 120] {
                for rot in [0, 90, 180, 270] {
                    list.append("NDI \(size) \(fps)fps \(rot)deg")
                }
            }
        }
        list.append("NDI Measure nocrop")
        return list
    }()

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 16) {
                        BroadcastPicker().frame(width: 44, height: 44)
                        VStack(alignment: .leading) {
                            Text("点这里开始广播").font(.headline)
                            Text("然后在系统列表里选一个扩展").font(.caption).foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    Text("可选扩展（共 \(extensions.count) 个）").font(.headline)
                    Text("尺寸 × 帧率 × 旋转角度，编译期已固定，选中即生效。")
                        .font(.caption).foregroundColor(.secondary)

                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(extensions, id: \.self) { name in
                            Text(name)
                                .font(.system(.caption, design: .monospaced))
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08))
                    .cornerRadius(8)

                    Divider()

                    Text("说明").font(.headline)
                    Text("免费证书不支持 App Group，App 与广播扩展无法共享设置，所以尺寸/帧率/角度由各扩展编译期固定，「选择」在系统广播面板里完成。\n\n若本地网络权限没开：设置 → 隐私与安全性 → 本地网络 → 打开 NDI Cast。")
                        .font(.caption2).foregroundColor(.secondary)
                }
                .padding()
            }
            .navigationBarTitle("NDI Cast", displayMode: .inline)
            .onAppear { NDIPermission.warmup() }
        }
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
