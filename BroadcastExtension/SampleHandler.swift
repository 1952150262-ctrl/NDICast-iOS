import ReplayKit
import CoreImage
import CoreVideo
import CoreMedia
import CoreGraphics
import UIKit

// ── 编译期参数
#if SIZE_320
let kSize = 320
#elseif SIZE_640
let kSize = 640
#elseif SIZE_FULL
let kSize = 0          // 0 = 不裁剪，整帧输出（测量用）
#else
let kSize = 416
#endif

#if FPS_120
let kFps = 120
#else
let kFps = 60
#endif

#if ROT_0
let kRot = CGImagePropertyOrientation.up
#elseif ROT_90
let kRot = CGImagePropertyOrientation.left
#elseif ROT_180
let kRot = CGImagePropertyOrientation.down
#elseif ROT_270
let kRot = CGImagePropertyOrientation.right
#else
let kRot = CGImagePropertyOrientation.left
#endif

/// 广播扩展
final class SampleHandler: RPBroadcastSampleHandler {

    private var sender: NDISender?
    private var context: CIContext?
    private var outW = 416
    private var outH = 416

    private var frames = 0
    private var latest: CVPixelBuffer?
    private var ticker: DispatchSourceTimer?
    private var sentSinceTick = false
    private let lock = NSLock()

    override func broadcastStarted(withSetupInfo: [String: NSObject]?) {
        NDIlib_initialize()
        context = CIContext(options: [.cacheIntermediates: false])
        Status.write("start size=\(kSize) fps=\(kFps) rot=\(kRot.rawValue)")
    }

    override func broadcastFinished() {
        ticker?.cancel(); ticker = nil
        sender = nil; context = nil
        Status.write("finished frames=\(frames)")
    }

    private func setupSender(w: Int, h: Int) {
        outW = w & ~1        // 保证偶数
        outH = h & ~1
        sender = NDISender(width: outW, height: outH, fps: kFps)
        Status.write("sender \(outW)x\(outH) fps=\(kFps) ok=\(sender?.isReady == true)")
        startTicker()
    }

    private func startTicker() {
        ticker?.cancel()
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "ndi.tick"))
        t.schedule(deadline: .now(), repeating: 1.0 / Double(kFps), leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.lock.lock()
            let buf = self.latest
            let already = self.sentSinceTick
            self.sentSinceTick = false
            self.lock.unlock()
            // 不补重复帧：只在新帧到达时发送（省带宽，接收端仍按声明的 fps 浅缓冲）
            _ = buf; _ = already
        }
        t.resume()
        ticker = t
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        frames += 1
        if frames % 300 == 0 { Status.write("frames=\(frames)") }

        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let context = context else { return }

        let src = CIImage(cvPixelBuffer: imageBuffer).oriented(kRot)
        let ext = src.extent
        guard ext.width > 1, ext.height > 1 else { return }

        if sender == nil {
            if kSize == 0 {
                setupSender(w: Int(ext.width), h: Int(ext.height))
            } else {
                setupSender(w: kSize, h: kSize)
            }
        }
        guard let sender = sender else { return }

        let out: CIImage
        if kSize == 0 {
            out = src.transformed(by: CGAffineTransform(translationX: -ext.minX, y: -ext.minY))
        } else {
            let s = min(ext.width, ext.height)
            let k = CGFloat(kSize) / s
            let dx = -(ext.minX + (ext.width - s) / 2) * k
            let dy = -(ext.minY + (ext.height - s) / 2) * k
            out = src.transformed(by: CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: dx, ty: dy))
        }

        guard let pb = sender.dequeueBuffer() else { return }
        context.render(out, to: pb, bounds: CGRect(x: 0, y: 0, width: outW, height: outH),
                       colorSpace: CGColorSpaceCreateDeviceRGB())

        lock.lock()
        latest = pb
        sentSinceTick = true
        lock.unlock()
        sender.send(pb)
    }
}
