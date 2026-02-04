//
//  WeatherAPI.swift
//  7assik
//
//  Created by пароль1111 on 26.01.2026.
//
import Foundation

enum APIError: LocalizedError {
    case emptyQuery
    case cityNotFound
    case badURL
    case http(Int)
    case decoding
    case network(String)
    case rateLimited
    case noCachedData

    var errorDescription: String? {
        switch self {
        case .emptyQuery: return "Please enter a city name."
        case .cityNotFound: return "City not found."
        case .badURL: return "Invalid request."
        case .http(let code): return "Server error: HTTP \(code)"
        case .decoding: return "Failed to parse data."
        case .network(let msg): return "Network error: \(msg)"
        case .rateLimited: return "Rate limit reached. Try again later."
        case .noCachedData: return "No cached data available yet."
        }
    }
}

final class WeatherAPI {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 12
        self.session = URLSession(configuration: config)
    }

    func geocode(city: String) async throws -> GeoResult {
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw APIError.emptyQuery }

        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        comps?.queryItems = [
            .init(name: "name", value: trimmed),
            .init(name: "count", value: "1"),
            .init(name: "language", value: "en"),
            .init(name: "format", value: "json")
        ]
        guard let url = comps?.url else { throw APIError.badURL }

        let (data, resp) = try await session.data(from: url)
        try validate(resp: resp, data: data)

        do {
            let decoded = try JSONDecoder().decode(GeocodingResponse.self, from: data)
            if let first = decoded.results?.first { return first }
            throw APIError.cityNotFound
        } catch {
            throw APIError.decoding
        }
    }

    func fetchWeather(lat: Double, lon: Double, unit: TemperatureUnit) async throws -> WeatherResponse {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        comps?.queryItems = [
            .init(name: "latitude", value: String(lat)),
            .init(name: "longitude", value: String(lon)),
            .init(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min,weather_code"),
            .init(name: "forecast_days", value: "3"),
            .init(name: "temperature_unit", value: unit.apiParam),
            .init(name: "timezone", value: "auto")
        ]
        guard let url = comps?.url else { throw APIError.badURL }

        let (data, resp) = try await session.data(from: url)
        try validate(resp: resp, data: data)

        do {
            return try JSONDecoder().decode(WeatherResponse.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }

    private func validate(resp: URLResponse, data: Data) throws {
        guard let http = resp as? HTTPURLResponse else { return }
        if http.statusCode == 429 { throw APIError.rateLimited }
        guard (200...299).contains(http.statusCode) else { throw APIError.http(http.statusCode) }
        _ = data
    }
}

