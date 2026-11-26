//
//  ReachabilityMonitor.swift
//  Finace_tracker_khushi
//
//  Created by Mobile5 on 25/11/26.
//

import Foundation
import Network

extension Notification.Name {
    // Internet wapas aane par yeh signal bhejega, SyncManager isi ko sunega
    static let connectivityRestored = Notification.Name("connectivityRestored")
}

@MainActor
final class ReachabilityMonitor: ObservableObject {
    
    static let shared = ReachabilityMonitor()
    
    @Published private(set) var isOnline: Bool = true
    
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "ReachabilityMonitorQueue")
    private var hasStarted = false
    
    private init() {}
    
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        
        monitor.pathUpdateHandler = ReachabilityMonitor.makeHandler { [weak self] online in
            Task { @MainActor in
                self?.handleStatusChange(online: online)
            }
        }
        monitor.start(queue: queue)
    }
    
    private func handleStatusChange(online: Bool) {
        let wasOffline = !isOnline
        isOnline = online
        print("Network status: \(online ? "ONLINE" : "OFFLINE")")
        
        if online && wasOffline {
            NotificationCenter.default.post(name: .connectivityRestored, object: nil)
        }
    }
    
    nonisolated private static func makeHandler(_ onChange: @escaping @Sendable (Bool) -> Void) -> @Sendable (NWPath) -> Void {
        return { path in
            onChange(path.status == .satisfied)
        }
    }
}
