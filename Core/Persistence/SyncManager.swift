import Foundation
import FirebaseAuth
import FirebaseFirestore

// Ek ke baad ek kaam chalane ke liye (sync operations aapas me takrayein nahi)
actor AsyncMutex {
    private var isLocked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    
    func lock() async {
        if !isLocked {
            isLocked = true
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }
    
    func tryLock() -> Bool {
        if isLocked { return false }
        isLocked = true
        return true
    }
    
    func unlock() {
        if waiters.isEmpty {
            isLocked = false
        } else {
            waiters.removeFirst().resume()   // lock seedha agle intezaar karne wale ko mil jaata hai
        }
    }
}

final class SyncManager {
    
    static let shared = SyncManager()
    private init() {}
    
    private let db = Firestore.firestore()
    private let mutex = AsyncMutex()
    
    // Pull throttle: ek baar server se padhne ke baad 20 second tak dobara nahi padhenge
    private let throttleLock = NSLock()
    private var lastPullTimes: [String: Date] = [:]
    private let minimumPullGap: TimeInterval = 20
    
    private func canPull(_ name: String, userId: String) -> Bool {
        throttleLock.lock()
        defer { throttleLock.unlock() }
        if let last = lastPullTimes["\(userId)-\(name)"], Date().timeIntervalSince(last) < minimumPullGap {
            return false
        }
        return true
    }
    
    private func markPulled(_ name: String, userId: String) {
        throttleLock.lock()
        defer { throttleLock.unlock() }
        lastPullTimes["\(userId)-\(name)"] = Date()
    }
    
    private func resetPullThrottle() {
        throttleLock.lock()
        defer { throttleLock.unlock() }
        lastPullTimes.removeAll()
    }
    
    // MARK: - Public API
    
    // Local changes ko Firestore me bhejna (sirf tab jab internet ho)
    func pushPending(userId: String) async {
        guard await ReachabilityMonitor.shared.currentlyOnline() else {
            print("Sync: offline - changes kept on device")
            return
        }
        await runExclusively(waitIfBusy: true) {
            await self.pushCategories(userId: userId)
            await self.pushBudgets(userId: userId)
            await self.pushTransactions(userId: userId)
        }
        let summary = await LocalStore.shared.debugSummary(userId: userId)
        print("Sync: \(summary)")
    }
    
    // Internet wapas aane par ya app khulne par call hota hai
    func pushPendingForCurrentUser() async {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        resetPullThrottle()   // naye session / reconnect par fresh data lena hai
        await pushPending(userId: uid)
    }
    
    // Padhne se pehle: pehle pending bhejo, phir (zaroorat ho to) server se latest lekar local me merge karo
    // Agar koi aur sync chal raha hai to ruke bina seedha local data de do
    func syncTransactions(userId: String) async {
        guard await ReachabilityMonitor.shared.currentlyOnline() else { return }
        await runExclusively(waitIfBusy: false) {
            await self.pushTransactions(userId: userId)
            if self.canPull("transactions", userId: userId) {
                await self.pullTransactions(userId: userId)
            }
        }
    }
    
    func syncCategories(userId: String) async {
        guard await ReachabilityMonitor.shared.currentlyOnline() else { return }
        await runExclusively(waitIfBusy: false) {
            await self.pushCategories(userId: userId)
            if self.canPull("categories", userId: userId) {
                await self.pullCategories(userId: userId)
            }
        }
    }
    
    func syncBudgets(userId: String) async {
        guard await ReachabilityMonitor.shared.currentlyOnline() else { return }
        await runExclusively(waitIfBusy: false) {
            await self.pushBudgets(userId: userId)
            if self.canPull("budgets", userId: userId) {
                await self.pullBudgets(userId: userId)
            }
        }
    }
    
    // MARK: - Lock Helper
    
    private func runExclusively(waitIfBusy: Bool, _ work: () async -> Void) async {
        let acquired: Bool
        if waitIfBusy {
            await mutex.lock()
            acquired = true
        } else {
            acquired = await mutex.tryLock()
        }
        guard acquired else { return }
        await work()
        await mutex.unlock()
    }
    
    // MARK: - Push (Local -> Firestore)
    
    private func pushTransactions(userId: String) async {
        let collection = db.collection("users").document(userId).collection("transactions")
        
        for transaction in await LocalStore.shared.unsyncedTransactions(userId: userId) {
            do {
                try await collection.document(transaction.id).setData(SyncManager.transactionData(transaction))
                await LocalStore.shared.markTransactionSynced(id: transaction.id, userId: userId, updatedAt: transaction.updatedAt)
                print("Sync: pushed transaction \(transaction.id.prefix(6))")
            } catch {
                print("Sync: push transaction failed - \(error.localizedDescription)")
            }
        }
        
        for id in await LocalStore.shared.pendingDeleteTransactionIDs(userId: userId) {
            do {
                try await collection.document(id).delete()
                await LocalStore.shared.removeTransaction(id: id, userId: userId)
                print("Sync: deleted transaction \(id.prefix(6)) on server")
            } catch {
                print("Sync: delete transaction failed - \(error.localizedDescription)")
            }
        }
    }
    
    private func pushCategories(userId: String) async {
        let collection = db.collection("users").document(userId).collection("categories")
        
        for category in await LocalStore.shared.unsyncedCategories(userId: userId) {
            do {
                try await collection.document(category.id).setData(SyncManager.categoryData(category))
                await LocalStore.shared.markCategorySynced(id: category.id, userId: userId)
                print("Sync: pushed category \(category.name)")
            } catch {
                print("Sync: push category failed - \(error.localizedDescription)")
            }
        }
        
        for id in await LocalStore.shared.pendingDeleteCategoryIDs(userId: userId) {
            do {
                try await collection.document(id).delete()
                await LocalStore.shared.removeCategory(id: id, userId: userId)
                print("Sync: deleted category \(id.prefix(6)) on server")
            } catch {
                print("Sync: delete category failed - \(error.localizedDescription)")
            }
        }
    }
    
    private func pushBudgets(userId: String) async {
        let collection = db.collection("users").document(userId).collection("budgets")
        
        for budget in await LocalStore.shared.unsyncedBudgets(userId: userId) {
            do {
                try await collection.document(budget.id).setData(SyncManager.budgetData(budget))
                await LocalStore.shared.markBudgetSynced(id: budget.id, userId: userId)
                print("Sync: pushed budget \(budget.categoryName)")
            } catch {
                print("Sync: push budget failed - \(error.localizedDescription)")
            }
        }
        
        for id in await LocalStore.shared.pendingDeleteBudgetIDs(userId: userId) {
            do {
                try await collection.document(id).delete()
                await LocalStore.shared.removeBudget(id: id, userId: userId)
                print("Sync: deleted budget \(id.prefix(6)) on server")
            } catch {
                print("Sync: delete budget failed - \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - Pull (Firestore -> Local)
    
    private func pullTransactions(userId: String) async {
        let collection = db.collection("users").document(userId).collection("transactions")
        do {
            let snapshot = try await collection.getDocuments()
            // Cache se aaya data adhoora ho sakta hai, usse merge karna khatarnak hai
            if snapshot.metadata.isFromCache { return }
            let items = snapshot.documents.compactMap { SyncManager.parseTransaction($0) }
            await LocalStore.shared.mergeRemoteTransactions(items, userId: userId)
            markPulled("transactions", userId: userId)
            print("Sync: pulled \(items.count) transactions from server")
        } catch {
            print("Sync: pull transactions failed - \(error.localizedDescription)")
        }
    }
    
    private func pullCategories(userId: String) async {
        let collection = db.collection("users").document(userId).collection("categories")
        do {
            let snapshot = try await collection.getDocuments()
            if snapshot.metadata.isFromCache { return }
            let items = snapshot.documents.compactMap { SyncManager.parseCategory($0) }
            await LocalStore.shared.mergeRemoteCategories(items, userId: userId)
            markPulled("categories", userId: userId)
            print("Sync: pulled \(items.count) categories from server")
        } catch {
            print("Sync: pull categories failed - \(error.localizedDescription)")
        }
    }
    
    private func pullBudgets(userId: String) async {
        let collection = db.collection("users").document(userId).collection("budgets")
        do {
            let snapshot = try await collection.getDocuments()
            if snapshot.metadata.isFromCache { return }
            let items = snapshot.documents.compactMap { SyncManager.parseBudget($0) }
            await LocalStore.shared.mergeRemoteBudgets(items, userId: userId)
            markPulled("budgets", userId: userId)
            print("Sync: pulled \(items.count) budgets from server")
        } catch {
            print("Sync: pull budgets failed - \(error.localizedDescription)")
        }
    }
    
    // MARK: - Firestore Data <-> Models
    
    private static func transactionData(_ t: Transaction) -> [String: Any] {
        var data: [String: Any] = [
            "id": t.id,
            "amount": t.amount,
            "type": t.type.rawValue,
            "categoryId": t.categoryId,
            "categoryName": t.categoryName,
            "categoryIcon": t.categoryIcon,
            "categoryColorHex": t.categoryColorHex,
            "date": Timestamp(date: t.date),
            "note": t.note ?? "",
            "updatedAt": Timestamp(date: t.updatedAt)
        ]
        if let receiptURL = t.receiptImageURL {
            data["receiptImageURL"] = receiptURL
        }
        return data
    }
    
    private static func categoryData(_ c: Category) -> [String: Any] {
        [
            "id": c.id,
            "name": c.name,
            "iconName": c.iconName,
            "colorHex": c.colorHex,
            "type": c.type.rawValue,
            "isDefault": c.isDefault
        ]
    }
    
    private static func budgetData(_ b: Budget) -> [String: Any] {
        [
            "id": b.id,
            "categoryId": b.categoryId,
            "categoryName": b.categoryName,
            "categoryIcon": b.categoryIcon,
            "categoryColorHex": b.categoryColorHex,
            "monthlyLimit": b.monthlyLimit,
            "month": b.month,
            "year": b.year,
            "notifiedThresholds": b.notifiedThresholds
        ]
    }
    
    private static func parseTransaction(_ doc: QueryDocumentSnapshot) -> Transaction? {
        let data = doc.data()
        guard let amount = data["amount"] as? Double,
              let typeRaw = data["type"] as? String,
              let type = CategoryType(rawValue: typeRaw),
              let categoryId = data["categoryId"] as? String,
              let categoryName = data["categoryName"] as? String,
              let categoryIcon = data["categoryIcon"] as? String,
              let categoryColorHex = data["categoryColorHex"] as? String,
              let dateTimestamp = data["date"] as? Timestamp,
              let updatedTimestamp = data["updatedAt"] as? Timestamp else {
            return nil
        }
        let note = data["note"] as? String
        let receiptImageURL = data["receiptImageURL"] as? String
        
        return Transaction(
            id: doc.documentID, amount: amount, type: type,
            categoryId: categoryId, categoryName: categoryName, categoryIcon: categoryIcon,
            categoryColorHex: categoryColorHex, date: dateTimestamp.dateValue(),
            note: note?.isEmpty == true ? nil : note,
            receiptImageURL: receiptImageURL, updatedAt: updatedTimestamp.dateValue()
        )
    }
    
    private static func parseCategory(_ doc: QueryDocumentSnapshot) -> Category? {
        let data = doc.data()
        guard let name = data["name"] as? String,
              let iconName = data["iconName"] as? String,
              let colorHex = data["colorHex"] as? String,
              let typeRaw = data["type"] as? String,
              let type = CategoryType(rawValue: typeRaw),
              let isDefault = data["isDefault"] as? Bool else {
            return nil
        }
        return Category(id: doc.documentID, name: name, iconName: iconName, colorHex: colorHex, type: type, isDefault: isDefault)
    }
    
    private static func parseBudget(_ doc: QueryDocumentSnapshot) -> Budget? {
        let data = doc.data()
        guard let categoryId = data["categoryId"] as? String,
              let categoryName = data["categoryName"] as? String,
              let categoryIcon = data["categoryIcon"] as? String,
              let categoryColorHex = data["categoryColorHex"] as? String,
              let monthlyLimit = data["monthlyLimit"] as? Double,
              let month = data["month"] as? Int,
              let year = data["year"] as? Int else {
            return nil
        }
        let thresholds = data["notifiedThresholds"] as? [Int] ?? []
        
        return Budget(
            id: doc.documentID, categoryId: categoryId, categoryName: categoryName,
            categoryIcon: categoryIcon, categoryColorHex: categoryColorHex,
            monthlyLimit: monthlyLimit, month: month, year: year, notifiedThresholds: thresholds
        )
    }
}
