import Foundation
import OSLog

/// 匿名改善要望のカテゴリ
public enum FeedbackCategory: String, CaseIterable, Identifiable, Sendable {
    case resortRequest
    case featureRequest
    case bugReport
    case other

    public var id: String { rawValue }

    /// UI（SwiftUI LocalizedStringKey）向けのローカライズキー
    public var localizationKey: String {
        switch self {
        case .resortRequest: return "feedback.category.resort"
        case .featureRequest: return "feedback.category.feature"
        case .bugReport: return "feedback.category.bug"
        case .other: return "feedback.category.other"
        }
    }

    /// ロケールに応じたカテゴリ表示名（メール本文・件名用、未対応言語は英語フォールバック）
    public func localizedTitle(for locale: Locale = .current) -> String {
        let code = locale.language.languageCode?.identifier ?? "en"
        switch (self, code) {
        case (.resortRequest, "ja"): return "スキー場追加・修正"
        case (.featureRequest, "ja"): return "新機能・改善"
        case (.bugReport, "ja"): return "不具合報告"
        case (.other, "ja"): return "その他"

        case (.resortRequest, "zh"):
            let script = locale.language.script?.identifier
            return script == "Hant" ? "雪場新增與修正" : "雪场新增与修正"
        case (.featureRequest, "zh"):
            let script = locale.language.script?.identifier
            return script == "Hant" ? "功能建議與改進" : "功能建议与改进"
        case (.bugReport, "zh"):
            let script = locale.language.script?.identifier
            return script == "Hant" ? "問題回報" : "问题反馈"
        case (.other, "zh"):
            return "其他"

        case (.resortRequest, _): return "Ski Resort Request / Fix"
        case (.featureRequest, _): return "Feature / Improvement"
        case (.bugReport, _): return "Bug Report"
        case (.other, _): return "Other"
        }
    }
}

/// 匿名改善要望の送信エラー
public enum AnonymousFeedbackError: Error, Equatable, Sendable {
    case emptyMessage
    case serverError(statusCode: Int)
    case networkError(String)
}

/// FormSubmit へ送信する匿名ペイロード（個人を特定できる情報は一切含めない）
public struct AnonymousFeedbackPayload: Encodable, Sendable {
    public let category: String
    public let message: String
    public let appVersion: String
    public let _subject: String
    public let _captcha: String
    public let _template: String
}

/// FormSubmit を利用して完全匿名で開発者宛てに改善要望をメール送信するサービス
public final class AnonymousFeedbackService: Sendable {
    private static let logger = Logger(subsystem: "com.naritamasayuki.SnowTrackPro", category: "AnonymousFeedback")

    /// Info.plist の FeedbackFormToken（Secrets.xcconfig.local 経由で注入）から FormSubmit の匿名別名 URL を解決する
    public static var configuredEndpointURL: URL? {
        guard let token = Bundle.main.object(forInfoDictionaryKey: "FeedbackFormToken") as? String,
              !token.isEmpty,
              token.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            return nil
        }
        return URL(string: "https://formsubmit.co/ajax/\(token)")
    }

    private let session: URLSession
    private let overrideEndpointURL: URL?

    public init(session: URLSession = .shared, endpointURL: URL? = nil) {
        self.session = session
        self.overrideEndpointURL = endpointURL
    }

    /// 個人情報を含まないリクエストを構築する
    public func buildRequest(
        category: FeedbackCategory,
        message: String,
        appVersion: String = AnonymousFeedbackService.currentAppVersion,
        locale: Locale = .current
    ) throws -> URLRequest {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AnonymousFeedbackError.emptyMessage
        }

        guard let endpointURL = overrideEndpointURL ?? Self.configuredEndpointURL else {
            Self.logger.error("FeedbackFormToken が未設定のため匿名送信を中止しました")
            throw AnonymousFeedbackError.serverError(statusCode: -1)
        }

        let categoryTitle = category.localizedTitle(for: locale)
        let payload = AnonymousFeedbackPayload(
            category: categoryTitle,
            message: trimmed,
            appVersion: appVersion,
            _subject: "【SnowTrack Pro】匿名改善要望（\(categoryTitle)）",
            _captcha: "false",
            _template: "table"
        )

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 40
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(payload)
        return request
    }

    /// 改善要望を匿名送信する
    public func submit(
        category: FeedbackCategory,
        message: String,
        appVersion: String = AnonymousFeedbackService.currentAppVersion,
        locale: Locale = .current
    ) async throws {
        let request = try buildRequest(
            category: category,
            message: message,
            appVersion: appVersion,
            locale: locale
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            Self.logger.error("匿名改善要望の通信エラー: \(error.localizedDescription, privacy: .public)")
            throw AnonymousFeedbackError.networkError(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            Self.logger.error("匿名改善要望のレスポンス形式が不正です")
            throw AnonymousFeedbackError.serverError(statusCode: -1)
        }

        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            Self.logger.error("匿名改善要望のサーバーエラー status=\(http.statusCode) body=\(body, privacy: .public)")
            throw AnonymousFeedbackError.serverError(statusCode: http.statusCode)
        }

        // FormSubmit は未有効化や拒否時でも HTTP 200 で {"success":"false","message":"..."} を返す場合がある
        try Self.validateResponseBody(data, statusCode: http.statusCode)
        Self.logger.info("匿名改善要望を送信しました（個人情報は未送信）")
    }

    /// FormSubmit の JSON レスポンス内の success フィールドを検証する（未有効化ページや非JSONは拒否）
    public static func validateResponseBody(_ data: Data, statusCode: Int) throws {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let successValue = json["success"] else {
            logger.error("匿名改善要望の応答形式が不正です status=\(statusCode)")
            throw AnonymousFeedbackError.serverError(statusCode: statusCode)
        }
        let isSuccessString = (successValue as? String)?.lowercased() == "true"
        let isSuccessBool = (successValue as? Bool) == true
        guard isSuccessString || isSuccessBool else {
            let message = json["message"] as? String ?? "unknown"
            logger.error("匿名改善要望の送信が拒否されました: \(message, privacy: .public)")
            throw AnonymousFeedbackError.serverError(statusCode: statusCode)
        }
    }

    public static var currentAppVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
