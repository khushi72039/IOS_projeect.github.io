import Foundation
import FirebaseStorage


class TransactionRepository {
    
    private let storage = Storage.storage()
    
    func addTransaction(userId: String, transaction: Transaction) async throws {
        await LocalStore.shared.saveTransaction(transaction, userId: userId, synced: false)
        Task { await SyncManager.shared.pushPending(userId: userId) }
    }
    
    func fetchTransactions(userId: String) async throws -> [Transaction] {
        await SyncManager.shared.syncTransactions(userId: userId)
        return await LocalStore.shared.transactions(userId: userId)
    }
    
    func updateTransaction(userId: String, transaction: Transaction) async throws {
        try await addTransaction(userId: userId, transaction: transaction)
    }
    
    func deleteTransaction(userId: String, transactionId: String) async throws {
        await LocalStore.shared.markTransactionDeleted(id: transactionId, userId: userId)
        Task { await SyncManager.shared.pushPending(userId: userId) }
    }
    
    // MARK: - Receipt Image (abhi use me nahi hai, purane code ke liye rakha hai)
    func uploadReceiptImage(userId: String, transactionId: String, imageData: Data) async throws -> String {
        let storageRef = storage.reference().child("users/\(userId)/receipts/\(transactionId).jpg")
        
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        
        _ = try await storageRef.putDataAsync(imageData, metadata: metadata)
        let downloadURL = try await storageRef.downloadURL()
        return downloadURL.absoluteString
    }
    
    func deleteReceiptImage(userId: String, transactionId: String) async throws {
        let storageRef = storage.reference().child("users/\(userId)/receipts/\(transactionId).jpg")
        try? await storageRef.delete()
    }
}
