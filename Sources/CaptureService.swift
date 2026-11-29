import Foundation
import ScreenCaptureKit
import Vision
import CoreImage
import UIKit

/// 负责：请求屏幕权限 → 开流 → 每 3 秒取一帧 → OCR 出文字
final class CaptureService: NSObject, SCStreamOutput, SCContentSharingPickerObserver {

    private var stream: SCStream?
    private var lastProcessed = Date.distantPast
    private let minInterval: TimeInterval = 3.0
    private var completion: ((Result<CaptureService, Error>) -> Void)?

    /// 关键：必须由外部强引用持有，否则函数返回后对象就被回收，picker 也收不到回调
    private static var retained: CaptureService?

    /// 诊断信息回调（每一步都告诉界面发生了什么）
    static var onStatus: ((String) -> Void)?

    /// 识别出文字后回调（主线程外调用，调用方自己切主线程）
    var onFrame: ((String) -> Void)?

    private static func note(_ s: String) {
        NSLog("[RunAssistant] %@", s)
        onStatus?(s)
    }

    static func requestAndStart(completion: @escaping (Result<CaptureService, Error>) -> Void) {
        note("① 进入 requestAndStart")
        let service = CaptureService()
        service.completion = completion
        CaptureService.retained = service

        let picker = SCContentSharingPicker.shared
        note("② 拿到 picker，isAvailable = \(picker.isAvailable)")

        guard picker.isAvailable else {
            CaptureService.retained = nil
            note("③ ✗ picker 不可用，直接退出")
            completion(.failure(CaptureError.pickerUnavailable))
            return
        }

        picker.add(service)
        // 关键：只 add 还不够，必须显式激活，否则 present() 不会弹出窗口
        picker.isActive = true
        note("③ observer 已注册，isActive 已设为 true")

        var cfg = SCContentSharingPickerConfiguration()
        cfg.showsMicrophoneControl = false
        picker.defaultConfiguration = cfg
        note("④ 配置已设置，准备 present()")

        picker.present()
        note("⑤ present() 已调用（如果没弹窗，就是被系统拒绝了）")
    }

    // MARK: - SCContentSharingPickerObserver

    func contentSharingPicker(_ picker: SCContentSharingPicker,
                              didUpdateWith filter: SCContentFilter,
                              for stream: SCStream?) {
        Task { await startStream(with: filter) }
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker,
                              didCancelFor stream: SCStream?) {
        completion?(.failure(CaptureError.userCancelled))
        completion = nil
    }

    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        completion?(.failure(error))
        completion = nil
    }

    // MARK: - 开流

    private func startStream(with filter: SCContentFilter) async {
        do {
            let cfg = SCStreamConfiguration()
            // 低分辨率够 OCR 用，省电
            cfg.width = 720
            cfg.height = 1560
            // 注意：minimumFrameInterval / queueDepth / showsCursor 是 macOS 专有，iOS 不能设
            // 帧率改用下方"每 3 秒处理一帧"的软件限流

            let s = SCStream(filter: filter, configuration: cfg, delegate: nil)
            try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: .global(qos: .utility))
            try await s.startCapture()
            self.stream = s

            await MainActor.run {
                self.completion?(.success(self))
                self.completion = nil
            }
            NSLog("[RunAssistant] 采集已启动")
        } catch {
            await MainActor.run {
                self.completion?(.failure(error))
                self.completion = nil
            }
            NSLog("[RunAssistant] 启动失败 \(error)")
        }
    }

    func stop() {
        Task {
            try? await stream?.stopCapture()
            stream = nil
            SCContentSharingPicker.shared.remove(self)
        }
    }

    // MARK: - SCStreamOutput

    func stream(_ stream: SCStream,
                didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                of type: SCStreamOutputType) {
        guard type == .screen else { return }
        // 限流：每 3 秒才处理一帧，省电省 CPU
        let now = Date()
        guard now.timeIntervalSince(lastProcessed) >= minInterval else { return }
        lastProcessed = now

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        recognize(pixelBuffer)
    }

    // MARK: - OCR

    private func recognize(_ pixelBuffer: CVPixelBuffer) {
        let request = VNRecognizeTextRequest { [weak self] req, err in
            guard let self else { return }
            if let err = err {
                NSLog("[RunAssistant] OCR 失败 \(err)")
                return
            }
            let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
            // 按纵向位置排序，尽量保持视觉上的阅读顺序
            let lines = obs
                .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
                .compactMap { $0.topCandidates(1).first?.string }
            let text = lines.joined(separator: "\n")
            if !text.isEmpty { self.onFrame?(text) }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-NZ", "en-US", "zh-Hans"]

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
        do {
            try handler.perform([request])
        } catch {
            NSLog("[RunAssistant] OCR 执行失败 \(error)")
        }
    }
}

enum CaptureError: LocalizedError {
    case userCancelled
    case pickerUnavailable

    var errorDescription: String? {
        switch self {
        case .userCancelled:
            return "你取消了屏幕授权"
        case .pickerUnavailable:
            return "系统不让这个账号用屏幕选择器（可能免费开发者账号不支持）"
        }
    }
}
