//
//  BackendError.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 30.08.2026.
//

import Foundation

enum BackendError: Error, LocalizedError, Sendable {
    case invalidURL
    case invalidResponse
    case api(status: Int, code: String, message: String)
    case decoding(String)
    case notSignedIn
    case keychainFailure(OSStatus)
    case randomGeneratorUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidURL: String(localized: "Could not build request URL")
        case .invalidResponse: String(localized: "Server returned an unexpected response")
        case let .api(_, _, message): message
        case let .decoding(detail): String(localized: "Failed to decode response: \(detail)")
        case .notSignedIn: String(localized: "Sign in required")
        case let .keychainFailure(status): String(localized: "Failed to save credentials (code \(status))")
        case .randomGeneratorUnavailable: String(localized: "Failed to generate device key")
        }
    }

    var isPoolExhausted: Bool {
        if case let .api(_, code, _) = self { return code == "pool_exhausted" || code == "no_matches" }
        return false
    }

    var isNotPlayable: Bool {
        if case let .api(_, code, _) = self { return code == "not_playable" }
        return false
    }

    var isPlaylistEmpty: Bool {
        if case let .api(_, code, _) = self { return code == "playlist_empty" }
        return false
    }

    var isNotSignedIn: Bool {
        if case .notSignedIn = self { return true }
        return false
    }

    var isCredentialRejection: Bool {
        if case let .api(status, _, _) = self { return (400..<500).contains(status) }
        return false
    }
}
