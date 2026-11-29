/*
 跑单助手 · 屏幕采集
 结构完全照抄苹果官方示例 CapturingScreenContentInIOS：
 - @MainActor class（present() 必须在主线程）
 - 独立的 PickerDelegate 对象（不让自己既是 observer 又是 stream output）
 - sampleHandlerQueue: .main
 在此基础上加：每 3 秒取一帧做 OCR。
*/

@preconcurrency import ScreenCaptureKit
import AVFoundation
import CoreMedia
import Vision
import UIKit

// MARK: - 观察者（照抄官方 PickerDelegate）

class RunnerPickerDelegate: NSObject,
                            SCContentSharingPickerObserver,
                            @unchecked Sendable {

    weak var manager: RunnerCaptureManager?

    init(manager: RunnerCaptureManager) {
        self.manager = manager
    }

    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker,
        didUpdateWith filter: SCContentFilter,
        for stream: SCStream?
    ) {
        NSLog("[RunAssistant] picker 返回了 filter")
        Task { @MainActor in
            await manager?.startCapture(with: filter)
        }
    }

    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker,
        didCancelFor stream: SCStream?
    ) {
        NSLog("[RunAssistant] picker 被取消")
        Task { @MainActor in
            manager?.noteStatus("你取消了屏幕选择")
        }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        NSLog("[RunAssistant] picker 启动失败: \(error)")
        Task { @MainActor in
            manager?.noteStatus("picker 启动失败: \(error.localizedDescription)")
        }
    }
}

// MARK: - 主管理类（照抄官方 CaptureManager 结构）

@MainActor
class RunnerCaptureManager: NSObject, ObservableObject {

    static let shared = RunnerCaptureManager()

    @Published var isCapturing = false
    @Published var statusLog: [String] = []
    @Published var lastOCR = ""
    @Published var lastVerdict = ""
    @Published var frameCount = 0

    nonisolated(unsafe) static var onFrame: ((String) -> Void)?

    private let picker = SCContentSharingPicker.shared
    private var pickerDelegate: RunnerPickerDelegate?
    private(set) var stream: SCStream?

    private let minInterval: TimeInterval = 3.0
    private var lastProcessed = Date.distantPast

    override init() {
        super.init()
        pickerDelegate = RunnerPickerDelegate(manager: self)
    }

    func noteStatus(_ s: String) {
        NSLog("[RunAssistant] %@", s)
        statusLog.append(s)
        if statusLog.count > 60 { statusLog.removeFirst() }
    }

    // MARK: 弹出系统选择器

    func presentFullDisplayPicker() {
        noteStatus("① 准备弹出系统选择器")

        guard let delegate = pickerDelegate else {
            noteStatus("✗ delegate 为空")
            return
        }

        var config = SCContentSharingPickerConfiguration()
        config.showsMicrophoneControl = false
        picker.defaultConfiguration = config

        if !picker.isActive {
            picker.add(delegate)
            picker.isActive = true
            noteStatus("② observer 已注册，isActive = true")
        } else {
            noteStatus("② picker 已经是 active 状态")
        }

        noteStatus("③ 即将调用 present()")
        picker.present()
        noteStatus("④ present() 已返回（如果没弹窗说明系统没同意）")
    }

    // MARK: 开始采集（picker 回调进来）

    func startCapture(with filter: SCContentFilter) async {
        if let existing = stream {
            try? await existing.stopCapture()
            stream = nil
        }

        let config = SCStreamConfiguration()
        config.width = 720
        config.height = 1560

        do {
            let newStream = SCStream(filter: filter, configuration: config, delegate: self)
            // 官方就是 .main
            try newStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
            try await newStream.startCapture()
            stream = newStream
            isCapturing = true
            noteStatus("⑤ 采集已启动（每 3 秒识别一帧）")
        } catch {
            noteStatus("✗ 启动采集失败: \(error.localizedDescription)")
        }
    }

    func stopCapture() async {
        if let existing = stream {
            try? await existing.stopCapture()
        }
        stream = nil
        isCapturing = false
        picker.isActive = false
        if let d = pickerDelegate { picker.remove(d) }
        noteStatus("已停止")
    }
}

// MARK: - 收帧 + OCR

extension RunnerCaptureManager: SCStreamOutput {

    nonisolated func stream(_ stream: SCStream,
                            didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                            of type: SCStreamOutputType) {
        guard type == .screen else { return }

        // 每 3 秒才处理一帧，省电
        Task { @MainActor in
            let now = Date()
            guard now.timeIntervalSince(self.lastProcessed) >= self.minInterval else { return }
            self.lastProcessed = now

            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            self.recognize(pixelBuffer)
        }
    }

    private func recognize(_ pixelBuffer: CVPixelBuffer) {
        let request = VNRecognizeTextRequest { [weak self] req, err in
            guard let self else { return }
            if let err = err {
                Task { @MainActor in self.noteStatus("OCR 失败: \(err.localizedDescription)") }
                return
            }
            let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
            let lines = obs
                .sorted { $0.boundingBox.midY > $1.boundingBox.midY }
                .compactMap { $0.topCandidates(1).first?.string }
            let text = lines.joined(separator: "\n")
            guard !text.isEmpty else { return }

            Task { @MainActor in
                self.frameCount += 1
                self.lastOCR = text
                if self.frameCount == 1 {
                    self.noteStatus("⑥ 第一帧识别成功，共 \(lines.count) 行")
                }
                RunnerCaptureManager.onFrame?(text)
            }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-NZ", "en-US", "zh-Hans"]

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
        do {
            try handler.perform([request])
        } catch {
            noteStatus("OCR 执行出错: \(error.localizedDescription)")
        }
    }
}

// MARK: - 流事件

extension RunnerCaptureManager: SCStreamDelegate {
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        NSLog("[RunAssistant] 流意外停止: \(error)")
        Task { @MainActor in
            self.isCapturing = false
            self.noteStatus("✗ 流被中断: \(error.localizedDescription)")
        }
    }
}
