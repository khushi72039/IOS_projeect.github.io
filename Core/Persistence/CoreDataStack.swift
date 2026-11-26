//
//  CoreDataStack.swift
//  Finace_tracker_khushi
//
//  Created by Mobile5 on 25/11/26.
//

import Foundation
import CoreData

final class CoreDataStack {
    
    static let shared = CoreDataStack()
    
    let container: NSPersistentContainer
    
    var viewContext: NSManagedObjectContext {
        container.viewContext
    }
    
    private init() {
        container = NSPersistentContainer(
            name: "FinanceTrackerLocal",
            managedObjectModel: CoreDataStack.makeModel()
        )
        
        container.loadPersistentStores { description, error in
            if let error = error {
                print("Core Data failed to load: \(error.localizedDescription)")
            } else {
                print("Core Data loaded: \(description.url?.lastPathComponent ?? "store")")
            }
        }
        
        container.viewContext.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
    }
    
    func saveContext() {
        let context = viewContext
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            print("Core Data save failed: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Model (Transaction, Category, Budget) code se banaya gaya hai
    private static func makeModel() -> NSManagedObjectModel {
        
        func attr(_ name: String, _ type: NSAttributeType, optional: Bool = false, defaultValue: Any? = nil) -> NSAttributeDescription {
            let attribute = NSAttributeDescription()
            attribute.name = name
            attribute.attributeType = type
            attribute.isOptional = optional
            if let defaultValue = defaultValue {
                attribute.defaultValue = defaultValue
            }
            return attribute
        }
        
        // Har entity ko apne naye attribute objects chahiye, isliye function se banate hain
        func commonFields() -> [NSAttributeDescription] {
            [
                attr("id", .stringAttributeType, defaultValue: ""),
                attr("userId", .stringAttributeType, defaultValue: ""),
                attr("isSynced", .booleanAttributeType, defaultValue: false),
                attr("pendingDelete", .booleanAttributeType, defaultValue: false)
            ]
        }
        
        let epoch = Date(timeIntervalSince1970: 0)
        
        // Category
        let category = NSEntityDescription()
        category.name = "CategoryEntity"
        category.managedObjectClassName = "CategoryEntity"
        category.properties = commonFields() + [
            attr("name", .stringAttributeType, defaultValue: ""),
            attr("iconName", .stringAttributeType, defaultValue: ""),
            attr("colorHex", .stringAttributeType, defaultValue: ""),
            attr("typeRaw", .stringAttributeType, defaultValue: "expense"),
            attr("isDefault", .booleanAttributeType, defaultValue: false)
        ]
        
        // Transaction
        let transaction = NSEntityDescription()
        transaction.name = "TransactionEntity"
        transaction.managedObjectClassName = "TransactionEntity"
        transaction.properties = commonFields() + [
            attr("amount", .doubleAttributeType, defaultValue: 0.0),
            attr("typeRaw", .stringAttributeType, defaultValue: "expense"),
            attr("categoryId", .stringAttributeType, defaultValue: ""),
            attr("categoryName", .stringAttributeType, defaultValue: ""),
            attr("categoryIcon", .stringAttributeType, defaultValue: ""),
            attr("categoryColorHex", .stringAttributeType, defaultValue: ""),
            attr("date", .dateAttributeType, defaultValue: epoch),
            attr("note", .stringAttributeType, optional: true),
            attr("receiptImageURL", .stringAttributeType, optional: true),
            attr("updatedAt", .dateAttributeType, defaultValue: epoch)
        ]
        
        // Budget
        let budget = NSEntityDescription()
        budget.name = "BudgetEntity"
        budget.managedObjectClassName = "BudgetEntity"
        budget.properties = commonFields() + [
            attr("categoryId", .stringAttributeType, defaultValue: ""),
            attr("categoryName", .stringAttributeType, defaultValue: ""),
            attr("categoryIcon", .stringAttributeType, defaultValue: ""),
            attr("categoryColorHex", .stringAttributeType, defaultValue: ""),
            attr("monthlyLimit", .doubleAttributeType, defaultValue: 0.0),
            attr("month", .integer32AttributeType, defaultValue: 0),
            attr("year", .integer32AttributeType, defaultValue: 0),
            attr("notifiedThresholdsRaw", .stringAttributeType, defaultValue: "")
        ]
        
        let model = NSManagedObjectModel()
        model.entities = [category, transaction, budget]
        return model
    }
}
