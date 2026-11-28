import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                // 状态卡
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.statusText)
                        .font(.headline)
                    Text("已处理 \(model.frameCount) 帧")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // 判断结果
                if !model.lastVerdict.isEmpty {
                    Text(model.lastVerdict)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(.tertiarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                // 按钮
                Button {
                    if model.isCapturing { model.stop() } else { model.start() }
                } label: {
                    Text(model.isCapturing ? "停止" : "开始读屏")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(.borderedProminent)
                .tint(model.isCapturing ? .red : .green)

                Text("点一次就行。之后会自动读屏、判断、说话。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                // 识别到的文字（调试用）
                if !model.lastOCR.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("屏幕识别到：")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        ScrollView {
                            Text(model.lastOCR)
                                .font(.caption.monospaced())
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 130)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                // 日志
                if !model.log.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("记录")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        ScrollView {
                            ForEach(model.log, id: \.self) { line in
                                Text(line)
                                    .font(.caption2.monospaced())
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxHeight: 140)
                }

                Spacer()
            }
            .padding()
            .navigationTitle("跑单助手")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
