import SwiftUI
import ReplayKit

let APP_GROUP = "group.com.local.ndicast"
let KEY_SIZE = "cropSize"

struct ContentView: View {
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("NDI 屏幕采集").font(.title2).bold()

                    Group {
                        Text("用法").font(.headline)
                        Text("1. 点下面的红色按钮开始广播\n2. 在系统广播列表里选一个：\n     尺寸(320/416/640) × 帧率(60/120) × 旋转(90/180/270)\n3. 电脑 NDI 里选同名源 iPhone NDI\n4. 角度不对就换一个扩展，直到画面正立")
                            .font(.footnote)
                    }

                    HStack(spacing: 16) {
                        BroadcastPicker()
                            .frame(width: 44, height: 44)
                        Text("开始广播").font(.footnote).foregroundColor(.secondary)
                    }

                    Divider()

                    Text("说明").font(.headline)
                    Text("尺寸与帧率是编译期固定在各扩展里的（免费证书不支持 App Group 共享设置）。\n所以「选择」发生在系统广播面板：点哪个扩展，就用哪个尺寸/帧率。")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Text("提示：若本地网络权限没开，去 设置 → 隐私与安全性 → 本地网络 打开本 App。")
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
        // 不指定 preferredExtension，让系统列出本 App 的全部广播扩展
        v.showsMicrophoneButton = false
        return v
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View { ContentView() }
}
