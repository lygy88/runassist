import Foundation
import Combine
import ScreenCaptureKit
import Vision
import AVFoundation

/// 整个 App 的状态：录屏开了没、最近识别到什么、最近一次判断
@MainActor
final class AppModel: ObservableObject {

    @Published var isCapturing = false
    @Published var statusText = "未开始"
    @Published var lastOCR = ""
    @Published var lastVerdict = ""
    @Published var log: [String] = []
    @Published var frameCount = 0

    private var capture: CaptureService?

    func start() {
        statusText = "正在请求屏幕权限…"
        log.removeAll(keepingCapacity: true)

        // 把每一步的内部状态显示到界面，不用连电脑也能看
        CaptureService.onStatus = { [weak self] s in
            Task { @MainActor in
                self?.append(s)
            }
        }

        CaptureService.requestAndStart { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success(let service):
                    self.capture = service
                    service.onFrame = { [weak self] text in
                        Task { @MainActor in
                            self?.handle(text)
                        }
                    }
                    self.isCapturing = true
                    self.statusText = "正在读取屏幕（每 3 秒一帧）"
                    self.append("已开始采集")
                case .failure(let err):
                    self.isCapturing = false
                    self.statusText = "启动失败：\(err.localizedDescription)"
                    self.append("启动失败：\(err)")
                }
            }
        }
    }

    func stop() {
        capture?.stop()
        capture = nil
        isCapturing = false
        statusText = "已停止"
        append("已停止采集")
    }

    private func handle(_ text: String) {
        frameCount += 1
        lastOCR = text
        let parsed = OrderParser.parse(text)
        if let order = parsed {
            let v = Judge.evaluate(order)
            lastVerdict = v.speech
            append("第\(frameCount)帧 → \(v.speech)")
            Speech.say(v.speech)
        } else {
            lastVerdict = "没认出订单信息"
        }
    }

    private func append(_ s: String) {
        let t = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        log.insert("[\(t)] \(s)", at: 0)
        if log.count > 40 { log.removeLast() }
    }
}
