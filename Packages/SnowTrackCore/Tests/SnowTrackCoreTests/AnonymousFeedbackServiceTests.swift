import Foundation
import Testing
@testable import SnowTrackCore

@Suite("匿名フィードバック送信（AnonymousFeedbackService）テスト")
struct AnonymousFeedbackServiceTests {
    @Test("リクエストに個人情報キーが含まれず、期待通りのFormSubmit形式になる")
    func buildRequestExcludesPersonalInfo() throws {
        let testEndpoint = try #require(URL(string: "https://formsubmit.co/ajax/testtoken123"))
        let service = AnonymousFeedbackService(endpointURL: testEndpoint)
        let request = try service.buildRequest(
            category: .resortRequest,
            message: "白馬乗鞍温泉スキー場を追加してほしいです。",
            appVersion: "1.5.9 (1)",
            locale: Locale(identifier: "ja_JP")
        )

        #expect(request.httpMethod == "POST")
        #expect(request.url == testEndpoint)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")

        let body = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])

        #expect(json["category"] == "スキー場追加・修正")
        #expect(json["message"] == "白馬乗鞍温泉スキー場を追加してほしいです。")
        #expect(json["appVersion"] == "1.5.9 (1)")
        #expect(json["_captcha"] == "false")
        #expect(json["_template"] == "table")
        #expect((json["_subject"] ?? "").contains("SnowTrack Pro"))

        // 個人を特定し得るキーが存在しないことを確認
        let forbiddenKeys = ["email", "name", "userId", "deviceId", "idfa", "latitude", "longitude"]
        for key in forbiddenKeys {
            #expect(json[key] == nil)
        }
    }

    @Test("空白のみのメッセージは emptyMessage エラーになる")
    func emptyMessageThrowsError() {
        let service = AnonymousFeedbackService()
        #expect(throws: AnonymousFeedbackError.emptyMessage) {
            try service.buildRequest(category: .bugReport, message: "   \n  ")
        }
    }

    @Test("FormSubmit が HTTP 200 で success=false・空ボディ・HTML・successなしJSONを返した場合はエラーとして扱う")
    func rejectsFalseSuccessOrInvalidBodyInHttp200() throws {
        let falseData = Data(#"{"success":"false","message":"Needs activation"}"#.utf8)
        #expect(throws: AnonymousFeedbackError.serverError(statusCode: 200)) {
            try AnonymousFeedbackService.validateResponseBody(falseData, statusCode: 200)
        }

        let emptyData = Data()
        #expect(throws: AnonymousFeedbackError.serverError(statusCode: 200)) {
            try AnonymousFeedbackService.validateResponseBody(emptyData, statusCode: 200)
        }

        let htmlData = Data("<html><body>Activate Form</body></html>".utf8)
        #expect(throws: AnonymousFeedbackError.serverError(statusCode: 200)) {
            try AnonymousFeedbackService.validateResponseBody(htmlData, statusCode: 200)
        }

        let missingSuccessData = Data(#"{"message":"ok"}"#.utf8)
        #expect(throws: AnonymousFeedbackError.serverError(statusCode: 200)) {
            try AnonymousFeedbackService.validateResponseBody(missingSuccessData, statusCode: 200)
        }

        let trueData = Data(#"{"success":"true","message":"Sent"}"#.utf8)
        try AnonymousFeedbackService.validateResponseBody(trueData, statusCode: 200)
    }

    @Test("カテゴリ名が4言語ロケールで切り替わり、未対応言語は英語になる")
    func categoryLocalization() {
        #expect(FeedbackCategory.resortRequest.localizedTitle(for: Locale(identifier: "ja_JP")) == "スキー場追加・修正")
        #expect(FeedbackCategory.resortRequest.localizedTitle(for: Locale(identifier: "en_US")) == "Ski Resort Request / Fix")
        #expect(FeedbackCategory.resortRequest.localizedTitle(for: Locale(identifier: "zh_Hans_CN")) == "雪场新增与修正")
        #expect(FeedbackCategory.resortRequest.localizedTitle(for: Locale(identifier: "zh_Hant_TW")) == "雪場新增與修正")
        #expect(FeedbackCategory.resortRequest.localizedTitle(for: Locale(identifier: "fr_FR")) == "Ski Resort Request / Fix")
    }
}
