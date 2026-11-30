import Foundation

@MainActor
class CategoryViewModel: ObservableObject {
    
    @Published var categories: [Category] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    @Published var toastMessage: String? = nil
    
    // Form ki values (Add aur Edit dono ke liye)
    @Published var newCategoryName: String = ""
    @Published var newCategoryIcon: String = "tag.fill"
    @Published var newCategoryColorHex: String = "54A0FF"
    @Published var newCategoryType: CategoryType = .expense
    
    // nil ka matlab "naya category bana rahe hain", warna jis category ko edit kar rahe hain
    @Published var editingCategory: Category? = nil
    
    private let repository = CategoryRepository()
    private let transactionRepository = TransactionRepository()
    private let budgetRepository = BudgetRepository()
    private var userId: String?
    
    static let maxNameLength = 30
    
    func setUserId(_ id: String) {
        self.userId = id
    }
    
    func fetchCategories() async {
        guard let userId = userId else { return }
        isLoading = true
        do {
            categories = try await repository.fetchCategories(userId: userId)
        } catch {
            errorMessage = "Failed to load categories"
        }
        isLoading = false
    }
    
    var incomeCategories: [Category] {
        categories.filter { $0.type == .income }
    }
    
    var expenseCategories: [Category] {
        categories.filter { $0.type == .expense }
    }
    
    // MARK: - Form Control
    func startAdding() {
        errorMessage = nil
        clearForm()
    }
    
    func startEditing(_ category: Category) {
        errorMessage = nil
        editingCategory = category
        newCategoryName = category.name
        newCategoryIcon = category.iconName
        newCategoryColorHex = category.colorHex
        newCategoryType = category.type
    }
    
    func clearForm() {
        editingCategory = nil
        resetForm()
    }
    
    // Save button yahi call karta hai - add ya update apne aap tay ho jaata hai
    func saveCategory() async -> Bool {
        if editingCategory != nil {
            return await updateCategory()
        } else {
            return await addCategory()
        }
    }
    
    // MARK: - Add Category (naye expense category ke liye default budget bhi banata hai)
    func addCategory() async -> Bool {
        guard let userId = userId else { return false }
        errorMessage = nil
        
        let trimmedName = newCategoryName.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else {
            errorMessage = "Category name cannot be empty"
            return false
        }
        guard trimmedName.count <= CategoryViewModel.maxNameLength else {
            errorMessage = "Category name must be \(CategoryViewModel.maxNameLength) characters or less"
            return false
        }
        
        if categories.contains(where: { $0.name.lowercased() == trimmedName.lowercased() && $0.type == newCategoryType }) {
            errorMessage = "This category already exists in \(newCategoryType == .income ? "Income" : "Expense")"
            return false
        }
        
        let newCategory = Category(
            id: UUID().uuidString,
            name: trimmedName,
            iconName: newCategoryIcon,
            colorHex: newCategoryColorHex,
            type: newCategoryType,
            isDefault: false
        )
        
        do {
            try await repository.addCategory(userId: userId, category: newCategory)
            categories.append(newCategory)
            
            if newCategory.type == .expense {
                let calendar = Calendar.current
                let now = Date()
                let defaultBudget = Budget(
                    id: UUID().uuidString, categoryId: newCategory.id, categoryName: newCategory.name,
                    categoryIcon: newCategory.iconName, categoryColorHex: newCategory.colorHex,
                    monthlyLimit: 1000, month: calendar.component(.month, from: now),
                    year: calendar.component(.year, from: now), notifiedThresholds: []
                )
                try? await budgetRepository.setBudget(userId: userId, budget: defaultBudget)
            }
            
            showToast("Category Added! ✅")
            resetForm()
            return true
        } catch {
            errorMessage = "Failed to add category"
            return false
        }
    }
    
    // MARK: - Update Category
    func updateCategory() async -> Bool {
        guard let userId = userId, let original = editingCategory else { return false }
        errorMessage = nil
        
        guard !original.isDefault else {
            errorMessage = "Default categories cannot be edited"
            return false
        }
        
        let trimmedName = newCategoryName.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else {
            errorMessage = "Category name cannot be empty"
            return false
        }
        guard trimmedName.count <= CategoryViewModel.maxNameLength else {
            errorMessage = "Category name must be \(CategoryViewModel.maxNameLength) characters or less"
            return false
        }
        
        // Apne aap ko chhodkar baaki categories se naam match na ho
        let duplicate = categories.contains {
            $0.id != original.id && $0.type == original.type && $0.name.lowercased() == trimmedName.lowercased()
        }
        if duplicate {
            errorMessage = "This category already exists in \(original.type == .income ? "Income" : "Expense")"
            return false
        }
        
        // Type nahi badalte (badalne se purani transactions ka matlab bigad jaata)
        var updated = original
        updated.name = trimmedName
        updated.iconName = newCategoryIcon
        updated.colorHex = newCategoryColorHex
        
        do {
            // Same id par save karne se purani row overwrite hoti hai
            try await repository.addCategory(userId: userId, category: updated)
            
            if let index = categories.firstIndex(where: { $0.id == original.id }) {
                categories[index] = updated
            }
            
            await propagateCategoryChange(updated, userId: userId)
            
            showToast("Category Updated! ✅")
            return true
        } catch {
            errorMessage = "Failed to update category"
            return false
        }
    }
    
    // Is category ki purani transactions aur is mahine ke budget me bhi naya naam/icon/color daal do,
    // kyunki wahan yeh details alag se saved rehti hain
    private func propagateCategoryChange(_ category: Category, userId: String) async {
        if let allTransactions = try? await transactionRepository.fetchTransactions(userId: userId) {
            var changed: [Transaction] = []
            for transaction in allTransactions where transaction.categoryId == category.id {
                var updated = transaction
                updated.categoryName = category.name
                updated.categoryIcon = category.iconName
                updated.categoryColorHex = category.colorHex
                updated.updatedAt = Date()
                changed.append(updated)
            }
            if !changed.isEmpty {
                try? await transactionRepository.updateTransactions(userId: userId, transactions: changed)
            }
        }
        
        let calendar = Calendar.current
        let now = Date()
        let month = calendar.component(.month, from: now)
        let year = calendar.component(.year, from: now)
        
        if let budgets = try? await budgetRepository.fetchBudgets(userId: userId, month: month, year: year) {
            for budget in budgets where budget.categoryId == category.id {
                var updated = budget
                updated.categoryName = category.name
                updated.categoryIcon = category.iconName
                updated.categoryColorHex = category.colorHex
                try? await budgetRepository.setBudget(userId: userId, budget: updated)
            }
        }
    }
    
    // MARK: - Delete Category
    func deleteCategory(_ category: Category) async {
        guard let userId = userId else { return }
        guard !category.isDefault else {
            errorMessage = "Default categories cannot be deleted"
            return
        }
        
        do {
            try await repository.deleteCategory(userId: userId, categoryId: category.id)
            categories.removeAll { $0.id == category.id }
        } catch {
            errorMessage = "Failed to delete category"
        }
    }
    
    private func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            toastMessage = nil
        }
    }
    
    private func resetForm() {
        newCategoryName = ""
        newCategoryIcon = "tag.fill"
        newCategoryColorHex = "54A0FF"
        newCategoryType = .expense
    }
}
