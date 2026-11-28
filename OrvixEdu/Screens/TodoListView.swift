import SwiftUI

struct TodoListView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var todos: [TodoItem] = []
    @State private var newTaskText: String = ""

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    private var storageKey: String {
        let id = appState.currentEmail.isEmpty ? "guest" : appState.currentEmail
        return appState.scopedKey("todo_list_\(id)")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        TextField(appState.t("todo_placeholder"), text: $newTaskText)
                            .inputStyle(theme: theme)
                            .onSubmit { addTodo() }

                        Button {
                            addTodo()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title)
                                .foregroundStyle(theme.accent)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 10)

                    if todos.isEmpty {
                        OrvixEmptyState(
                            systemImage: "checklist",
                            title: appState.t("todo_empty"),
                            subtitle: "",
                            theme: theme
                        )
                        Spacer()
                    } else {
                        List {
                            ForEach(todos) { item in
                                HStack(spacing: 12) {
                                    Button {
                                        toggle(item.id)
                                    } label: {
                                        Image(systemName: item.completed ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(item.completed ? .green : theme.textSecondary)
                                    }
                                    Text(item.text)
                                        .strikethrough(item.completed)
                                        .foregroundStyle(item.completed ? theme.textSecondary : theme.textPrimary)
                                    Spacer()
                                }
                                .listRowBackground(theme.surface)
                            }
                            .onDelete { offsets in
                                todos.remove(atOffsets: offsets)
                                save()
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle(appState.t("todo_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(appState.t("close")) { dismiss() } }
            }
            .onAppear { load() }
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([TodoItem].self, from: data) else {
            todos = []
            return
        }
        todos = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(todos) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func addTodo() {
        let t = newTaskText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        todos.insert(TodoItem(id: Date().timeIntervalSince1970 * 1000, text: t, completed: false), at: 0)
        newTaskText = ""
        save()
        HapticService.impact(.light)
    }

    private func toggle(_ id: Double) {
        if let idx = todos.firstIndex(where: { $0.id == id }) {
            todos[idx].completed.toggle()
            save()
            HapticService.selection()
        }
    }
}
