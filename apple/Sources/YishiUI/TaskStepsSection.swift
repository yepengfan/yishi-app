import SwiftUI
import YishiCore

/// The steps of a task, queue item, or step: rows that open each step's page, plus "Add Step".
struct TaskStepsSection: View {
    private enum Field: Hashable {
        case add
        case toggle(UUID)
    }

    @Bindable var model: StepEditorModel
    let parentID: UUID?
    @FocusState private var focused: Field?

    var body: some View {
        let steps = model.steps.children(of: parentID)
        Section {
            ForEach(steps) { step in
                stepRow(step)
            }
            .onMove { source, destination in
                model.steps.moveSteps(from: source, to: destination, under: parentID)
            }
            .onDelete { offsets in
                for index in offsets.reversed() { model.delete(steps[index].id) }
            }

            addRow
        } header: {
            HStack {
                Text("Steps", bundle: .module)
                Spacer()
                if !steps.isEmpty {
                    let done = steps.count(where: \.isDone)
                    Text("\(done)/\(steps.count)", bundle: .module)
                        .monospacedDigit()
                        .accessibilityLabel(TaskStepText.progress(done: done, total: steps.count))
                }
            }
        }
        .onChange(of: focused) { previous, _ in
            if previous == .add { model.addPendingTitle(under: parentID) }
        }
    }

    private func stepRow(_ step: TaskStep) -> some View {
        HStack(spacing: 8) {
            stepToggle(step)
            #if os(iOS)
            NavigationLink(value: StepRoute(id: step.id)) {
                stepLabel(step)
            }
            .accessibilityIdentifier("task-step-open")
            #else
            stepLabel(step)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { model.open(step.id) }
                // Focus on the first click without waiting for a second one. Otherwise a quick Return saves the editor.
                .simultaneousGesture(TapGesture().onEnded { focused = .toggle(step.id) })
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { model.open(step.id) }
                .accessibilityIdentifier("task-step-open")
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            #endif

            Image(systemName: "line.3.horizontal")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(6)
                .draggable(step.id.uuidString)
                .accessibilityHidden(true)
        }
        .dropDestination(for: String.self) { values, _ in
            let siblings = model.steps.children(of: parentID)
            guard let from = siblings.firstIndex(where: { $0.id.uuidString == values.first }),
                  let to = siblings.firstIndex(where: { $0.id == step.id }), from != to else { return false }
            model.steps.moveSteps(from: IndexSet(integer: from), to: to > from ? to + 1 : to, under: parentID)
            return true
        }
        .contextMenu {
            Button(role: .destructive) {
                model.delete(step.id)
            } label: {
                Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
            }
        }
    }

    /// The title, a gray line with the start of the notes, and the child progress.
    private func stepLabel(_ step: TaskStep) -> some View {
        let children = model.steps.children(of: step.id)
        let notes = step.notes.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(step.title)
                    .strikethrough(step.isDone)
                    .foregroundStyle(step.isDone ? .secondary : .primary)
                if !notes.isEmpty {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !children.isEmpty {
                let done = children.count(where: \.isDone)
                Text("\(done)/\(children.count)", bundle: .module)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(TaskStepText.progress(done: done, total: children.count))
            }
        }
    }

    private func stepToggle(_ step: TaskStep) -> some View {
        StepCheckbox(step: step) { isDone in
            if focused == .add { model.addPendingTitle(under: parentID) }
            #if os(iOS)
            focused = nil
            #endif
            model.setDone(step.id, isDone)
        }
        .accessibilityIdentifier("task-step-toggle")
        #if os(macOS)
        .focusable()
        .focused($focused, equals: .toggle(step.id))
        .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
            moveSelection(step.id, press: press)
        }
        .onKeyPress(keys: [.tab, Self.backTab], phases: [.down, .repeat]) { press in
            // A step that cannot move a level lets Tab and Shift-Tab move the focus as usual.
            if press.key == Self.backTab || press.modifiers.contains(.shift) {
                return model.outdent(step.id) ? .handled : .ignored
            }
            let siblings = model.steps.children(of: parentID)
            let position = siblings.firstIndex { $0.id == step.id }
            guard let position, position > 0, model.indent(step.id) else { return .ignored }
            // The step moves into the row above it, which keeps the selection.
            focused = .toggle(siblings[position - 1].id)
            return .handled
        }
        .onDeleteCommand { model.delete(step.id) }
        .onKeyPress(.return) {
            model.open(step.id)
            return .handled
        }
        #endif
    }

    private var addRow: some View {
        let prompt = Text("Add Step", bundle: .module)
        let newTitle = model.newTitle(under: parentID)
        return HStack(spacing: 8) {
            Button {
                model.addPendingTitle(under: parentID)
                focused = .add
            } label: {
                Image(systemName: "plus")
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Add Step", bundle: .module))

            TextField(text: newTitle, prompt: prompt, axis: .vertical) { EmptyView() }
                .labelsHidden()
                .multilineTextAlignment(.leading)
                .lineLimit(1)
                .focused($focused, equals: .add)
                .accessibilityLabel(prompt)
                .accessibilityIdentifier("task-step-add")
                .onSubmit { model.addPendingTitle(under: parentID) }
                .submitScope()
                #if os(macOS)
                .onKeyPress(.return) {
                    model.addPendingTitle(under: parentID)
                    return .handled
                }
                #endif
                .onChange(of: newTitle.wrappedValue) { previous, updated in
                    guard updated.contains(where: \.isNewline) else { return }
                    let insertions = updated.difference(from: previous).insertions
                    if insertions.count == 1, case .insert(_, let character, _) = insertions.first,
                       character.isNewline {
                        newTitle.wrappedValue = previous
                        model.addPendingTitle(under: parentID)
                    } else {
                        model.addPastedTitles(updated, under: parentID)
                    }
                }
        }
    }

    #if os(macOS)
    /// Shift-Tab arrives as the back-tab character instead of Tab.
    private static let backTab = KeyEquivalent("\u{19}")

    private func moveSelection(_ id: UUID, press: KeyPress) -> KeyPress.Result {
        let siblings = model.steps.children(of: parentID)
        guard let from = siblings.firstIndex(where: { $0.id == id }) else { return .ignored }
        let down = press.key == .downArrow
        let to = from + (down ? 1 : -1)
        guard siblings.indices.contains(to) else { return .handled }
        if press.modifiers.contains(.command) {
            model.steps.moveSteps(from: IndexSet(integer: from), to: down ? to + 1 : to, under: parentID)
        } else {
            focused = .toggle(siblings[to].id)
        }
        return .handled
    }
    #endif
}
