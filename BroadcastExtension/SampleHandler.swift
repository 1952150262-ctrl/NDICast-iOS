import ReplayKit
import CoreImage
import CoreVideo
import CoreMedia
import CoreGraphics
import CoreMotion
import UIKit

// ── 构建期常量（CI 传入 SIZE_320/SIZE_640 与 FPS_120）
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

/// 广播扩展：自动判定握持方向 → 旋转 → 居中方形裁剪 → 缩放到 N×N → NDI
final class SampleHandler: RPBroadcastSampleHandler {

    private var sender: NDISender?
    private var context: CIContext?
    private let side = kDefaultSize
    private let fps = kDefaultFps
    private let orientationKey = "RPVideoSampleOrientationKey" as CFString

    private var frames = 0
    private var latest: CVPixelBuffer?
    private var ticker: DispatchSourceTimer?
    private var sentSinceTick = false
    private let lock = NSLock()

    // 用重力感应判断握持方向（ReplayKit 的附件在很多机型上拿不到）
    private let motion = CMMotionManager()
    private var motionOrientation: CGImagePropertyOrientation = .left

    override func broadcastStarted(withSetupInfo: [String: NSObject]?) {
        Status.reset()
        Status.write("start side=\(side) fps=\(fps)")

        let ok = NDIlib_initialize()
        Status.write("NDIlib_initialize -> \(ok)")

        sender = NDISender(side: side, fps: fps)
        Status.write("send_create -> \(sender?.isReady == true ? "ok" : "FAILED")")

        context = CIContext(options: [.cacheIntermediates: false])

        startMotion()
        startTicker()
    }

    override func broadcastFinished() {
        ticker?.cancel(); ticker = nil
        motion.stopAccelerometerUpdates()
        Status.write("finished, frames=\(frames) ori=\(motionOrientation.rawValue)")
        sender = nil
        context = nil
    }

    // MARK: - 方向

    private func startMotion() {
        guard motion.isAccelerometerAvailable else {
            Status.write("accelerometer 不可用，用默认 .left")
            return
        }
        motion.accelerometerUpdateInterval = 0.05
        motion.startAccelerometerUpdates()
        // 200ms 后取一次稳定的重力值
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.refreshOrientation()
        }
    }

    private func refreshOrientation() {
        guard let a = motion.accelerometerData?.acceleration else { return }
        let o: CGImagePropertyOrientation
        if abs(a.x) > abs(a.y) {
            // 横握：x 为正 = 机身向右倒
            o = a.x > 0 ? .left : .right
        } else {
            // 竖握
            o = a.y > 0 ? .up : .down
        }
        if o != motionOrientation {
            motionOrientation = o
            Status.write("orientation -> \(o.rawValue) (ax=\(String(format: "%.2f", a.x)) ay=\(String(format: "%.2f", a.y)))")
        }
    }

    // MARK: - 帧时钟（120fps 补帧）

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

    // MARK: - 主处理

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        frames += 1
        if frames % 120 == 0 {
            refreshOrientation()
            Status.write("frames=\(frames) ori=\(motionOrientation.rawValue)")
        }

        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let sender = sender,
              let context = context else { return }

        // 有系统附件就用附件，否则用重力感应结果
        var orientation = motionOrientation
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
