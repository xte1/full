import SwiftUI

struct PreviewView: View {
    @EnvironmentObject private var store: ProjectStore

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("محاكي المشروع", systemImage: "play.rectangle.fill").font(.headline)
                Spacer()
                Button { store.resetPreviewRuntime() } label: { Label("إعادة التشغيل", systemImage: "arrow.clockwise") }
                    .buttonStyle(.bordered)
            }
            GeometryReader { geometry in
                let scale = max(0.5, min(1.0, (geometry.size.width - 24) / 390))
                ScrollView([.horizontal, .vertical], showsIndicators: true) {
                    ZStack(alignment: .topLeading) {
                        Color(hex: store.currentScreen?.backgroundColor ?? "#0F172A")
                        ForEach((store.currentScreen?.elements ?? []).filter(\.visible).sorted { $0.zIndex < $1.zIndex }) { element in
                            PreviewElement(element: element, overrideText: store.previewTextOverrides[element.id])
                                .frame(width: CGFloat(element.frame.width), height: CGFloat(element.frame.height))
                                .position(x: CGFloat(element.frame.x + element.frame.width / 2), y: CGFloat(element.frame.y + element.frame.height / 2))
                        }
                    }
                    .frame(width: 390, height: 844)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.16), lineWidth: 1))
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: 390 * scale, height: 844 * scale, alignment: .topLeading)
                    .padding(12)
                }
                .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 18))
            }
            .frame(height: 560)
            Text("تعمل أحداث النقر والبلوكات الأساسية داخل المعاينة. البناء النهائي يتم على GitHub Actions.")
                .font(.caption).foregroundStyle(AppColors.muted).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(12)
        .onAppear { store.resetPreviewRuntime() }
    }
}

private struct PreviewElement: View {
    @EnvironmentObject private var store: ProjectStore
    let element: CanvasElement
    let overrideText: String?
    @State private var toggleValue = false
    @State private var sliderValue = 0.5
    @State private var inputText = ""

    private var title: String { overrideText ?? element.style.text("text", default: element.type) }
    private var foreground: Color { Color(hex: element.style.text("textColor", default: "#FFFFFF")) }
    private var background: Color { Color(hex: element.style.text("backgroundColor", default: "#00000000")) }

    var body: some View {
        Group {
            switch element.type {
            case "Button":
                Button { store.runClick(elementID: element.id) } label: {
                    Text(title).font(.system(size: CGFloat(element.style.number("fontSize", default: 17)), weight: .semibold))
                        .foregroundStyle(foreground).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(background, in: RoundedRectangle(cornerRadius: CGFloat(element.style.number("cornerRadius", default: 14))))
                }
                .buttonStyle(.plain)
            case "Heading":
                Text(title).font(.system(size: CGFloat(element.style.number("fontSize", default: 24)), weight: .bold))
                    .foregroundStyle(foreground).multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
            case "Text", "Label":
                Text(title).font(.system(size: CGFloat(element.style.number("fontSize", default: 16))))
                    .foregroundStyle(foreground).frame(maxWidth: .infinity, maxHeight: .infinity)
            case "TextField":
                TextField(title, text: $inputText).padding(8).background(background, in: RoundedRectangle(cornerRadius: 8))
                    .foregroundStyle(foreground)
            case "Toggle":
                Toggle(title, isOn: $toggleValue).tint(AppColors.accent).foregroundStyle(foreground).padding(6)
            case "Slider":
                VStack { Text("\(title): \(Int(sliderValue * 100))%").font(.caption).foregroundStyle(foreground); Slider(value: $sliderValue) }
                    .padding(6)
            case "Image":
                if let urlText = element.style.text("url", default: "").isEmpty ? nil : element.style.text("url"), let url = URL(string: urlText) {
                    AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { ProgressView() }
                } else {
                    Image(systemName: element.style.text("systemImage", default: "photo"))
                        .resizable().scaledToFit().foregroundStyle(AppColors.muted).padding(12)
                }
            case "Divider":
                Rectangle().fill(Color(hex: element.style.text("backgroundColor", default: "#64748B"))).frame(height: 1)
            default:
                Text(title).foregroundStyle(foreground)
            }
        }
        .background(background.opacity(element.type == "Button" ? 0 : 1))
        .clipShape(RoundedRectangle(cornerRadius: CGFloat(element.style.number("cornerRadius", default: 8))))
    }
}
