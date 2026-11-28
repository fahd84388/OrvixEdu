import Foundation
import Network
import Combine

@MainActor
final class NetworkMonitor: ObservableObject {
    static let shared = NetworkMonitor()

    @Published private(set) var isConnected: Bool = true
    @Published private(set) var isOnWiFi: Bool = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.orvixedu.network.monitor")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            let wifi = path.usesInterfaceType(.wifi)
            DispatchQueue.main.async {
                self?.isConnected = connected
                self?.isOnWiFi = wifi
            }
        }
        monitor.start(queue: queue)
    }
}
