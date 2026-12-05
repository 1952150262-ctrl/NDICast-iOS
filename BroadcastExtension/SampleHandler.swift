import ReplayKit
import CoreImage
import CoreVideo
import CoreMedia
import CoreGraphics
import UIKit

// ── 构建期常量（CI 传入）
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

#if ROT_90
let kRotation = CGImagePropertyOrientation.left      // 逆时针 90°
#elseif ROT_180
let kRotation = CGImagePropertyOrientation.down      // 180°
#elseif ROT_270
let kRotation = CGImagePropertyOrientation.right     // 顺时针 90°
#else
let kRotation = CGImagePropertyOrientation.left
#endif

/// 广播扩展：按编译期指定的旋转角 → 居中方形裁剪 → 缩放到 N×N → NDI 发送
final class SampleHandler: RPBroadcastSampleHandler {

    private var sender: NDISender?
    private var context: CIContext?
    private let side = kDefaultSize
    private let fps = kDefaultFps

    private var frames = 0
    private var latest: CVPixelBuffer?
    private var ticker: DispatchSourceTimer?
    private var sentSinceTick = false
    private let lock = NSLock()

    override func broadcastStarted(withSetupInfo: [String: NSObject]?) {
        Status.reset()
        Status.write("start size=\(side) fps=\(fps) rot=\(kRotation.rawValue)")

        let ok = NDIlib_initialize()
        Status.write("NDIlib_initialize -> \(ok)")

        sender = NDISender(side: side, fps: fps)
        Status.write("send_create -> \(sender?.isReady == true ? "ok" : "FAILED")")

        context = CIContext(options: [.cacheIntermediates: false])
        startTicker()
    }

    override func broadcastFinished() {
        ticker?.cancel(); ticker = nil
        Status.write("finished, frames=\(frames)")
        sender = nil
        context = nil
    }

    private func startTicker() {
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "ndi.tick"))
        t.schedule(deadline: .now(), repeating: 1.0 / Double(fps), leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.lock.lock()
            let buf = self.latest
            let already = self.sentSinceTick
            self.sentSinceTick = false
            self.lock.unlock()
            if !already, let b = buf { self.sender?.send(b) }
        }
        t.resume()
        ticker = t
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        frames += 1
        if frames % 300 == 0 { Status.write("frames=\(frames)") }

        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let sender = sender,
              let context = context else { return }

        let src = CIImage(cvPixelBuffer: imageBuffer).oriented(kRotation)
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
