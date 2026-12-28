import SwiftUI

struct LayoutStyleControls: View {
    @Binding var layout: PostcardLayout
    let template: PostcardTemplate

    var body: some View {
        VStack(spacing: 12) {
            DisclosureGroup("Рамка и фон") {
                slider("Толщина", value: resolved($layout.border, template.photoFramePadding), range: 0...60)
                slider("Скругление", value: resolved($layout.radius, template.photoCornerRadius), range: 0...90)
                slider("Отступ", value: resolved($layout.padding, template.photoPadding), range: 0...90)
                palette("Цвет рамки", selection: $layout.frameColor, fallback: template.photoFrameColor)
                palette("Фон", selection: $layout.background, fallback: template.backgroundColor)
            }
            DisclosureGroup("Тень") {
                slider("Непрозрачность", value: resolved($layout.shadow, template.photoShadow ? 0.25 : 0),
                       range: 0...1, percent: true)
                slider("Размытие", value: resolved($layout.shadowBlur, 18), range: 0...60)
                slider("Смещение по вертикали", value: resolved($layout.shadowY, 8), range: -60...60)
            }
            DisclosureGroup("Текст и дата") {
                slider("Размер текста", value: $layout.textScale, range: 0.65...1.2, percent: true)
                Picker("Выравнивание", selection: $layout.alignment) {
                    Text("Слева").tag(-1)
                    Text("По центру").tag(0)
                    Text("Справа").tag(1)
                }
                .pickerStyle(.segmented)
                Toggle("Скрыть дату", isOn: $layout.hideDate)
            }
        }
        .font(.subheadline)
    }

    private func resolved(_ binding: Binding<Double?>, _ fallback: Double) -> Binding<Double> {
        Binding(get: { binding.wrappedValue ?? fallback }, set: { binding.wrappedValue = $0 })
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                        percent: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                Spacer()
                Text(percent
                     ? value.wrappedValue.formatted(.percent.precision(.fractionLength(0)))
                     : value.wrappedValue.formatted(.number.precision(.fractionLength(0))))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: percent ? 0.01 : 1) { Text(title) }
        }
        .padding(.top, 6)
    }

    private func palette(_ title: String, selection: Binding<PostcardInk?>, fallback: Color) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: selection) {
                Text("Авто").tag(nil as PostcardInk?)
                ForEach(PostcardInk.allCases, id: \.self) { ink in
                    Text(name(of: ink)).tag(Optional(ink))
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .font(.footnote)
            .controlSize(.small)
            .fixedSize()
            Circle()
                .fill(selection.wrappedValue?.color ?? fallback)
                .overlay(Circle().strokeBorder(.secondary, lineWidth: 1))
                .frame(width: 20, height: 20)
        }
    }

    private func name(of ink: PostcardInk) -> String {
        switch ink {
        case .dark: "Тёмный"
        case .light: "Светлый"
        case .red: "Красный"
        case .orange: "Оранжевый"
        case .yellow: "Жёлтый"
        case .green: "Зелёный"
        case .blue: "Синий"
        }
    }
}
