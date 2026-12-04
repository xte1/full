import SwiftUI

struct CanvasView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var movingID: String?
    @State private var moveOrigin: ElementFrame?

    var body: some View {
        GeometryReader { geometry in
            let scale = max(0.5, min(1.0, (geometry.size.width - 24) / 390))
            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                ZStack(alignment: .topLeading) {
                    Color(hex: store.currentScreen?.backgroundColor ?? "#0F172A")
                    ForEach((store.currentScreen?.elements ?? []).filter(\.visible).sorted { $0.zIndex < $1.zIndex }) { element in
                        CanvasElementVisual(element: element)
                            .frame(width: CGFloat(element.frame.width), height: CGFloat(element.frame.height))
                            .overlay {
                                if store.selectedElementID == element.id {
                                    Rectangle().stroke(AppColors.cyan, lineWidth: 2)
                                        .overlay {
                                            ResizeHandles(elementID: element.id, frame: element.frame, scale: scale)
                                        }
                                }
                            }
                            .position(x: CGFloat(element.frame.x + element.frame.width / 2), y: CGFloat(element.frame.y + element.frame.height / 2))
                            .contentShape(Rectangle())
                            .onTapGesture { store.selectedElementID = element.id }
                            .gesture(moveGesture(for: element, scale: scale))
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
        .frame(height: 430)
    }

    private func moveGesture(for element: CanvasElement, scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 5)
            .onChanged { value in
                guard !element.locked else { return }
                if movingID != element.id {
                    movingID = element.id
                    moveOrigin = element.frame
                    store.selectedElementID = element.id
                    store.beginCanvasTransaction()
                }
                guard let origin = moveOrigin else { return }
                var frame = origin
                frame.x = max(0, origin.x + value.translation.width / scale)
                frame.y = max(0, origin.y + value.translation.height / scale)
                store.updateFrameTransient(elementID: element.id, frame: frame)
            }
            .onEnded { _ in
                store.finishCanvasTransaction()
                movingID = nil
                moveOrigin = nil
            }
    }
}

struct CanvasElementVisual: View {
    let element: CanvasElement

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: CGFloat(element.style.number("cornerRadius", default: 8)))
                .fill(Color(hex: element.style.text("backgroundColor", default: "#00000000")))
            content
                .padding(6)
        }
        .opacity(element.visible ? 1 : 0)
    }

    @ViewBuilder private var content: some View {
        let title = element.style.text("text", default: element.type)
        switch element.type {
        case "Heading":
            Text(title).font(.system(size: CGFloat(element.style.number("fontSize", default: 24)), weight: .bold))
                .foregroundStyle(Color(hex: element.style.text("textColor", default: "#FFFFFF")))
                .multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
        case "Text", "Label":
            Text(title).font(.system(size: CGFloat(element.style.number("fontSize", default: 16))))
                .foregroundStyle(Color(hex: element.style.text("textColor", default: "#FFFFFF")))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case "Button":
            Text(title).font(.system(size: CGFloat(element.style.number("fontSize", default: 17)), weight: .semibold))
                .foregroundStyle(Color(hex: element.style.text("textColor", default: "#FFFFFF")))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case "Image":
            Image(systemName: element.style.text("systemImage", default: "photo"))
                .resizable().scaledToFit().foregroundStyle(AppColors.muted).padding(10)
        case "TextField":
            HStack { Image(systemName: "text.cursor").foregroundStyle(AppColors.muted); Text(title).foregroundStyle(Color(hex: element.style.text("textColor", default: "#FFFFFF"))); Spacer() }
                .padding(.horizontal, 8)
        case "Toggle":
            HStack { Text(title).foregroundStyle(.white); Spacer(); Image(systemName: "togglepower").foregroundStyle(AppColors.accent) }.padding(.horizontal, 8)
        case "Slider":
            VStack { Text(title).font(.caption).foregroundStyle(.white); Slider(value: .constant(0.5)).disabled(true) }.padding(.horizontal, 8)
        case "Divider":
            Rectangle().fill(Color(hex: element.style.text("backgroundColor", default: "#64748B"))).frame(height: 1)
        default:
            Text(title).font(.system(size: 14)).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private enum ResizeDirection: CaseIterable, Hashable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
    var dx: CGFloat {
        switch self { case .topLeft, .left, .bottomLeft: return -1; case .topRight, .right, .bottomRight: return 1; default: return 0 }
    }
    var dy: CGFloat {
        switch self { case .topLeft, .top, .topRight: return -1; case .bottomLeft, .bottom, .bottomRight: return 1; default: return 0 }
    }
}

private struct ResizeHandles: View {
    @EnvironmentObject private var store: ProjectStore
    let elementID: String
    let frame: ElementFrame
    let scale: CGFloat
    @State private var startFrame: ElementFrame?

    var body: some View {
        GeometryReader { proxy in
            ForEach(ResizeDirection.allCases, id: \.self) { direction in
                Circle().fill(AppColors.cyan).frame(width: 11, height: 11)
                    .overlay(Circle().stroke(AppColors.background, lineWidth: 1.5))
                    .position(
                        x: proxy.size.width / 2 + direction.dx * proxy.size.width / 2,
                        y: proxy.size.height / 2 + direction.dy * proxy.size.height / 2
                    )
                    .gesture(DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            if startFrame == nil {
                                startFrame = frame
                                store.beginCanvasTransaction()
                            }
                            guard let start = startFrame else { return }
                            let dx = value.translation.width / scale
                            let dy = value.translation.height / scale
                            var next = start
                            if direction.dx < 0 { next.x = start.x + dx; next.width = start.width - dx }
                            if direction.dx > 0 { next.width = start.width + dx }
                            if direction.dy < 0 { next.y = start.y + dy; next.height = start.height - dy }
                            if direction.dy > 0 { next.height = start.height + dy }
                            if next.width >= 24 && next.height >= 24 {
                                store.updateFrameTransient(elementID: elementID, frame: next)
                            }
                        }
                        .onEnded { _ in
                            store.finishCanvasTransaction()
                            startFrame = nil
                        }
                    )
            }
        }
    }
}
