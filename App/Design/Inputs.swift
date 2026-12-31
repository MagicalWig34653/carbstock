import CarbStockCore
import SwiftUI

// Shared input building blocks: a permanent label for every field, numbers that count while typing, and the
// question before typed input is thrown away.

/// Hint inside an empty field, readable in light and dark (the system placeholder is too faint).
func inputHint(_ text: String) -> Text { Text(text).foregroundStyle(Color.muted) }

/// A text field with its label next to it, which stays when the field is filled.
struct LabeledTextField: View {
    let label: String
    let prompt: String
    @Binding var text: String
    var missing = false
    var axis = Axis.horizontal

    init(_ label: String, prompt: String, text: Binding<String>, missing: Bool = false, axis: Axis = .horizontal) {
        self.label = label
        self.prompt = prompt
        _text = text
        self.missing = missing
        self.axis = axis
    }

    var body: some View {
        LabeledContent(label) {
            // LabeledContent names the field; a second label would be read twice. The identifier is for UI tests.
            TextField("", text: $text, prompt: inputHint(prompt), axis: axis).seamField(missing: missing)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier(label)
        }
    }
}

/// A number field whose value follows every keystroke. `TextField(value:format:)` only writes when editing ends,
/// so a sheet could be closed, or a mode switched, before the typed number counted.
struct NumberField<Value: Equatable>: View {
    private let label: String
    private let prompt: String
    @Binding private var value: Value?
    private let format: (Value) -> String
    private let parse: (String) -> Value?
    @State private var text = ""

    private init(_ label: String, prompt: String, value: Binding<Value?>,
                 format: @escaping (Value) -> String, parse: @escaping (String) -> Value?) {
        self.label = label
        self.prompt = prompt
        _value = value
        self.format = format
        self.parse = parse
    }

    private var canonical: String { value.map(format) ?? "" }

    var body: some View {
        TextField("", text: $text, prompt: inputHint(prompt))
            .seamField()
            .accessibilityIdentifier(label)
            .onAppear { text = canonical }
            // Only what differs from the value was typed; the text set from the value must not write back rounded.
            .onChange(of: text) { if text != canonical { value = parse(text) } }
            // Changed from outside (stepper, suggestion): show it.
            .onChange(of: value) { if parse(text) != value { text = canonical } }
    }
}

extension NumberField where Value == Int {
    init(_ label: String, prompt: String, value: Binding<Int?>) {
        self.init(label, prompt: prompt, value: value, format: { $0.formatted() },
                  parse: { try? Int($0, format: .number) })
    }
}

extension NumberField where Value == Double {
    init(_ label: String, prompt: String, value: Binding<Double?>, fraction: ClosedRange<Int>? = nil) {
        let style = fraction.map { FloatingPointFormatStyle<Double>.number.precision(.fractionLength($0)) } ?? .number
        self.init(label, prompt: prompt, value: value, format: { $0.formatted(style) },
                  parse: { try? Double($0, format: .number) })
    }
}

/// A booking quantity: typed or counted up and down with the stepper.
struct QuantityRow: View {
    @Binding var quantity: Int?
    let range: ClosedRange<Int>
    let unit: BaseUnit

    var body: some View {
        let label = unit == .gram ? "Menge (g)" : "Menge (Stück)"
        // No LabeledContent: around a stepper it takes over the keys' accessibility, so the field is named here.
        HStack(spacing: 8) {
            Text(label).accessibilityHidden(true)
            NumberField(label, prompt: "Pflicht", value: $quantity)
                .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                .accessibilityLabel(label)
            Stepper(label, value: Binding(get: { quantity ?? 0 }, set: { quantity = $0 }), in: range)
                .labelsHidden()
                .foilControl()
                .lockedMinus((quantity ?? 0) <= range.lowerBound)
        }
    }
}

extension View {
    /// For input sheets: with input, swiping the sheet away is off and "Abbrechen" asks (set `asking`) before closing.
    func discardGuard(_ hasInput: Bool, asking: Binding<Bool>, title: String = "Eingaben verwerfen?",
                      message: String = "Die Eingaben sind noch nicht gesichert.", discard: @escaping () -> Void) -> some View {
        interactiveDismissDisabled(hasInput)
            .alert(title, isPresented: asking) {
                Button("Verwerfen", role: .destructive, action: discard)
                Button("Weiter bearbeiten", role: .cancel) {}
            } message: { Text(message) }
    }

    /// The question before something is deleted; `item` is what the user asked to delete.
    func removalAlert<Item>(_ item: Binding<Item?>, title: @escaping (Item) -> String, button: @escaping (Item) -> String,
                            message: @escaping (Item) -> String, remove: @escaping (Item) -> Void) -> some View {
        alert(item.wrappedValue.map(title) ?? "", isPresented: Binding(
            get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }),
            presenting: item.wrappedValue) { pending in
            Button(button(pending), role: .destructive) { remove(pending) }
            Button("Abbrechen", role: .cancel) {}
        } message: { Text(message($0)) }
    }
}
