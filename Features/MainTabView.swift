import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var selectedTab: Int = 0
    @State private var dashboardPath = NavigationPath()
    
    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(path: $dashboardPath)
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(0)
            
            TransactionsListView()
                .tabItem {
                    Label("Transactions", systemImage: "list.bullet")
                }
                .tag(1)
            
            BudgetsView()
                .tabItem {
                    Label("Budgets", systemImage: "chart.pie.fill")
                }
                .tag(2)
            
            ChartsView()
                .tabItem {
                    Label("Charts", systemImage: "chart.line.uptrend.xyaxis")
                }
                .tag(3)
            
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(4)
        }
        .tint(AppTheme.primaryIndigo)
        .onChange(of: selectedTab) { newValue in
            if newValue == 0 {
                dashboardPath = NavigationPath()
            }
        }
        .task {
            // App khulte hi: pehle pichhle offline session ka pending data bhejo, phir recurring chalao
            await SyncManager.shared.pushPendingForCurrentUser()
            if let uid = authViewModel.currentUser?.id {
                await RecurringEngine.shared.processRecurringRules(userId: uid)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .connectivityRestored)) { _ in
            // Internet wapas aaya: ruki hui recurring transactions ab generate karo
            Task {
                if let uid = authViewModel.currentUser?.id {
                    await RecurringEngine.shared.processRecurringRules(userId: uid)
                }
            }
        }
    }
}
