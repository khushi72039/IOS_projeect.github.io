import Foundation

class BudgetRepository {
    
    func setBudget(userId: String, budget: Budget) async throws {
        await LocalStore.shared.saveBudget(budget, userId: userId, synced: false)
        Task { await SyncManager.shared.pushPending(userId: userId) }
    }
    
    func fetchBudgets(userId: String, month: Int, year: Int) async throws -> [Budget] {
        await SyncManager.shared.syncBudgets(userId: userId)
        return await LocalStore.shared.budgets(userId: userId, month: month, year: year)
    }
    
    func deleteBudget(userId: String, budgetId: String) async throws {
        await LocalStore.shared.markBudgetDeleted(id: budgetId, userId: userId)
        Task { await SyncManager.shared.pushPending(userId: userId) }
    }
    
    // Budget limit cross hone ke notification ke baad thresholds yaad rakhne ke liye
    func updateNotifiedThresholds(userId: String, budgetId: String, thresholds: [Int]) async throws {
        await LocalStore.shared.updateBudgetThresholds(id: budgetId, userId: userId, thresholds: thresholds)
        Task { await SyncManager.shared.pushPending(userId: userId) }
    }
    
    // MARK: - Seed Default Budgets (naye signup ke waqt)
    func seedDefaultBudgets(userId: String, categories: [Category]) async throws {
        let calendar = Calendar.current
        let now = Date()
        let month = calendar.component(.month, from: now)
        let year = calendar.component(.year, from: now)
        
        let defaultAmounts: [String: Double] = [
            "Food": 5000, "Transport": 2000, "Entertainment": 1500,
            "Shopping": 3000, "Bills": 4000, "Health": 2000, "Other": 1000
        ]
        
        for category in categories where category.type == .expense {
            let amount = defaultAmounts[category.name] ?? 1000
            let budget = Budget(
                id: UUID().uuidString, categoryId: category.id, categoryName: category.name,
                categoryIcon: category.iconName, categoryColorHex: category.colorHex,
                monthlyLimit: amount, month: month, year: year, notifiedThresholds: []
            )
            await LocalStore.shared.saveBudget(budget, userId: userId, synced: false)
        }
        await SyncManager.shared.pushPending(userId: userId)
    }
}
