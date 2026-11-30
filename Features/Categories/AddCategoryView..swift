import SwiftUI

struct AddCategoryView: View {
    @ObservedObject var viewModel: CategoryViewModel
    @Environment(\.dismiss) private var dismiss
    
    private let availableIcons = [
        "tag.fill", "fork.knife", "car.fill", "popcorn.fill", "bag.fill",
        "doc.text.fill", "cross.case.fill", "banknote.fill", "house.fill",
        "gift.fill", "airplane", "book.fill", "gamecontroller.fill",
        "pawprint.fill", "graduationcap.fill", "wrench.fill"
    ]
    
    private let availableColors = [
        "FF9F43", "54A0FF", "A55EEA", "FD79A8", "778CA3",
        "26DE81", "20BF6B", "EE5A6F", "FC5C65", "45AAF2"
    ]
    
    private let gridColumns = Array(repeating: GridItem(.flexible()), count: 5)
    
    private var isEditing: Bool {
        viewModel.editingCategory != nil
    }
    
    private var nameLength: Int {
        viewModel.newCategoryName.count
    }
    
    private var isNameTooLong: Bool {
        nameLength > CategoryViewModel.maxNameLength
    }
    
    var body: some View {
        NavigationStack {
            Form {
                detailsSection
                iconSection
                colorSection
                
                if let error = viewModel.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
            .navigationTitle(isEditing ? "Edit Category" : "Add Category")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        Task {
                            let success = await viewModel.saveCategory()
                            if success { dismiss() }
                        }
                    }
                    .fontWeight(.bold)
                    .disabled(isNameTooLong)
                }
            }
            .onDisappear {
                // Sheet kaise bhi band ho (Save, Cancel, ya neeche kheench kar), form saaf ho jaaye
                viewModel.clearForm()
            }
        }
    }
    
    private var detailsSection: some View {
        Section {
            TextField("Category Name", text: $viewModel.newCategoryName)
            
            // Naam ki lambai ka counter aur limit se zyada hone par laal warning
            HStack {
                if isNameTooLong {
                    Label("Maximum \(CategoryViewModel.maxNameLength) characters allowed", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(AppTheme.expenseRed)
                }
                Spacer()
                Text("\(nameLength)/\(CategoryViewModel.maxNameLength)")
                    .font(.caption)
                    .foregroundColor(isNameTooLong ? AppTheme.expenseRed : AppTheme.textSecondary)
                    .accessibilityLabel("\(nameLength) of \(CategoryViewModel.maxNameLength) characters")
            }
            
            Picker("Type", selection: $viewModel.newCategoryType) {
                Text("Expense").tag(CategoryType.expense)
                Text("Income").tag(CategoryType.income)
            }
            .pickerStyle(.segmented)
            .disabled(isEditing)
        } header: {
            Text("Category Details")
        } footer: {
            if isEditing {
                Text("The category type cannot be changed after it is created.")
            }
        }
    }
    
    private var iconSection: some View {
        Section("Choose Icon") {
            LazyVGrid(columns: gridColumns, spacing: 16) {
                ForEach(availableIcons, id: \.self) { icon in
                    iconCell(icon)
                }
            }
            .padding(.vertical, 8)
        }
    }
    
    private func iconCell(_ icon: String) -> some View {
        let isSelected = viewModel.newCategoryIcon == icon
        return Image(systemName: icon)
            .font(.title2)
            .foregroundColor(isSelected ? .white : AppTheme.primaryIndigo)
            .frame(width: 44, height: 44)
            .background(isSelected ? Color(hex: viewModel.newCategoryColorHex) : AppTheme.fieldBackground)
            .clipShape(Circle())
            .onTapGesture {
                viewModel.newCategoryIcon = icon
            }
    }
    
    private var colorSection: some View {
        Section("Choose Color") {
            LazyVGrid(columns: gridColumns, spacing: 16) {
                ForEach(availableColors, id: \.self) { colorHex in
                    colorCell(colorHex)
                }
            }
            .padding(.vertical, 8)
        }
    }
    
    private func colorCell(_ colorHex: String) -> some View {
        Circle()
            .fill(Color(hex: colorHex))
            .frame(width: 40, height: 40)
            .overlay(
                Circle()
                    .stroke(Color.primary, lineWidth: viewModel.newCategoryColorHex == colorHex ? 3 : 0)
            )
            .onTapGesture {
                viewModel.newCategoryColorHex = colorHex
            }
    }
}
