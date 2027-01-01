#if os(iOS)
import SwiftUI

/// The iPhone and iPad task list. It is a native `List` so Today rows use the system reorder interaction.
struct PlanningTaskScrollView<Header: View, Rows: View, Footer: View>: View {
    @Binding var target: PlanningScrollTarget?
    let onUserInteraction: () -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let rows: () -> Rows
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        ScrollViewReader { proxy in
            List {
                header()
                    .planningListRow(horizontal: 0, spacing: 0)
                Color.clear
                    .frame(height: 2)
                    .accessibilityHidden(true)
                    .id(PlanningScrollTarget.top)
                    .planningListRow(spacing: 0)
                Group {
                    rows()
                    footer()
                }
                .simultaneousGesture(TapGesture().onEnded(onUserInteraction))
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .onScrollPhaseChange { _, phase in
                if phase == .interacting || phase == .decelerating {
                    onUserInteraction()
                }
            }
            .accessibilityIdentifier("task-planning-scroll")
            .onChange(of: target, initial: true) { _, target in
                guard let target else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    target.scroll(proxy)
                }
                self.target = nil
            }
        }
    }
}
#endif
