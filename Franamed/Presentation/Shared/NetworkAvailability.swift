//
//  NetworkAvailability.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 01.12.2026.
//

import Combine
import Network

final class NetworkAvailability: @unchecked Sendable {
    static let shared = NetworkAvailability()

    let didConnect = PassthroughSubject<Void, Never>()

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "franamed.network-availability")
    private var wasConnected: Bool?

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.handleUpdate(path)
        }
        monitor.start(queue: queue)
    }

    private func handleUpdate(_ path: NWPath) {
        let isConnected = path.status == .satisfied
        defer { wasConnected = isConnected }
        guard wasConnected == false, isConnected else { return }
        didConnect.send()
    }
}
