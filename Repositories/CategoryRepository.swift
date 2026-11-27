import Foundation

class CategoryRepository {
    
    func addCategory(userId: String, category: Category) async throws {
        await LocalStore.shared.saveCategory(category, userId: userId, synced: false)
        Task { await SyncManager.shared.pushPending(userId: userId) }
    }
    
    func fetchCategories(userId: String) async throws -> [Category] {
        await SyncManager.shared.syncCategories(userId: userId)
        return await LocalStore.shared.categories(userId: userId)
    }
    
    func deleteCategory(userId: String, categoryId: String) async throws {
        await LocalStore.shared.markCategoryDeleted(id: categoryId, userId: userId)
        Task { await SyncManager.shared.pushPending(userId: userId) }
    }
    
    // MARK: - Seed Default Categories (naye signup ke waqt)
    @discardableResult
    func seedDefaultCategories(userId: String) async throws -> [Category] {
        let defaults: [Category] = [
            Category(id: UUID().uuidString, name: "Food", iconName: "fork.knife", colorHex: "FF9F43", type: .expense, isDefault: true),
            Category(id: UUID().uuidString, name: "Transport", iconName: "car.fill", colorHex: "54A0FF", type: .expense, isDefault: true),
            Category(id: UUID().uuidString, name: "Entertainment", iconName: "popcorn.fill", colorHex: "A55EEA", type: .expense, isDefault: true),
            Category(id: UUID().uuidString, name: "Shopping", iconName: "bag.fill", colorHex: "FD79A8", type: .expense, isDefault: true),
            Category(id: UUID().uuidString, name: "Bills", iconName: "doc.text.fill", colorHex: "778CA3", type: .expense, isDefault: true),
            Category(id: UUID().uuidString, name: "Health", iconName: "cross.case.fill", colorHex: "26DE81", type: .expense, isDefault: true),
            Category(id: UUID().uuidString, name: "Salary", iconName: "banknote.fill", colorHex: "20BF6B", type: .income, isDefault: true),
            Category(id: UUID().uuidString, name: "Other", iconName: "ellipsis.circle.fill", colorHex: "8395A7", type: .expense, isDefault: true)
        ]
        
        for category in defaults {
            await LocalStore.shared.saveCategory(category, userId: userId, synced: false)
        }
        // Signup ke waqt internet hota hai, isliye yahan bhejne ka intezaar kar lete hain
        await SyncManager.shared.pushPending(userId: userId)
        return defaults
    }
}
