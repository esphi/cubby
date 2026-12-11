import SwiftUI

// Cubby'nin kendi denetimleri. macOS'un hazır denetimleri etkin olmayan pencerede griye döner;
// çentik paneli de çoğu zaman etkin değildir, açık anahtar kapalı gibi görünür.
// Basılıyken cama dönüşen topuz fikri: Liquid Glass UI (MIT, Bilal Abdullah Gürşen).

enum Tone {
    static let accent = Color(hex: "#7CC4FF")
    static let on = Color(hex: "#4C9BE8")
    static let well = Color.white.opacity(0.09)
}

/// macOS 26 ve sonrasında gerçek cam, öncesinde sade yarı saydam dolgu.
private struct Glass: View {
    var clear = false
    var body: some View {
        if #available(macOS 26.0, *) {
            Color.clear.glassEffect(clear ? .clear : .regular, in: .capsule)
        } else {
            Capsule().fill(Color.white.opacity(clear ? 0.35 : 0.18))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
        }
    }
}

/// Dururken beyaz, basılıyken cam olan topuz.
private struct Knob: View {
    let pressed: Bool
    let size: CGSize
    var body: some View {
        ZStack {
            Glass(clear: true).opacity(pressed ? 1 : 0)
            Capsule().fill(.white).opacity(pressed ? 0.25 : 1)
                .shadow(color: .black.opacity(0.28), radius: 1.5, y: 0.5)
        }
        .frame(width: size.width, height: size.height)
        .scaleEffect(pressed ? 1.3 : 1)
    }
}

struct CubbySwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            VStack(alignment: .leading, spacing: 2) { configuration.label }
        }
        .buttonStyle(Row(isOn: configuration.isOn))
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }

    private struct Row: ButtonStyle {
        let isOn: Bool
        @Environment(\.accessibilityReduceMotion) private var still

        func makeBody(configuration: Configuration) -> some View {
            let pressed = configuration.isPressed
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 8)
                Capsule().fill(isOn ? Tone.on : Color.white.opacity(0.16))
                    .frame(width: 42, height: 22)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Knob(pressed: pressed, size: CGSize(width: 25, height: 18)).padding(.horizontal, 2)
                    }
                    .animation(still ? nil : .spring(response: 0.3, dampingFraction: 0.68), value: isOn)
                    .animation(still ? nil : .spring(response: 0.22, dampingFraction: 0.7), value: pressed)
            }
            .contentShape(Rectangle())
        }
    }
}

/// Yan yana seçenekler; cam vurgu birinden ötekine kayar.
struct Segments<T: Hashable>: View {
    let title: String
    let options: [(T, String)]
    @Binding var selection: T
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                ForEach(options, id: \.0) { value, name in
                    let on = value == selection
                    Button {
                        withAnimation(still ? nil : .spring(response: 0.34, dampingFraction: 0.74)) { selection = value }
                    } label: {
                        Text(name).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1)
                            .foregroundStyle(.white.opacity(on ? 1 : 0.6))
                            .padding(.horizontal, 13).frame(height: 24)
                            .background { if on { Glass().matchedGeometryEffect(id: "vurgu", in: space) } }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(2)
            .background(Capsule().fill(Tone.well))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(title)
        }
    }
}

/// Seçenek çoksa açılır liste.
struct Dropdown<T: Hashable>: View {
    let title: String
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            Spacer(minLength: 8)
            Menu {
                Picker(title, selection: $selection) { ForEach(options, id: \.0) { Text($0.1).tag($0.0) } }
                    .pickerStyle(.inline).labelsHidden()
            } label: {
                HStack(spacing: 6) {
                    Text(options.first { $0.0 == selection }?.1 ?? "").font(.system(size: 12, weight: .semibold, design: .rounded))
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.55))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12).frame(height: 26)
                .background(Capsule().fill(Tone.well))
                .contentShape(Capsule())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(title)
        }
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String
    @GestureState private var dragging = false

    var body: some View {
        HStack(spacing: 12) {
            Text(title).frame(width: 120, alignment: .leading)
            GeometryReader { g in
                let knob = CGSize(width: 24, height: 16), room = max(1, g.size.width - knob.width)
                let x = room * min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound)))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14)).frame(height: 5)
                    Capsule().fill(Tone.on).frame(width: x + knob.width / 2, height: 5)
                    Knob(pressed: dragging, size: knob).offset(x: x)
                        .animation(.spring(response: 0.22, dampingFraction: 0.7), value: dragging)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).updating($dragging) { _, s, _ in s = true }.onChanged { d in
                    let k = min(1, max(0, (d.location.x - knob.width / 2) / room))
                    value = (range.lowerBound + k * (range.upperBound - range.lowerBound)).rounded()
                })
            }
            .frame(height: 22)
            .accessibilityRepresentation { Slider(value: $value, in: range) { Text(title) } }
            Text("\(Int(value)) \(unit)").monospacedDigit().foregroundStyle(.white.opacity(0.55)).frame(width: 62, alignment: .trailing)
        }
    }
}

struct StepperRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            Spacer(minLength: 8)
            step("minus", -1)
            step("plus", 1)
        }
        .accessibilityRepresentation { Stepper(title, value: $value, in: range) }
    }

    private func step(_ icon: String, _ by: Int) -> some View {
        Button { value = min(range.upperBound, max(range.lowerBound, value + by)) } label: { Image(systemName: icon).frame(width: 8, height: 12) }
            .disabled(!range.contains(value + by))
    }
}

/// Ayarlardaki düz düğmeler.
struct CubbyButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(enabled ? 1 : 0.35))
            .padding(.horizontal, 13).frame(height: 26)
            .background { if configuration.isPressed { Glass() } else { Capsule().fill(Color.white.opacity(0.13)) } }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 1.05 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

struct CubbyField: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration.textFieldStyle(.plain)
            .padding(.horizontal, 11).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 9).fill(Tone.well))
    }
}

/// Ayar sayfası: çizgisiz, boşlukla ayrılan kutular.
struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
        .font(.system(size: 12.5))
        .foregroundStyle(.white.opacity(0.9))
    }
}

struct SettingsSection<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                Text(title).font(.system(size: 11.5, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.5))
                    .padding(.leading, 4).accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 13) { content }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
        }
    }
}
