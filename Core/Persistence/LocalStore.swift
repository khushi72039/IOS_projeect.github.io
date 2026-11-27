//
//  LocalStore.swift
//  Finace_tracker_khushi
//
//  Created by Mobile5 on 26/11/26.
//

import Foundation
import CoreData

// Phone ke andar ke database (Core Data) se baat karne wali class.
// Yeh bahar se sirf plain Swift models (Transaction, Category, Budget) leti aur deti hai,
// baaki app ko Core Data ke objects kabhi nahi dikhte.
@MainActor
final class LocalStore {
    
    static let shared = LocalStore()
    private init() {}
    
    private var context: NSManagedObjectContext {
        CoreDataStack.shared.viewContext
    }
    
    private let categoryEntityName = "CategoryEntity"
    private let transactionEntityName = "TransactionEntity"
    private let budgetEntityName = "BudgetEntity"
    
    // MARK: - Generic Helpers
    
    private func fetch<T: NSManagedObject>(_ entityName: String, as type: T.Type, where predicate: NSPredicate?) -> [T] {
        let request = NSFetchRequest<T>(entityName: entityName)
        request.predicate = predicate
        do {
            return try context.fetch(request)
        } catch {
            print("Core Data fetch failed (\(entityName)): \(error.localizedDescription)")
            return []
        }
    }
    
    private func find<T: NSManagedObject>(_ entityName: String, as type: T.Type, id: String, userId: String) -> T? {
        let predicate = NSPredicate(format: "id == %@ AND userId == %@", id, userId)
        return fetch(entityName, as: type, where: predicate).first
    }
    
    private func insert<T: NSManagedObject>(_ entityName: String, as type: T.Type) -> T? {
        let object = NSEntityDescription.insertNewObject(forEntityName: entityName, into: context)
        guard let typed = object as? T else {
            print("Core Data: could not create \(entityName)")
            context.delete(object)
            return nil
        }
        return typed
    }
    
    private func save() {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            print("Core Data save failed: \(error.localizedDescription)")
            context.rollback()
        }
    }
    
    private func count(_ entityName: String, userId: String) -> Int {
        let request = NSFetchRequest<NSFetchRequestResult>(entityName: entityName)
        request.predicate = NSPredicate(format: "userId == %@ AND (isSynced == NO OR pendingDelete == YES)", userId)
        return (try? context.count(for: request)) ?? 0
    }
    
    // MARK: - Categories
    
    private func makeCategory(_ e: CategoryEntity) -> Category {
        Category(
            id: e.id, name: e.name, iconName: e.iconName, colorHex: e.colorHex,
            type: CategoryType(rawValue: e.typeRaw) ?? .expense, isDefault: e.isDefault
        )
    }
    
    private func applyCategory(_ c: Category, userId: String, to e: CategoryEntity) {
        e.id = c.id
        e.userId = userId
        e.name = c.name
        e.iconName = c.iconName
        e.colorHex = c.colorHex
        e.typeRaw = c.type.rawValue
        e.isDefault = c.isDefault
    }
    
    func categories(userId: String) async -> [Category] {
        let predicate = NSPredicate(format: "userId == %@ AND pendingDelete == NO", userId)
        let rows = fetch(categoryEntityName, as: CategoryEntity.self, where: predicate)
        return rows.map { makeCategory($0) }.sorted { lhs, rhs in
            if lhs.isDefault != rhs.isDefault { return lhs.isDefault }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
    
    func saveCategory(_ category: Category, userId: String, synced: Bool) async {
        guard let entity = find(categoryEntityName, as: CategoryEntity.self, id: category.id, userId: userId)
                ?? insert(categoryEntityName, as: CategoryEntity.self) else { return }
        applyCategory(category, userId: userId, to: entity)
        entity.isSynced = synced
        entity.pendingDelete = false
        save()
    }
    
    func markCategoryDeleted(id: String, userId: String) async {
        guard let entity = find(categoryEntityName, as: CategoryEntity.self, id: id, userId: userId) else { return }
        entity.pendingDelete = true
        save()
    }
    
    func removeCategory(id: String, userId: String) async {
        guard let entity = find(categoryEntityName, as: CategoryEntity.self, id: id, userId: userId) else { return }
        context.delete(entity)
        save()
    }
    
    func unsyncedCategories(userId: String) async -> [Category] {
        let predicate = NSPredicate(format: "userId == %@ AND isSynced == NO AND pendingDelete == NO", userId)
        return fetch(categoryEntityName, as: CategoryEntity.self, where: predicate).map { makeCategory($0) }
    }
    
    func pendingDeleteCategoryIDs(userId: String) async -> [String] {
        let predicate = NSPredicate(format: "userId == %@ AND pendingDelete == YES", userId)
        return fetch(categoryEntityName, as: CategoryEntity.self, where: predicate).map { $0.id }
    }
    
    func markCategorySynced(id: String, userId: String) async {
        guard let entity = find(categoryEntityName, as: CategoryEntity.self, id: id, userId: userId) else { return }
        entity.isSynced = true
        save()
    }
    
    func mergeRemoteCategories(_ remote: [Category], userId: String) async {
        let rows = fetch(categoryEntityName, as: CategoryEntity.self, where: NSPredicate(format: "userId == %@", userId))
        var rowsById: [String: CategoryEntity] = [:]
        for row in rows { rowsById[row.id] = row }
        let remoteIds = Set(remote.map { $0.id })
        
        for item in remote {
            if let row = rowsById[item.id] {
                if row.pendingDelete || !row.isSynced { continue }   // local change ko overwrite mat karo
                applyCategory(item, userId: userId, to: row)
                row.isSynced = true
            } else if let row = insert(categoryEntityName, as: CategoryEntity.self) {
                applyCategory(item, userId: userId, to: row)
                row.isSynced = true
                row.pendingDelete = false
            }
        }
        
        // Jo rows sync ho chuki thin par ab server par nahi hain, unhe local se bhi hata do
        for row in rows where row.isSynced && !row.pendingDelete && !remoteIds.contains(row.id) {
            context.delete(row)
        }
        save()
    }
    
    // MARK: - Transactions
    
    private func makeTransaction(_ e: TransactionEntity) -> Transaction {
        Transaction(
            id: e.id, amount: e.amount, type: CategoryType(rawValue: e.typeRaw) ?? .expense,
            categoryId: e.categoryId, categoryName: e.categoryName, categoryIcon: e.categoryIcon,
            categoryColorHex: e.categoryColorHex, date: e.date, note: e.note,
            receiptImageURL: e.receiptImageURL, updatedAt: e.updatedAt
        )
    }
    
    private func applyTransaction(_ t: Transaction, userId: String, to e: TransactionEntity) {
        e.id = t.id
        e.userId = userId
        e.amount = t.amount
        e.typeRaw = t.type.rawValue
        e.categoryId = t.categoryId
        e.categoryName = t.categoryName
        e.categoryIcon = t.categoryIcon
        e.categoryColorHex = t.categoryColorHex
        e.date = t.date
        e.note = t.note
        e.receiptImageURL = t.receiptImageURL
        e.updatedAt = t.updatedAt
    }
    
    func transactions(userId: String) async -> [Transaction] {
        let predicate = NSPredicate(format: "userId == %@ AND pendingDelete == NO", userId)
        let rows = fetch(transactionEntityName, as: TransactionEntity.self, where: predicate)
        return rows.map { makeTransaction($0) }.sorted { $0.date > $1.date }
    }
    
    func saveTransaction(_ transaction: Transaction, userId: String, synced: Bool) async {
        guard let entity = find(transactionEntityName, as: TransactionEntity.self, id: transaction.id, userId: userId)
                ?? insert(transactionEntityName, as: TransactionEntity.self) else { return }
        applyTransaction(transaction, userId: userId, to: entity)
        entity.isSynced = synced
        entity.pendingDelete = false
        save()
    }
    
    func markTransactionDeleted(id: String, userId: String) async {
        guard let entity = find(transactionEntityName, as: TransactionEntity.self, id: id, userId: userId) else { return }
        entity.pendingDelete = true
        save()
    }
    
    func removeTransaction(id: String, userId: String) async {
        guard let entity = find(transactionEntityName, as: TransactionEntity.self, id: id, userId: userId) else { return }
        context.delete(entity)
        save()
    }
    
    func unsyncedTransactions(userId: String) async -> [Transaction] {
        let predicate = NSPredicate(format: "userId == %@ AND isSynced == NO AND pendingDelete == NO", userId)
        return fetch(transactionEntityName, as: TransactionEntity.self, where: predicate).map { makeTransaction($0) }
    }
    
    func pendingDeleteTransactionIDs(userId: String) async -> [String] {
        let predicate = NSPredicate(format: "userId == %@ AND pendingDelete == YES", userId)
        return fetch(transactionEntityName, as: TransactionEntity.self, where: predicate).map { $0.id }
    }
    
    // updatedAt match hone par hi synced mark karo (push ke dauran edit hua ho to dobara bhejna padega)
    func markTransactionSynced(id: String, userId: String, updatedAt: Date) async {
        guard let entity = find(transactionEntityName, as: TransactionEntity.self, id: id, userId: userId) else { return }
        if entity.updatedAt == updatedAt {
            entity.isSynced = true
            save()
        }
    }
    
    func mergeRemoteTransactions(_ remote: [Transaction], userId: String) async {
        let rows = fetch(transactionEntityName, as: TransactionEntity.self, where: NSPredicate(format: "userId == %@", userId))
        var rowsById: [String: TransactionEntity] = [:]
        for row in rows { rowsById[row.id] = row }
        let remoteIds = Set(remote.map { $0.id })
        
        for item in remote {
            if let row = rowsById[item.id] {
                if row.pendingDelete || !row.isSynced { continue }
                applyTransaction(item, userId: userId, to: row)
                row.isSynced = true
            } else if let row = insert(transactionEntityName, as: TransactionEntity.self) {
                applyTransaction(item, userId: userId, to: row)
                row.isSynced = true
                row.pendingDelete = false
            }
        }
        
        for row in rows where row.isSynced && !row.pendingDelete && !remoteIds.contains(row.id) {
            context.delete(row)
        }
        save()
    }
    
    // MARK: - Budgets
    
    private static func thresholds(from raw: String) -> [Int] {
        raw.split(separator: ",").compactMap { Int($0) }
    }
    
    private static func rawString(from thresholds: [Int]) -> String {
        thresholds.map { String($0) }.joined(separator: ",")
    }
    
    private func makeBudget(_ e: BudgetEntity) -> Budget {
        Budget(
            id: e.id, categoryId: e.categoryId, categoryName: e.categoryName,
            categoryIcon: e.categoryIcon, categoryColorHex: e.categoryColorHex,
            monthlyLimit: e.monthlyLimit, month: Int(e.month), year: Int(e.year),
            notifiedThresholds: LocalStore.thresholds(from: e.notifiedThresholdsRaw)
        )
    }
    
    private func applyBudget(_ b: Budget, userId: String, to e: BudgetEntity) {
        e.id = b.id
        e.userId = userId
        e.categoryId = b.categoryId
        e.categoryName = b.categoryName
        e.categoryIcon = b.categoryIcon
        e.categoryColorHex = b.categoryColorHex
        e.monthlyLimit = b.monthlyLimit
        e.month = Int32(b.month)
        e.year = Int32(b.year)
        e.notifiedThresholdsRaw = LocalStore.rawString(from: b.notifiedThresholds)
    }
    
    func budgets(userId: String, month: Int, year: Int) async -> [Budget] {
        let predicate = NSPredicate(
            format: "userId == %@ AND pendingDelete == NO AND month == %@ AND year == %@",
            userId, NSNumber(value: month), NSNumber(value: year)
        )
        return fetch(budgetEntityName, as: BudgetEntity.self, where: predicate).map { makeBudget($0) }
    }
    
    func saveBudget(_ budget: Budget, userId: String, synced: Bool) async {
        guard let entity = find(budgetEntityName, as: BudgetEntity.self, id: budget.id, userId: userId)
                ?? insert(budgetEntityName, as: BudgetEntity.self) else { return }
        applyBudget(budget, userId: userId, to: entity)
        entity.isSynced = synced
        entity.pendingDelete = false
        save()
    }
    
    func updateBudgetThresholds(id: String, userId: String, thresholds: [Int]) async {
        guard let entity = find(budgetEntityName, as: BudgetEntity.self, id: id, userId: userId) else { return }
        entity.notifiedThresholdsRaw = LocalStore.rawString(from: thresholds)
        entity.isSynced = false
        save()
    }
    
    func markBudgetDeleted(id: String, userId: String) async {
        guard let entity = find(budgetEntityName, as: BudgetEntity.self, id: id, userId: userId) else { return }
        entity.pendingDelete = true
        save()
    }
    
    func removeBudget(id: String, userId: String) async {
        guard let entity = find(budgetEntityName, as: BudgetEntity.self, id: id, userId: userId) else { return }
        context.delete(entity)
        save()
    }
    
    func unsyncedBudgets(userId: String) async -> [Budget] {
        let predicate = NSPredicate(format: "userId == %@ AND isSynced == NO AND pendingDelete == NO", userId)
        return fetch(budgetEntityName, as: BudgetEntity.self, where: predicate).map { makeBudget($0) }
    }
    
    func pendingDeleteBudgetIDs(userId: String) async -> [String] {
        let predicate = NSPredicate(format: "userId == %@ AND pendingDelete == YES", userId)
        return fetch(budgetEntityName, as: BudgetEntity.self, where: predicate).map { $0.id }
    }
    
    func markBudgetSynced(id: String, userId: String) async {
        guard let entity = find(budgetEntityName, as: BudgetEntity.self, id: id, userId: userId) else { return }
        entity.isSynced = true
        save()
    }
    
    func mergeRemoteBudgets(_ remote: [Budget], userId: String) async {
        let rows = fetch(budgetEntityName, as: BudgetEntity.self, where: NSPredicate(format: "userId == %@", userId))
        var rowsById: [String: BudgetEntity] = [:]
        for row in rows { rowsById[row.id] = row }
        let remoteIds = Set(remote.map { $0.id })
        
        for item in remote {
            if let row = rowsById[item.id] {
                if row.pendingDelete || !row.isSynced { continue }
                applyBudget(item, userId: userId, to: row)
                row.isSynced = true
            } else if let row = insert(budgetEntityName, as: BudgetEntity.self) {
                applyBudget(item, userId: userId, to: row)
                row.isSynced = true
                row.pendingDelete = false
            }
        }
        
        for row in rows where row.isSynced && !row.pendingDelete && !remoteIds.contains(row.id) {
            context.delete(row)
        }
        save()
    }
    
    // MARK: - Status / Debug
    
    // Kitne changes abhi Firestore me jaane baaki hain (Settings ke Sync Status ke liye)
    func pendingChangesCount(userId: String) async -> Int {
        count(transactionEntityName, userId: userId)
        + count(categoryEntityName, userId: userId)
        + count(budgetEntityName, userId: userId)
    }
    
    func debugSummary(userId: String) async -> String {
        let t = fetch(transactionEntityName, as: TransactionEntity.self, where: NSPredicate(format: "userId == %@", userId))
        let c = fetch(categoryEntityName, as: CategoryEntity.self, where: NSPredicate(format: "userId == %@", userId))
        let b = fetch(budgetEntityName, as: BudgetEntity.self, where: NSPredicate(format: "userId == %@", userId))
        let tWait = t.filter { !$0.isSynced || $0.pendingDelete }.count
        let cWait = c.filter { !$0.isSynced || $0.pendingDelete }.count
        let bWait = b.filter { !$0.isSynced || $0.pendingDelete }.count
        return "Local DB -> transactions: \(t.count) (waiting: \(tWait)), categories: \(c.count) (waiting: \(cWait)), budgets: \(b.count) (waiting: \(bWait))"
    }
}
