import Observation
import SwiftUI
import YishiCore

/// Navigation value that pushes one step's detail page.
struct StepRoute: Hashable {
    let id: UUID
}

/// A check in the task or queue item editor that also changed other steps and can be undone.
struct StepEditorUndo: Identifiable {
    let id = UUID()
    let change: StepCheckChange
    let message: String
    let title: String
}

/// Draft steps of the task or queue item being edited, shared by every step page the editor pushes.
/// The tree rules live in `YishiCore`; this keeps only the editor's unsaved state.
@MainActor @Observable
final class StepEditorModel {
    var steps: [TaskStep]
    var path: [StepRoute] = []
    var undo: StepEditorUndo?
    var confirmingCompletion = false
    /// False for a completed owner or a draft without a title, so checking every step does not ask to complete it.
    var canCompleteOwner = true
    private var newTitles: [UUID?: String] = [:]
    private var savedTitles: [UUID: String]

    init(steps: [TaskStep]) {
        self.steps = steps
        savedTitles = Dictionary(uniqueKeysWithValues: steps.map { ($0.id, $0.title) })
    }

    func newTitle(under parentID: UUID?) -> Binding<String> {
        Binding(get: { self.newTitles[parentID] ?? "" }, set: { self.newTitles[parentID] = $0 })
    }

    func title(of id: UUID) -> Binding<String> {
        Binding(get: { self.steps.step(id)?.title ?? "" }, set: { value in
            if let index = self.steps.firstIndex(where: { $0.id == id }) { self.steps[index].title = value }
        })
    }

    func notes(of id: UUID) -> Binding<String> {
        Binding(get: { self.steps.step(id)?.notes ?? "" }, set: { value in
            if let index = self.steps.firstIndex(where: { $0.id == id }) { self.steps[index].notes = value }
        })
    }

    func addPendingTitle(under parentID: UUID?) {
        let title = newTitles[parentID] ?? ""
        restructure { $0.appendStepTitles([title], under: parentID) }
        newTitles[parentID] = nil
        rememberAddedTitles()
    }

    func addPastedTitles(_ text: String, under parentID: UUID?) {
        restructure { $0.appendStepTitles(TaskStep.pastedTitles(text), under: parentID) }
        newTitles[parentID] = nil
        rememberAddedTitles()
    }

    /// A step added in this edit keeps its first title when its field is cleared, like a saved step.
    private func rememberAddedTitles() {
        for step in steps where savedTitles[step.id] == nil { savedTitles[step.id] = step.title }
    }

    /// Keeps the previous title when a step page's title is cleared, so a step with notes or
    /// children is never removed by an empty field.
    func commitTitle(of id: UUID) {
        guard let index = steps.firstIndex(where: { $0.id == id }) else { return }
        let title = steps[index].title.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty {
            steps[index].title = savedTitles[id] ?? steps[index].title
        } else {
            steps[index].title = title
            savedTitles[id] = title
        }
    }

    /// Applies a checkbox change with the nested check rules. Returns true when it asks to complete the owner.
    @discardableResult
    func setDone(_ id: UUID, _ isDone: Bool) -> Bool {
        guard isDone else {
            steps.uncheckStep(id)
            confirmingCompletion = false
            return false
        }
        guard let change = steps.checkStep(id) else { return false }
        if steps.hasDoneAllTopLevelSteps, canCompleteOwner {
            undo = nil
            confirmingCompletion = true
            return true
        }
        if change.checkedDescendants || change.autoCheckedAncestorID != nil, let step = steps.step(id) {
            let ancestor = change.autoCheckedAncestorID.flatMap { steps.step($0)?.title }
            undo = StepEditorUndo(
                change: change,
                message: TaskStepText.checked(step.title, autoChecked: ancestor, withDescendants: change.checkedDescendants),
                title: step.title
            )
        }
        return false
    }

    func undoLastCheck() {
        guard let undo else { return }
        steps.revertCheck(undo.change)
        self.undo = nil
    }

    func delete(_ id: UUID) {
        restructure { $0.deleteStep(id) }
        let remaining = Set(steps.map(\.id))
        path.removeAll { !remaining.contains($0.id) }
    }

    /// Returns false when there is no step above to move into.
    @discardableResult
    func indent(_ id: UUID) -> Bool { restructure { $0.indentStep(id) } }

    /// Returns false for a top-level step.
    @discardableResult
    func outdent(_ id: UUID) -> Bool { restructure { $0.outdentStep(id) } }

    /// An add, delete, indent or outdent drops the undo of an earlier check, whose message describes steps that
    /// have changed since. One that leaves every top-level step done asks to complete the owner, as
    /// checking the last step does.
    @discardableResult
    private func restructure<Result>(_ edit: (inout [TaskStep]) -> Result) -> Result {
        let before = steps
        let result = edit(&steps)
        if steps != before { undo = nil }
        if !before.hasDoneAllTopLevelSteps, steps.hasDoneAllTopLevelSteps, canCompleteOwner {
            undo = nil
            confirmingCompletion = true
        }
        return result
    }

    func open(_ id: UUID) { path.append(StepRoute(id: id)) }

    func goBack() { _ = path.popLast() }

    /// The page behind the current one: the task or queue item, or the parent step.
    func parentTitle(ownerTitle: String) -> String {
        if let parent = path.dropLast().last.flatMap({ steps.step($0.id) }) { return parent.title }
        return ownerTitle.isEmpty ? String(localized: "Steps", bundle: .module) : ownerTitle
    }

    static func pageEdge(from previous: Int, to depth: Int) -> Edge { depth < previous ? .leading : .trailing }

    static func pageAnimation(reduceMotion: Bool) -> Animation? { reduceMotion ? nil : .smooth(duration: 0.3) }

    /// The steps to save, including titles still typed in an "Add Step" field.
    func committedSteps() -> [TaskStep] {
        var result = steps
        for step in steps {
            let title = step.title.trimmingCharacters(in: .whitespacesAndNewlines)
            result.editStepTitle(step.id, title: title.isEmpty ? savedTitles[step.id] ?? "" : title)
            result.editStepNotes(step.id, notes: step.notes)
        }
        for (parentID, title) in newTitles { result.appendStepTitles([title], under: parentID) }
        return result
    }
}

/// Hosts the step pages of a task or queue item editor: navigation between levels, the undo toast for
/// cascading checks, and the confirmation after the last top-level step.
///
/// iOS pushes pages on a `NavigationStack`. On macOS a stack inside an inspector pushes over the whole
/// detail column, hiding the list and the inspector, so `StepEditorPager` swaps pages in place.
struct StepEditorNavigation<Content: View>: View {
    @Bindable var model: StepEditorModel
    let ownerTitle: String
    let completeLabel: String
    /// False for a completed owner or a draft without a title, which have nothing to complete.
    let canComplete: Bool
    let onComplete: () -> Void
    let content: Content

    init(
        model: StepEditorModel, ownerTitle: String, completeLabel: String, canComplete: Bool,
        onComplete: @escaping () -> Void, @ViewBuilder content: () -> Content
    ) {
        self.model = model
        self.ownerTitle = ownerTitle
        self.completeLabel = completeLabel
        self.canComplete = canComplete
        self.onComplete = onComplete
        self.content = content()
    }

    var body: some View {
        pages.overlay(alignment: .bottom) {
            if let undo = model.undo {
                TaskUndoToastPill(
                    message: undo.message,
                    undoLabel: String(localized: "Undo checking \(undo.title)", bundle: .module),
                    undoID: "task-step-undo",
                    onUndo: { withAnimation { model.undoLastCheck() } }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .task(id: undo.id) {
                    try? await Task.sleep(for: .seconds(CompletedTaskUndoNotice.defaultDisplayDuration))
                    guard !Task.isCancelled, model.undo?.id == undo.id else { return }
                    withAnimation { model.undo = nil }
                }
            }
        }
        .confirmTaskStepCompletion(
            ownerTitle, completeLabel: completeLabel,
            isPresented: Binding(
                get: { model.confirmingCompletion && canComplete }, set: { model.confirmingCompletion = $0 }
            ),
            complete: onComplete
        )
        .onChange(of: canComplete, initial: true) { _, value in model.canCompleteOwner = value }
    }

    private var pages: some View {
        #if os(macOS)
        StepEditorPager(model: model, ownerTitle: ownerTitle) { content }
        #else
        NavigationStack(path: $model.path) {
            content
                .navigationDestination(for: StepRoute.self) { route in
                    StepDetailPage(model: model, stepID: route.id)
                }
        }
        #endif
    }
}

#if os(macOS)
/// Swaps the editor and its step pages in place with the system push transition.
private struct StepEditorPager<Content: View>: View {
    let model: StepEditorModel
    let ownerTitle: String
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: [StepRoute] = []
    @State private var edge = Edge.trailing

    var body: some View {
        ZStack {
            if let route = shown.last {
                VStack(spacing: 0) {
                    backButton
                    StepDetailPage(model: model, stepID: route.id)
                }
                .id(route.id)
                .transition(.push(from: edge))
            } else {
                content.transition(.push(from: edge))
            }
        }
        .clipped()
        .onChange(of: model.path) { previous, path in
            // The page on screen needs the new edge before it leaves, so the swap follows one update later.
            edge = StepEditorModel.pageEdge(from: previous.count, to: path.count)
            Task { withAnimation(StepEditorModel.pageAnimation(reduceMotion: reduceMotion)) { shown = path } }
        }
    }

    private var backButton: some View {
        StepBackButton(title: model.parentTitle(ownerTitle: ownerTitle)) { model.goBack() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 12)
    }
}

/// Returns to the page named by its title.
struct StepBackButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        let help = String(localized: "Back to \(title)", bundle: .module)
        Button(action: action) {
            Label(title, systemImage: "chevron.backward")
                .lineLimit(1)
        }
        .buttonStyle(.borderless)
        .keyboardShortcut("[", modifiers: .command)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier("step-back")
    }
}
#endif

/// Cancel and Save pinned below an inspector's pages, so they act on the whole task or item at any depth.
struct EditorActionBar<Cancel: View, Save: View>: View {
    @ViewBuilder let cancel: Cancel
    @ViewBuilder let save: Save

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                cancel
                Spacer()
                save.buttonStyle(.borderedProminent)
            }
            .padding(12)
        }
        .background(.bar)
    }
}

/// One step's own page, laid out like the task detail: title with its checkbox, notes, and its steps.
struct StepDetailPage: View {
    @Bindable var model: StepEditorModel
    let stepID: UUID
    @FocusState private var titleFocused: Bool

    var body: some View {
        Form {
            if let step = model.steps.step(stepID) {
                Section {
                    HStack(spacing: 8) {
                        StepCheckbox(step: step) { model.setDone(stepID, $0) }
                            .accessibilityIdentifier("step-detail-toggle")
                        TextField(text: model.title(of: stepID), prompt: Text("Step title", bundle: .module), axis: .vertical) {
                            EmptyView()
                        }
                        .labelsHidden()
                        .lineLimit(1...3)
                        .strikethrough(step.isDone)
                        .foregroundStyle(step.isDone ? .secondary : .primary)
                        .focused($titleFocused)
                        .accessibilityLabel(Text("Step title", bundle: .module))
                        .accessibilityIdentifier("step-detail-title")
                        .onSubmit { model.commitTitle(of: stepID) }
                        .onChange(of: step.title) { _, value in
                            // A vertical field inserts Return instead of submitting.
                            if value.contains(where: \.isNewline) {
                                model.commitTitle(of: stepID)
                                titleFocused = false
                            }
                        }
                    }
                    TaskNotesField(notes: model.notes(of: stepID), identifier: "step-detail-notes")
                }

                TaskStepsSection(model: model, parentID: stepID)
            }
        }
        .formStyle(.grouped)
        .scrollDismissesKeyboard(.interactively)
        #if os(iOS)
        .navigationTitle(String(localized: "Step", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: titleFocused) { _, focused in
            if !focused { model.commitTitle(of: stepID) }
        }
        .onDisappear { model.commitTitle(of: stepID) }
    }
}

/// The circular checkbox shared by step rows, step pages, and the timer's current step.
struct StepCheckbox: View {
    let step: TaskStep
    let onChange: (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { step.isDone }, set: { onChange($0) })) {
            TaskCompletionCircle(completed: step.isDone)
        }
        .toggleStyle(TaskStepCircleToggleStyle())
        .accessibilityLabel(step.title)
    }
}

struct TaskStepCircleToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn
            ? Text("Checked", bundle: .module)
            : Text("Unchecked", bundle: .module))
    }
}
