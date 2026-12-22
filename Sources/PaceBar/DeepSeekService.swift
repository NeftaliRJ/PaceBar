import Foundation

struct DeepSeekBalanceResult: Equatable {
    let currency: String
    let totalBalance: Double
    let grantedBalance: Double
    let toppedUpBalance: Double
    let isAvailable: Bool
    let lastUpdated: Date
}

enum DeepSeekError: LocalizedError {
    case missingKey
    case invalidResponse
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .missingKey: return "Falta API key"
        case .invalidResponse: return "Respuesta inválida"
        case .httpError(let code): return code == 401 ? "API key inválida" : "Error HTTP \(code)"
        }
    }
}

struct DeepSeekAPIResponse: Decodable {
    struct BalanceInfo: Decodable {
        let currency: String
        let total_balance: String
        let granted_balance: String?
        let topped_up_balance: String?
    }

    let is_available: Bool
    let balance_infos: [BalanceInfo]
}

final class DeepSeekService {
    static func fetchBalance(apiKey: String) async throws -> DeepSeekBalanceResult {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DeepSeekError.missingKey }

        guard let url = URL(string: "https://api.deepseek.com/user/balance") else {
            throw DeepSeekError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(trimmed)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 10

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw DeepSeekError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw DeepSeekError.httpError(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(DeepSeekAPIResponse.self, from: data)
        let primary = decoded.balance_infos.first(where: { $0.currency == "USD" }) ?? decoded.balance_infos.first
        guard let info = primary else {
            throw DeepSeekError.invalidResponse
        }

        return DeepSeekBalanceResult(
            currency: info.currency,
            totalBalance: Double(info.total_balance) ?? 0,
            grantedBalance: Double(info.granted_balance ?? "0") ?? 0,
            toppedUpBalance: Double(info.topped_up_balance ?? "0") ?? 0,
            isAvailable: decoded.is_available,
            lastUpdated: Date()
        )
    }
}
