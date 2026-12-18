import SnowTrackCore
import SwiftUI

/// 完全匿名の改善要望・スキー場追加リクエスト送信シート
struct AnonymousFeedbackView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    @State private var selectedCategory: FeedbackCategory = .resortRequest
    @State private var messageText: String = ""
    @State private var isSending: Bool = false
    @State private var lastSentAt: Date?
    @State private var showSuccessAlert: Bool = false
    @State private var errorMessage: String?

    private let maxCharacters = 1000
    private let cooldownSeconds: TimeInterval = 60
    private let service = AnonymousFeedbackService()

    private var isCoolingDown: Bool {
        guard let lastSentAt else { return false }
        return Date().timeIntervalSince(lastSentAt) < cooldownSeconds
    }

    private var canSubmit: Bool {
        !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending && !isCoolingDown
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 完全匿名・個人情報非収集の明記カード
                    VStack(alignment: .leading, spacing: 8) {
                        Label("feedback.privacy_title", systemImage: "lock.shield.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.green)

                        Text("feedback.privacy_body")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.green.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.green.opacity(0.30), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    // カテゴリ選択
                    VStack(alignment: .leading, spacing: 8) {
                        Text("feedback.category_label")
                            .font(.subheadline.bold())

                        Picker("feedback.category_label", selection: $selectedCategory) {
                            ForEach(FeedbackCategory.allCases) { category in
                                Text(LocalizedStringKey(category.localizationKey))
                                    .tag(category)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.cyan)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    // 改善要望テキスト入力欄
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("feedback.message_label")
                                .font(.subheadline.bold())
                            Spacer()
                            Text("\(messageText.count)/\(maxCharacters)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }

                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $messageText)
                                .frame(minHeight: 160)
                                .padding(8)
                                .scrollContentBackground(.hidden)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .onChange(of: messageText) { _, newValue in
                                    if newValue.count > maxCharacters {
                                        messageText = String(newValue.prefix(maxCharacters))
                                    }
                                }

                            if messageText.isEmpty {
                                Text("feedback.message_placeholder")
                                    .font(.subheadline)
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 16)
                                    .allowsHitTesting(false)
                            }
                        }
                    }

                    // 送信ボタン
                    Button {
                        submitFeedback()
                    } label: {
                        HStack(spacing: 8) {
                            if isSending {
                                ProgressView()
                                    .tint(.black)
                            } else {
                                Image(systemName: "paperplane.fill")
                            }
                            Text(isSending ? "feedback.sending" : "feedback.submit")
                                .font(.headline.bold())
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            canSubmit ? Color(red: 0.0, green: 0.92, blue: 0.98) : Color.gray.opacity(0.35),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .foregroundStyle(canSubmit ? .black : .white.opacity(0.6))
                    }
                    .disabled(!canSubmit)
                }
                .padding()
            }
            .background(Color.black.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("feedback.nav_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("common.close") {
                        dismiss()
                    }
                }
            }
            .alert("feedback.success_title", isPresented: $showSuccessAlert) {
                Button("common.ok") {
                    dismiss()
                }
            } message: {
                Text("feedback.success_body")
            }
            .alert("common.error", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("common.ok", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .preferredColorScheme(.dark)
    }

    @MainActor
    private func submitFeedback() {
        isSending = true
        let category = selectedCategory
        let text = messageText
        let currentLocale = locale

        Task {
            defer { isSending = false }
            do {
                try await service.submit(category: category, message: text, locale: currentLocale)
                lastSentAt = Date()
                showSuccessAlert = true
            } catch let feedbackError as AnonymousFeedbackError {
                switch feedbackError {
                case .emptyMessage:
                    errorMessage = String(localized: "feedback.error.empty")
                case .serverError:
                    errorMessage = String(localized: "feedback.error.server")
                case .networkError:
                    errorMessage = String(localized: "feedback.error.network")
                }
            } catch {
                errorMessage = String(localized: "feedback.error.network")
            }
        }
    }
}
