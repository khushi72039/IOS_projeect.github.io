//
//  TransactionDetailView.swift
//  Finace_tracker_khushi
//
//  Created by Mobile5 on 27/11/26.
//

import SwiftUI

struct TransactionDetailView: View {
    @ObservedObject var viewModel: TransactionViewModel
    let transactionId: String
    
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showEditSheet = false
    @State private var showDeleteConfirm = false
    
    // Hamesha latest data dikhane ke liye id se list me se dhoondhte hain
    // (edit ke baad yeh screen apne aap naya data dikhati hai)
    private var transaction: Transaction? {
        viewModel.transactions.first { $0.id == transactionId }
    }
    
    var body: some View {
        Group {
            if let transaction = transaction {
                detailContent(transaction)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "questionmark.folder")
                        .font(.system(size: 44))
                        .foregroundColor(AppTheme.textSecondary)
                    Text("This transaction is no longer available")
                        .font(.subheadline)
                        .foregroundColor(AppTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Transaction")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Edit") {
                    showEditSheet = true
                }
                .disabled(transaction == nil)
            }
        }
        .sheet(isPresented: $showEditSheet) {
            if let transaction = transaction {
                EditTransactionView(viewModel: viewModel, transaction: transaction)
                    .environmentObject(authViewModel)
            }
        }
        .confirmationDialog("Delete this transaction?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                deleteTransaction()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This action cannot be undone.")
        }
        .overlay(alignment: .top) {
            toast
        }
    }
    
    // MARK: - Content
    @ViewBuilder
    private func detailContent(_ transaction: Transaction) -> some View {
        let isIncome = transaction.type == .income
        
        ScrollView {
            VStack(spacing: 20) {
                
                // Upar wala bada card: icon, category, amount
                VStack(spacing: 14) {
                    Image(systemName: transaction.categoryIcon)
                        .font(.system(size: 30))
                        .foregroundColor(.white)
                        .frame(width: 72, height: 72)
                        .background(Color(hex: transaction.categoryColorHex))
                        .clipShape(Circle())
                    
                    Text(transaction.categoryName)
                        .font(.title3.bold())
                    
                    Text("\(isIncome ? "+" : "-")₹\(transaction.amount, specifier: "%.2f")")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundColor(isIncome ? AppTheme.incomeGreen : AppTheme.expenseRed)
                    
                    Text(isIncome ? "Income" : "Expense")
                        .font(.caption.bold())
                        .foregroundColor(isIncome ? AppTheme.incomeGreen : AppTheme.expenseRed)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background((isIncome ? AppTheme.incomeGreen : AppTheme.expenseRed).opacity(0.12))
                        .clipShape(Capsule())
                }
                .frame(maxWidth: .infinity)
                .padding(24)
                .background(AppTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .shadow(color: .black.opacity(0.06), radius: 6, y: 3)
                .padding(.horizontal)
                
                // Neeche details ka card
                VStack(spacing: 0) {
                    detailRow(label: "Date", value: transaction.date.formatted(date: .long, time: .omitted))
                    Divider()
                    detailRow(label: "Note", value: transaction.note ?? "No note")
                    Divider()
                    detailRow(label: "Last updated", value: transaction.updatedAt.formatted(date: .abbreviated, time: .shortened))
                }
                .background(AppTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.05), radius: 4, y: 2)
                .padding(.horizontal)
                
                // Delete button
                Button {
                    showDeleteConfirm = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "trash")
                        Text("Delete Transaction")
                            .fontWeight(.semibold)
                    }
                    .foregroundColor(AppTheme.expenseRed)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .background(AppTheme.expenseRed.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .padding(.top, 12)
        }
    }
    
    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.subheadline)
                .foregroundColor(AppTheme.textSecondary)
            Spacer(minLength: 16)
            Text(value)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
    }
    
    @ViewBuilder
    private var toast: some View {
        if let message = viewModel.toastMessage {
            ToastView(message: message)
                .padding(.top, 10)
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.spring(), value: viewModel.toastMessage)
        }
    }
    
    private func deleteTransaction() {
        guard let transaction = transaction else { return }
        Task {
            await viewModel.deleteTransaction(transaction)
            dismiss()
        }
    }
}
