import SwiftUI

struct ContentView: View {
    @EnvironmentObject var cap: RunnerCaptureManager

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {

                // 状态
                VStack(alignment: .leading, spacing: 6) {
                    Text(cap.isCapturing ? "正在读屏" : "未开始")
                        .font(.headline)
                    Text("已处理 \(cap.frameCount) 帧")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // 判断结果
                if !cap.lastVerdict.isEmpty {
                    Text(cap.lastVerdict)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(.tertiarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                // 按钮
                Button {
                    if cap.isCapturing {
                        Task { await cap.stopCapture() }
                    } else {
                        RunnerCaptureManager.onFrame = { text in
                            Task { @MainActor in
                                let parsed = OrderParser.parse(text)
                                if let order = parsed {
                                    let v = Judge.evaluate(order)
                                    cap.lastVerdict = v.speech
                                    Speech.say(v.speech)
                                }
                            }
                        }
                        cap.presentFullDisplayPicker()
                    }
                } label: {
                    Text(cap.isCapturing ? "停止" : "开始读屏")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(.borderedProminent)
                .tint(cap.isCapturing ? .red : .green)

                Text("点一次就行。之后自动读屏、判断、说话。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                // 识别到的文字
                if !cap.lastOCR.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("屏幕识别到：")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        ScrollView {
                            Text(cap.lastOCR)
                                .font(.caption.monospaced())
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 120)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                // 内部步骤（诊断）
                if !cap.statusLog.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("内部步骤")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        ScrollView {
                            ForEach(Array(cap.statusLog.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.caption2.monospaced())
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxHeight: 180)
                }

                Spacer()
            }
            .padding()
            .navigationTitle("跑单助手")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
