import ReplayKit
import CoreImage
import CoreVideo
import CoreMedia
import CoreGraphics
import UIKit

// ── 构建期常量（CI 编译时传入 SIZE_320/SIZE_640 与 FPS_120）
#if SIZE_320
let kDefaultSize = 320
#elseif SIZE_640
let kDefaultSize = 640
#else
let kDefaultSize = 416
#endif

#if FPS_120
let kDefaultFps = 120
#else
let kDefaultFps = 60
#endif

/// 广播扩展：读方向 → 旋转 → 居中方形裁剪 → 缩放到 N×N → NDI 发送
final class SampleHandler: RPBroadcastSampleHandler {

    private var sender: NDISender?
    private var context: CIContext?
    private let side = kDefaultSize
    private let fps = kDefaultFps
    private let orientationKey = "RPVideoSampleOrientationKey" as CFString

    private var frames = 0
    private var latest: CVPixelBuffer?          // 最近一帧（120fps 补帧用）
    private var ticker: DispatchSourceTimer?
    private var sentSinceTick = false
    private let lock = NSLock()

    override func broadcastStarted(withSetupInfo: [String: NSObject]?) {
        Status.reset()
        Status.write("start side=\(side) fps=\(fps)")

        let ok = NDIlib_initialize()
        Status.write("NDIlib_initialize -> \(ok)")

        sender = NDISender(side: side, fps: fps)
        Status.write("send_create -> \(sender?.isReady == true ? "ok" : "FAILED")")

        context = CIContext(options: [.cacheIntermediates: false])

        // 帧时钟：按目标帧率把画面推出去（没有新帧时重发上一帧 → 120fps 恒速）
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "ndi.tick"))
        let interval = 1.0 / Double(fps)
        t.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.lock.lock()
            let buf = self.latest
            let already = self.sentSinceTick
            self.sentSinceTick = false
            self.lock.unlock()
            // 有新帧时已经在 processSampleBuffer 里发过，这里只补帧
            if !already, let b = buf { self.sender?.send(b) }
        }
        t.resume()
        ticker = t
    }

    override func broadcastFinished() {
        ticker?.cancel()
        ticker = nil
        Status.write("finished, frames=\(frames)")
        sender = nil
        context = nil
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        frames += 1
        if frames % 120 == 0 { Status.write("frames=\(frames)") }

        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let sender = sender,
              let context = context else { return }

        // 系统附件拿不到时退回固定 90°（iPhone 面板竖置）
        var orientation: CGImagePropertyOrientation = .left
        if let num = CMGetAttachment(sampleBuffer, key: orientationKey, attachmentModeOut: nil) as? NSNumber,
           let o = CGImagePropertyOrientation(rawValue: num.uint32Value) {
            orientation = o
        }

        let src = CIImage(cvPixelBuffer: imageBuffer).oriented(orientation)
        let ext = src.extent
        guard ext.width > 1, ext.height > 1 else { return }

        let s = min(ext.width, ext.height)
        let k = CGFloat(side) / s
        let dx = -(ext.minX + (ext.width - s) / 2) * k
        let dy = -(ext.minY + (ext.height - s) / 2) * k
        let out = src.transformed(by: CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: dx, ty: dy))

        guard let pb = sender.dequeueBuffer() else { return }
        context.render(out, to: pb, bounds: CGRect(x: 0, y: 0, width: side, height: side),
                       colorSpace: CGColorSpaceCreateDeviceRGB())

        lock.lock()
        latest = pb
        sentSinceTick = true
        lock.unlock()

        sender.send(pb)
    }
}
