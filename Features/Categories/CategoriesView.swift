import SwiftUI

struct CategoriesView: View {
    @StateObject private var viewModel = CategoryViewModel()
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var showEditorSheet = false
    
    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.categories.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.categories.isEmpty {
                    emptyState
                } else {
                    categoryList
                }
            }
            .navigationTitle("Categories")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        viewModel.startAdding()
                        showEditorSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(AppTheme.primaryIndigo)
                    }
                }
            }
            .sheet(isPresented: $showEditorSheet) {
                AddCategoryView(viewModel: viewModel)
            }
            .overlay(alignment: .top) {
                if let toast = viewModel.toastMessage {
                    ToastView(message: toast)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .animation(.spring(), value: viewModel.toastMessage)
                }
            }
            .onAppear {
                if let uid = authViewModel.currentUser?.id {
                    viewModel.setUserId(uid)
                    Task { await viewModel.fetchCategories() }
                }
            }
        }
    }
    
    // MARK: - List
    private var categoryList: some View {
        List {
            Section("Expense Categories") {
                ForEach(viewModel.expenseCategories) { category in
                    categoryRow(category)
                }
            }
            
            Section {
                ForEach(viewModel.incomeCategories) { category in
                    categoryRow(category)
                }
            } header: {
                Text("Income Categories")
            } footer: {
                Text("Tap a custom category to edit it. Default categories cannot be edited or deleted.")
            }
        }
    }
    
    // Default category ki row sirf dikhti hai; custom category par tap = edit, swipe = edit/delete
    @ViewBuilder
    private func categoryRow(_ category: Category) -> some View {
        if category.isDefault {
            CategoryRow(category: category)
        } else {
            Button {
                beginEditing(category)
            } label: {
                HStack {
                    CategoryRow(category: category)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(AppTheme.textSecondary)
                }
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .trailing) {
                Button("Delete", role: .destructive) {
                    Task { await viewModel.deleteCategory(category) }
                }
                .tint(AppTheme.expenseRed)
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button("Edit") {
                    beginEditing(category)
                }
                .tint(AppTheme.primaryIndigo)
            }
        }
    }
    
    private func beginEditing(_ category: Category) {
        viewModel.startEditing(category)
        showEditorSheet = true
    }
    
    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tag.slash")
                .font(.system(size: 50))
                .foregroundColor(AppTheme.textSecondary)
            Text("No categories yet")
                .font(.headline)
            Text("Tap + to add your first category")
                .font(.subheadline)
                .foregroundColor(AppTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Category Row Component
struct CategoryRow: View {
    let category: Category
    
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: category.iconName)
                .font(.body)
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(Color(hex: category.colorHex))
                .clipShape(Circle())
            
            Text(category.name)
                .font(.subheadline)
            
            Spacer()
            
            if category.isDefault {
                Text("Default")
                    .font(.caption2)
                    .foregroundColor(AppTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppTheme.fieldBackground)
                    .clipShape(Capsule())
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Hex Color Helper (poori app me yahi se use hota hai)
extension Color {
    init(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")
        
        var rgb: UInt64 = 0
        Scanner(string: hexSanitized).scanHexInt64(&rgb)
        
        let r = Double((rgb & 0xFF0000) >> 16) / 255.0
        let g = Double((rgb & 0x00FF00) >> 8) / 255.0
        let b = Double(rgb & 0x0000FF) / 255.0
        
        self.init(red: r, green: g, blue: b)
    }
}
