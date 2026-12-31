import SwiftUI
import YishiCore

/// The small New Task sheet: a title, three menus and Return. More opens the full form in the same sheet.
struct QuickAddSheet: View {
    let engine: PomodoroEngine
    let onSaved: (UUID) -> Void

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(UnsavedChanges.self) private var unsavedChanges: UnsavedChanges?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft = QuickAddDraft()
    @State private var editorID = UUID()
    @State private var showsFullForm = false
    @State private var contentHeight: CGFloat = 200
    @FocusState private var titleFocused: Bool

    init(engine: PomodoroEngine, onSaved: @escaping (UUID) -> Void) {
        self.engine = engine
        self.onSaved = onSaved
    }

    var body: some View {
        Group {
            if showsFullForm {
                NewTaskSheet(engine: engine, startingWith: draft, onSaved: onSaved)
            } else {
                NavigationStack { page }
                    #if os(macOS)
                    .frame(width: 400)
                    #endif
                    .modifier(ProtectsUnsavedChanges(
                        id: editorID, isSheet: true, hasChanges: draft != QuickAddDraft(),
                        question: LeaveEditorQuestion(canSave: !draft.trimmedTitle.isEmpty, isNewTask: true),
                        save: add, close: { dismiss() }
                    ))
            }
        }
        #if os(iOS)
        .presentationDetents(showsFullForm || dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(contentHeight)])
        .presentationBackground(YishiPalette.canvasBackground)
        #endif
    }

    private var page: some View {
        #if os(iOS)
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Needs more room than the keyboard leaves.
                ScrollView { content }
            } else {
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.top } action: { contentHeight = $0 }
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .navigationTitle(String(localized: "New Task", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        #else
        content
        #endif
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            #if os(macOS)
            Text("New Task", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            #endif
            titleField
            DurationChipLayout(spacing: 8) {
                TaskDueMenu(due: $draft.due, now: engine.currentDate)
                TaskImportanceMenu(score: $draft.importanceScore)
                TaskEstimateMenu(choice: Binding { EstimateChoice(minutes: draft.minutes) } set: { draft.minutes = $0.minutes })
                Button(String(localized: "More", bundle: .module)) { showsFullForm = true }
                    .taskChoiceChip(isChanged: false)
                    .accessibilityHint(Text("Opens the full form", bundle: .module))
                    .accessibilityIdentifier("task-add-more")
            }
            if draft.due.day(now: engine.currentDate, calendar: calendar) == .other {
                TaskDueRow(due: $draft.due)
            }
            placeLine
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        #if os(macOS)
        .padding(.vertical, 20)
        #else
        .padding(.top, 8)
        // On iPad the sheet floats, so no keyboard keeps the last line away from its edge.
        .padding(.bottom, UIDevice.current.userInterfaceIdiom == .phone ? 4 : 20)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "Cancel", bundle: .module)) {
                    if let unsavedChanges { unsavedChanges.cancel(editorID) } else { dismiss() }
                }
                    .accessibilityIdentifier("task-detail-cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Add", bundle: .module), action: add)
                    .disabled(draft.trimmedTitle.isEmpty)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("task-detail-save")
            }
        }
        .onAppear { titleFocused = true }
    }

    /// One line, because Return adds the task. Return that ends Chinese input stays with the input method.
    private var titleField: some View {
        let prompt = Text("What do you want to do?", bundle: .module)
        return TextField(text: $draft.title, prompt: prompt) { prompt }
            .labelsHidden()
            .focused($titleFocused)
            .onSubmit(add)
            .accessibilityIdentifier("task-detail-title")
            #if os(iOS)
            .submitLabel(.done)
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(YishiPalette.cardSurface, in: .rect(cornerRadius: 16))
            #else
            .textFieldStyle(.roundedBorder)
            .controlSize(.large)
            #endif
    }

    /// Keeps its room while it is empty, so the sheet does not jump at the first letter.
    private var placeLine: some View {
        let text = engine.place(of: draft, calendar: calendar).map { PlanningFormatting.quickAddPlace($0, locale: locale) }
        return Text(text ?? " ")
            .font(.footnote.monospacedDigit())
            .foregroundStyle(.secondary)
            .accessibilityHidden(text == nil)
            .accessibilityIdentifier("task-add-place")
    }

    private func add() {
        guard let task = engine.addTask(draft, calendar: calendar) else { return }
        onSaved(task.id)
        dismiss()
    }
}
