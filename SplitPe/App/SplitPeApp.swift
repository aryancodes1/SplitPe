import SwiftUI

@main
struct SplitPeApp: App {
    @StateObject private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Typeface.applyUIKitAppearance()
        Haptics.prepare()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.settings.onboarded {
                    RootTabView()
                } else {
                    OnboardingView()
                }
            }
            .environmentObject(store)
            .accentColor(.brand)
            .font(Typeface.ui(.body))
            .onAppear { store.settings.appearance.apply() }
            .onChange(of: store.settings.appearance) { $0.apply() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                store.processRecurring()
                store.settings.appearance.apply()
            }
        }
    }
}

struct RootTabView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab = 0
    var body: some View {
        ZStack(alignment: .bottom) {
            tabs
            if let item = store.pendingUndo {
                UndoBanner(item: item)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 150)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(item.id)
            }
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            GroupsListView()
                .tabItem { Label("Groups", systemImage: "person.3.fill") }.tag(0)
            FriendsListView()
                .tabItem { Label("Friends", systemImage: "person.2.fill") }.tag(1)
            ActivityView()
                .tabItem { Label("Activity", systemImage: "clock.fill") }.tag(2)
            AccountView()
                .tabItem { Label("Account", systemImage: "person.crop.circle.fill") }.tag(3)
        }
    }
}

/// Snackbar-style Undo: visible for 8 s, then the delete becomes final.
struct UndoBanner: View {
    @EnvironmentObject var store: AppStore
    let item: AppStore.UndoItem
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "trash").font(.system(size: 15, weight: .regular)).accessibilityHidden(true)
            Text(item.message).font(Typeface.ui(.subheadline, .medium)).lineLimit(1)
            Spacer(minLength: 8)
            Button {
                withAnimation(.easeOut(duration: 0.2)) { store.undoDelete() }
                Haptics.undo()
            } label: {
                Text("Undo").font(Typeface.ui(.subheadline, .bold)).frame(minWidth: 44, minHeight: 44)
            }
        }
        .foregroundColor(.onBrand)
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(minHeight: 52)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.brand))
        .shadow(color: Color.black.opacity(0.15), radius: 10, x: 0, y: 4)
        .accessibilityElement(children: .contain)
        .onAppear {
            UIAccessibility.post(notification: .announcement, argument: "\(item.message). Undo available.")
            let id = item.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                guard store.pendingUndo?.id == id else { return }
                withAnimation(.easeIn(duration: 0.2)) { store.finalizePendingDelete() }
            }
        }
    }
}

// MARK: - Sheet routing (one sheet modifier per screen; iOS 14 breaks with several)

struct ExpensePreset {
    var groupId: UUID?
    var friendIds: [UUID] = []
}

struct SettlePreset {
    var from: UUID
    var to: UUID
    var amount: Int
    var currency: String
    var groupId: UUID?
}

enum SheetRoute: Identifiable {
    case addExpense(ExpensePreset)
    case editExpense(Expense)
    case settleUp(SettlePreset?, groupId: UUID?, friendId: UUID?)
    case newGroup
    case addFriend
    case editFriend(Person)
    case groupSettings(UUID)
    case share([Any])

    var id: String {
        switch self {
        case .addExpense: return "add"
        case .editExpense(let e): return "edit-\(e.id)"
        case .settleUp: return "settle"
        case .newGroup: return "newGroup"
        case .addFriend: return "addFriend"
        case .editFriend(let p): return "editFriend-\(p.id)"
        case .groupSettings(let id): return "settings-\(id)"
        case .share: return "share"
        }
    }
}

struct SheetHost: ViewModifier {
    @Binding var route: SheetRoute?
    @EnvironmentObject var store: AppStore

    func body(content: Content) -> some View {
        content.sheet(item: $route) { r in
            Group {
                switch r {
                case .addExpense(let p): AddExpenseView(preset: p, editing: nil)
                case .editExpense(let e): AddExpenseView(preset: ExpensePreset(groupId: e.groupId), editing: e)
                case .settleUp(let p, let g, let f): SettleUpView(preset: p, groupId: g, friendId: f)
                case .newGroup: NewGroupView()
                case .addFriend: FriendFormView(editing: nil)
                case .editFriend(let p): FriendFormView(editing: p)
                case .groupSettings(let id): GroupSettingsView(groupId: id)
                case .share(let items): ShareSheet(items: items)
                }
            }
            .environmentObject(store)
            .accentColor(.brand)
            .font(Typeface.ui(.body))
        }
    }
}

extension View {
    func sheetHost(_ route: Binding<SheetRoute?>) -> some View { modifier(SheetHost(route: route)) }
}
