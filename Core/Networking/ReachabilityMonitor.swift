import Foundation
import Network

extension Notification.Name {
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
    
    // Doosri classes ke liye: await karke current status le sakte hain
    func currentlyOnline() async -> Bool {
        isOnline
    }
    
    private func handleStatusChange(online: Bool) {
        let wasOffline = !isOnline
        isOnline = online
        print("Network status: \(online ? "ONLINE" : "OFFLINE")")
        
        if online && wasOffline {
            NotificationCenter.default.post(name: .connectivityRestored, object: nil)
            // Internet wapas aaya - jo changes phone me ruke the unhe Firestore me bhejo
            Task {
                await SyncManager.shared.pushPendingForCurrentUser()
            }
        }
    }
    
    nonisolated private static func makeHandler(_ onChange: @escaping @Sendable (Bool) -> Void) -> @Sendable (NWPath) -> Void {
        return { path in
            onChange(path.status == .satisfied)
        }
    }
}
