import SwiftUI
import YishiCore

struct TaskStepsSection: View {
    private enum Field: Hashable {
        case add
        case title(UUID)
        case toggle(UUID)
    }

    @Binding var steps: [TaskStep]
    @Binding var newTitle: String
    let onAllDone: () -> Void
    @FocusState private var focused: Field?
    @State private var editingCheckedStepID: UUID?

    var body: some View {
        Section {
            ForEach(steps) { step in
                stepRow(step)
            }
            .onMove { source, destination in
                steps.moveSteps(from: source, to: destination)
            }
            .onDelete { offsets in
                for index in offsets.reversed() { delete(steps[index].id) }
            }

            addRow
        } header: {
            HStack {
                Text("Steps", bundle: .module)
                Spacer()
                if !steps.isEmpty {
                    Text("\(steps.count(where: \.isDone))/\(steps.count)", bundle: .module)
                        .monospacedDigit()
                        .accessibilityLabel(TaskStepText.progress(done: steps.count(where: \.isDone), total: steps.count))
                }
            }
        }
        .onChange(of: focused) { previous, _ in
            if case .title(let id) = previous {
                commitTitle(id)
                if editingCheckedStepID == id { editingCheckedStepID = nil }
            }
            if previous == .add { addTitle() }
        }
    }

    private func stepRow(_ step: TaskStep) -> some View {
        HStack(spacing: 8) {
            stepToggle(step)
            stepTitle(step)

            Image(systemName: "line.3.horizontal")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(6)
                .draggable(step.id.uuidString)
                .accessibilityHidden(true)
        }
        .dropDestination(for: String.self) { values, _ in
            guard let from = steps.firstIndex(where: { $0.id.uuidString == values.first }),
                  let to = steps.firstIndex(where: { $0.id == step.id }), from != to else { return false }
            steps.moveSteps(from: IndexSet(integer: from), to: to > from ? to + 1 : to)
            return true
        }
        .contextMenu {
            Button(role: .destructive) {
                delete(step.id)
            } label: {
                Label(String(localized: "Delete", bundle: .module), systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func stepTitle(_ step: TaskStep) -> some View {
        if step.isDone && editingCheckedStepID != step.id {
            Button {
                editingCheckedStepID = step.id
            } label: {
                Text(step.title)
                    .strikethrough()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("task-step-completed-title")
        } else {
            stepTitleField(step)
        }
    }

    private func stepTitleField(_ step: TaskStep) -> some View {
        let prompt = Text("Step title", bundle: .module)
        let title = Binding(get: { steps.first { $0.id == step.id }?.title ?? step.title }, set: { value in
            if let index = steps.firstIndex(where: { $0.id == step.id }) { steps[index].title = value }
        })
        return TextField(text: title, prompt: prompt, axis: .vertical) { EmptyView() }
            .labelsHidden()
            .multilineTextAlignment(.leading)
            .lineLimit(1)
            .focused($focused, equals: .title(step.id))
            .foregroundStyle(step.isDone ? .secondary : .primary)
            .accessibilityLabel(prompt)
            .accessibilityIdentifier("task-step-title")
            .onAppear {
                if editingCheckedStepID == step.id { focused = .title(step.id) }
            }
            .onChange(of: step.title) { _, value in
                guard value.contains(where: \.isNewline) else { return }
                steps.editStepTitle(step.id, title: value.split(whereSeparator: \.isNewline).joined(separator: " "))
                insertNextStep(after: step.id)
            }
            .onSubmit {
                commitTitle(step.id)
                insertNextStep(after: step.id)
            }
            .submitScope()
            #if os(macOS)
            .onKeyPress(.return) {
                commitTitle(step.id)
                insertNextStep(after: step.id)
                return .handled
            }
            .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                moveSelection(step.id, press: press, focusesTitle: true)
            }
            #endif
    }

    private func stepToggle(_ step: TaskStep) -> some View {
        Toggle(isOn: Binding(get: { step.isDone }, set: { isDone in
            if case .title(let id) = focused { commitTitle(id) }
            if focused == .add { addTitle() }
            #if os(iOS)
            focused = nil
            #endif
            guard let index = steps.firstIndex(where: { $0.id == step.id }) else { return }
            steps[index].isDone = isDone
            if isDone, steps.allSatisfy(\.isDone) { onAllDone() }
        })) {
            TaskCompletionCircle(completed: step.isDone)
        }
        .toggleStyle(TaskStepCircleToggleStyle())
        .accessibilityLabel(step.title)
        .accessibilityIdentifier("task-step-toggle")
        #if os(macOS)
        .focusable()
        .focused($focused, equals: .toggle(step.id))
        .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
            moveSelection(step.id, press: press, focusesTitle: false)
        }
        .onDeleteCommand { delete(step.id) }
        .onKeyPress(.return) {
            focused = .add
            return .handled
        }
        #endif
    }

    private var addRow: some View {
        let prompt = Text("Add Step", bundle: .module)
        return HStack(spacing: 8) {
            Button {
                addTitle()
                focused = .add
            } label: {
                Image(systemName: "plus")
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Add Step", bundle: .module))

            TextField(text: $newTitle, prompt: prompt, axis: .vertical) { EmptyView() }
                .labelsHidden()
                .multilineTextAlignment(.leading)
                .lineLimit(1)
                .focused($focused, equals: .add)
                .accessibilityLabel(prompt)
                .accessibilityIdentifier("task-step-add")
                .onSubmit(addTitle)
                .submitScope()
                #if os(macOS)
                .onKeyPress(.return) {
                    addTitle()
                    return .handled
                }
                #endif
                .onChange(of: newTitle) { previous, updated in
                    guard updated.contains(where: \.isNewline) else { return }
                    let insertions = updated.difference(from: previous).insertions
                    if insertions.count == 1, case .insert(_, let character, _) = insertions.first,
                       character.isNewline {
                        newTitle = previous
                        addTitle()
                    } else {
                        steps.appendStepTitles(TaskStep.pastedTitles(updated))
                        newTitle = ""
                    }
                }
        }
    }

    private func commitTitle(_ id: UUID) {
        guard let title = steps.first(where: { $0.id == id })?.title else { return }
        steps.editStepTitle(id, title: title)
    }

    private func insertNextStep(after id: UUID) {
        if let next = steps.insertEmptyStep(after: id) { focused = .title(next) }
    }

    private func addTitle() {
        steps.appendStepTitles([newTitle])
        newTitle = ""
    }

    private func delete(_ id: UUID) {
        steps.removeAll { $0.id == id }
    }

    #if os(macOS)
    private func moveSelection(_ id: UUID, press: KeyPress, focusesTitle: Bool) -> KeyPress.Result {
        guard let from = steps.firstIndex(where: { $0.id == id }) else { return .ignored }
        let down = press.key == .downArrow
        let to = from + (down ? 1 : -1)
        guard steps.indices.contains(to) else { return .handled }
        if press.modifiers.contains(.command) {
            steps.moveSteps(from: IndexSet(integer: from), to: down ? to + 1 : to)
        } else if focusesTitle {
            let step = steps[to]
            if step.isDone { editingCheckedStepID = step.id }
            focused = .title(step.id)
        } else {
            focused = .toggle(steps[to].id)
        }
        return .handled
    }
    #endif
}

private struct TaskStepCircleToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn
            ? Text("Checked", bundle: .module)
            : Text("Unchecked", bundle: .module))
    }
}
