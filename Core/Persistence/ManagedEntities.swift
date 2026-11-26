//
//  ManagedEntities.swift
//  Finace_tracker_khushi
//
//  Created by Mobile5 on 25/11/26.
//

import Foundation
import CoreData

@objc(CategoryEntity)
final class CategoryEntity: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var userId: String
    @NSManaged var name: String
    @NSManaged var iconName: String
    @NSManaged var colorHex: String
    @NSManaged var typeRaw: String
    @NSManaged var isDefault: Bool
    @NSManaged var isSynced: Bool
    @NSManaged var pendingDelete: Bool
}

@objc(TransactionEntity)
final class TransactionEntity: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var userId: String
    @NSManaged var amount: Double
    @NSManaged var typeRaw: String
    @NSManaged var categoryId: String
    @NSManaged var categoryName: String
    @NSManaged var categoryIcon: String
    @NSManaged var categoryColorHex: String
    @NSManaged var date: Date
    @NSManaged var note: String?
    @NSManaged var receiptImageURL: String?
    @NSManaged var updatedAt: Date
    @NSManaged var isSynced: Bool
    @NSManaged var pendingDelete: Bool
}

@objc(BudgetEntity)
final class BudgetEntity: NSManagedObject {
    @NSManaged var id: String
    @NSManaged var userId: String
    @NSManaged var categoryId: String
    @NSManaged var categoryName: String
    @NSManaged var categoryIcon: String
    @NSManaged var categoryColorHex: String
    @NSManaged var monthlyLimit: Double
    @NSManaged var month: Int32
    @NSManaged var year: Int32
    @NSManaged var notifiedThresholdsRaw: String   
    @NSManaged var isSynced: Bool
    @NSManaged var pendingDelete: Bool
}
