//
//  EditTransactionView.swift
//  Finace_tracker_khushi
//
//  Created by Mobile5 on 27/11/26.
//

import SwiftUI

struct EditTransactionView: View {
    @ObservedObject var viewModel: TransactionViewModel
    let transaction: Transaction
    
    @StateObject private var categoryViewModel = CategoryViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    // Form ki values: shuru me purani transaction ki values bhari hoti hain
    @State private var amountText: String
    @State private var type: CategoryType
    @State private var selectedCategoryId: String
    @State private var date: Date
    @State private var note: String
    @State private var categoriesLoaded = false
    @State private var isSaving = false
    
    init(viewModel: TransactionViewModel, transaction: Transaction) {
        self.viewModel = viewModel
        self.transaction = transaction
        _amountText = State(initialValue: EditTransactionView.formatAmount(transaction.amount))
        _type = State(initialValue: transaction.type)
        _selectedCategoryId = State(initialValue: transaction.categoryId)
        _date = State(initialValue: transaction.date)
        _note = State(initialValue: transaction.note ?? "")
    }
    
    private static func formatAmount(_ amount: Double) -> String {
        if amount.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", amount)
        }
        return String(format: "%.2f", amount)
    }
    
    // Agar purani category ab delete ho chuki hai, to bhi uska naam/icon dikhane ke liye
    private var originalCategory: Category {
        Category(
            id: transaction.categoryId, name: transaction.categoryName,
            iconName: transaction.categoryIcon, colorHex: transaction.categoryColorHex,
            type: transaction.type, isDefault: false
        )
    }
    
    private var categoryOptions: [Category] {
        let base = type == .income ? categoryViewModel.incomeCategories : categoryViewModel.expenseCategories
        if categoriesLoaded && type == transaction.type && !base.contains(where: { $0.id == transaction.categoryId }) {
            return [originalCategory] + base
        }
        return base
    }
    
    private var selectedCategory: Category? {
        categoryOptions.first { $0.id == selectedCategoryId }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $type) {
                        Text("Expense").tag(CategoryType.expense)
                        Text("Income").tag(CategoryType.income)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: type) { newType in
                        // Type badalne par category dobara chunni padti hai
                        selectedCategoryId = (newType == transaction.type) ? transaction.categoryId : ""
                    }
                }
                
                Section("Amount") {
                    TextField("0", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.title2.bold())
                }
                
                Section("Category") {
                    categoryGrid
                }
                
                Section("Date") {
                    DatePicker("Transaction Date", selection: $date, in: ...Date(), displayedComponents: .date)
                }
                
                Section("Note (Optional)") {
                    TextField("Add a note...", text: $note, axis: .vertical)
                        .lineLimit(3)
                }
                
                if let error = viewModel.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
            .navigationTitle("Edit Transaction")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    saveButton
                }
            }
            .onAppear {
                viewModel.errorMessage = nil
                if let uid = authViewModel.currentUser?.id {
                    categoryViewModel.setUserId(uid)
                    Task {
                        await categoryViewModel.fetchCategories()
                        categoriesLoaded = true
                    }
                }
            }
        }
    }
    
    // MARK: - Category Grid
    private var categoryGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
            ForEach(categoryOptions) { category in
                categoryCell(category)
            }
        }
        .padding(.vertical, 8)
    }
    
    private func categoryCell(_ category: Category) -> some View {
        VStack(spacing: 6) {
            Image(systemName: category.iconName)
                .font(.title3)
                .foregroundColor(.white)
                .frame(width: 46, height: 46)
                .background(Color(hex: category.colorHex))
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(AppTheme.primaryIndigo, lineWidth: selectedCategoryId == category.id ? 3 : 0)
                        .padding(-3)
                )
            
            Text(category.name)
                .font(.caption2)
                .lineLimit(1)
        }
        .onTapGesture {
            selectedCategoryId = category.id
        }
    }
    
    // MARK: - Save
    private var saveButton: some View {
        Button {
            save()
        } label: {
            saveButtonLabel
        }
        .disabled(isSaving)
    }
    
    @ViewBuilder
    private var saveButtonLabel: some View {
        if isSaving {
            ProgressView()
        } else {
            Text("Save").fontWeight(.bold)
        }
    }
    
    private func save() {
        viewModel.errorMessage = nil
        
        let cleaned = amountText.replacingOccurrences(of: ",", with: ".")
        guard let amount = Double(cleaned), amount > 0 else {
            viewModel.errorMessage = "Please enter a valid amount greater than zero"
            return
        }
        guard let category = selectedCategory else {
            viewModel.errorMessage = "Please select a category"
            return
        }
        
        isSaving = true
        Task {
            let success = await viewModel.updateTransaction(
                original: transaction,
                amount: amount,
                type: type,
                category: category,
                date: date,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            isSaving = false
            if success { dismiss() }
        }
    }
}
