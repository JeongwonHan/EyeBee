import Foundation

// MARK: - Error types

enum GPTError: Error {
    case networkFailure
    case serverError(statusCode: Int)
    case rateLimited
    case parseError
    case timeout
}

// MARK: - Response

private struct GPTResponse: Decodable {
    let sentence: String
}

// MARK: - GPTService

class GPTService {

    static let endpoint = "https://EyeBee.supabase.co/functions/v1/gpt-complete"

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        self.session = URLSession(configuration: config)
    }

    // MARK: - Single attempt

    func complete(intent: String, keywords: [String], honorific: String = "polite") async throws -> String {
        guard let url = URL(string: Self.endpoint) else {
            throw GPTError.networkFailure
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let requestBody: [String: Any] = [
            "intent": intent,
            "keywords": keywords,
            "honorific": honorific
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: requestBody)

        let responsePayload: Data
        let response: URLResponse
        do {
            (responsePayload, response) = try await session.data(for: request)
        } catch let urlError as URLError where urlError.code == .timedOut {
            throw GPTError.timeout
        } catch {
            throw GPTError.networkFailure
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GPTError.networkFailure
        }

        switch httpResponse.statusCode {
        case 200:
            guard let completionResponse = try? JSONDecoder().decode(GPTResponse.self, from: responsePayload) else {
                throw GPTError.parseError
            }
            return completionResponse.sentence

        case 429:
            throw GPTError.rateLimited

        case 500...599:
            throw GPTError.serverError(statusCode: httpResponse.statusCode)

        default:
            throw GPTError.serverError(statusCode: httpResponse.statusCode)
        }
    }

    // MARK: - Retry wrapper (never throws)

    /// Attempts up to 2 times. Falls back to keywords joined by space.
    func completeWithRetry(intent: String, keywords: [String], honorific: String = "polite") async -> String {
        let maxAttempts = 2

        for attempt in 1...maxAttempts {
            do {
                return try await complete(intent: intent, keywords: keywords, honorific: honorific)
            } catch GPTError.parseError {
                break  // No retry for parse errors
            } catch GPTError.rateLimited {
                if attempt < maxAttempts {
                    try? await Task.sleep(for: .seconds(2))
                    continue
                }
            } catch GPTError.timeout, GPTError.serverError {
                if attempt < maxAttempts { continue }
            } catch {
                if attempt < maxAttempts { continue }
            }
        }

        return keywords.joined(separator: " ")
    }
}
