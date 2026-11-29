import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case insecureScheme
    case networkFailure(Error)
    case httpError(Int, String)
    case decodingError(Error)
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid server URL."
        case .insecureScheme: return "Only HTTPS requests are permitted."
        case .networkFailure(let err): return err.localizedDescription
        case .httpError(let code, let msg): return msg.isEmpty ? "Server error (HTTP \(code))." : msg
        case .decodingError: return "Failed to parse server response."
        case .serverError(let msg): return msg
        }
    }
}

final class APIClient {
    static let shared = APIClient()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 90
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    func requestData(
        url: URL,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil,
        timeout: TimeInterval = 25
    ) async throws -> (Data, HTTPURLResponse) {
        guard url.scheme?.lowercased() == "https" else {
            throw APIError.insecureScheme
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = method
        request.httpBody = body
        for (k, v) in headers {
            request.setValue(v, forHTTPHeaderField: k)
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.serverError("Invalid server response.")
            }
            return (data, http)
        } catch let apiErr as APIError {
            throw apiErr
        } catch {
            throw APIError.networkFailure(error)
        }
    }

    func requestJSON<T: Decodable>(
        url: URL,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil,
        timeout: TimeInterval = 25
    ) async throws -> T {
        let (data, http) = try await requestData(url: url, method: method, headers: headers, body: body, timeout: timeout)
        if !(200...299).contains(http.statusCode) {
            let msg = extractErrorMessage(from: data) ?? "HTTP \(http.statusCode)"
            throw APIError.httpError(http.statusCode, msg)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decodingError(error)
        }
    }

    func postJSONObject(
        url: URL,
        payload: [String: Any],
        headers: [String: String] = [:],
        timeout: TimeInterval = 30
    ) async throws -> [String: Any] {
        var allHeaders = headers
        allHeaders["Content-Type"] = "application/json"
        let body = try JSONSerialization.data(withJSONObject: payload)
        let (data, http) = try await requestData(url: url, method: "POST", headers: allHeaders, body: body, timeout: timeout)
        let json = (try? JSONSerialization.jsonObject(with: data, options: [.allowFragments])) as? [String: Any] ?? [:]
        if !(200...299).contains(http.statusCode) {
            let errMsg = (json["error"] as? String) ?? (json["message"] as? String) ?? "HTTP \(http.statusCode)"
            throw APIError.httpError(http.statusCode, errMsg)
        }
        return json
    }

    func uploadMultipart(
        url: URL,
        fields: [String: String],
        fileField: String,
        fileName: String,
        mimeType: String,
        fileData: Data,
        timeout: TimeInterval = 90
    ) async throws -> [String: Any] {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()

        for (key, value) in fields {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(fileField)\"; filename=\"\(fileName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        let (data, http) = try await requestData(
            url: url,
            method: "POST",
            headers: ["Content-Type": "multipart/form-data; boundary=\(boundary)"],
            body: body,
            timeout: timeout
        )
        let json = (try? JSONSerialization.jsonObject(with: data, options: [.allowFragments])) as? [String: Any] ?? [:]
        if !(200...299).contains(http.statusCode) {
            let errMsg = (json["error"] as? String) ?? (json["message"] as? String) ?? "Upload rejected (HTTP \(http.statusCode))"
            throw APIError.httpError(http.statusCode, errMsg)
        }
        return json
    }

    private func extractErrorMessage(from data: Data) -> String? {
        if let obj = try? JSONSerialization.jsonObject(with: data, options: [.allowFragments]) as? [String: Any] {
            return (obj["error"] as? String) ?? (obj["message"] as? String)
        }
        return nil
    }
}
