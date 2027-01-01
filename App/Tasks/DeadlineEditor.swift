import Core
import DesignSystem
import SwiftUI

/// The deadline popover (Plan 002): type in everyday words — "sabah 15:00", "cümə",
/// "5 dek" — and see how it was understood before applying. A small calendar is there
/// for the mouse. Return applies, Escape closes without a change.
struct DeadlineEditor: View {
    let deadline: Deadline?
    /// The same formatting as the list, so times read the same way in both places.
    let formatting: LocalizedFormatting
    let onApply: (Deadline?) -> Void
    let onClose: () -> Void

    @State private var text = ""
    @FocusState private var isFocused: Bool

    private var calendar: Calendar { formatting.calendar }

    /// What the typed text means; `nil` when it is empty or not understood.
    private var parsed: Deadline? {
        DeadlineParser().parse(text, now: .now)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                TextField(text: $text, prompt: Text("deadline.prompt")) {
                    Text("Deadline")
                }
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onSubmit(submit)

                // One quiet line: how the text was understood, or that it was not.
                Group {
                    if let parsed {
                        Text(verbatim: formatting.deadlinePreview(parsed))
                    } else if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("Didn’t understand")
                    } else if let deadline {
                        Text(verbatim: formatting.deadlinePreview(deadline))
                    } else {
                        Text(verbatim: " ")
                    }
                }
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
                .accessibilityAddTraits(.updatesFrequently)
            }

            DatePicker(selection: dayBinding, displayedComponents: .date) {
                Text("Deadline")
            }
            .datePickerStyle(.graphical)
            .labelsHidden()
            .environment(\.locale, formatting.locale)
            .environment(\.calendar, calendar)

            if deadline != nil {
                Button("Remove Deadline") {
                    onApply(nil)
                    onClose()
                }
                .buttonStyle(.link)
            }
        }
        .padding(Spacing.l)
        .fixedSize()
        .task {
            try? await Task.sleep(for: .milliseconds(50))
            isFocused = true
        }
    }

    /// The calendar shows the current deadline (or today); picking a day keeps the time.
    private var dayBinding: Binding<Date> {
        Binding(
            get: { (deadline?.day ?? LocalDay(.now, calendar: calendar)).startDate(in: calendar) },
            set: { date in
                onApply(Deadline(day: LocalDay(date, calendar: calendar), time: deadline?.time))
                onClose()
            }
        )
    }

    private func submit() {
        if let parsed {
            onApply(parsed)
            onClose()
        } else if text.trimmingCharacters(in: .whitespaces).isEmpty {
            onClose()
        }
        // Not understood: stay open, the line above says so.
    }
}

