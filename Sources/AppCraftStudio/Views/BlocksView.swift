import SwiftUI

struct BlocksView: View {
    @EnvironmentObject private var store: ProjectStore

    private struct BlockOption: Identifiable {
        let opcode: String
        let category: String
        let title: String
        let color: String
        var id: String { opcode }
    }
    private let catalog: [BlockOption] = [
        BlockOption(opcode: "event_on_click", category: "الأحداث", title: "عند النقر على العنصر المحدد", color: "#F59E0B"),
        BlockOption(opcode: "var_change_by", category: "المتغيرات", title: "زيادة متغير رقمي", color: "#DC2626"),
        BlockOption(opcode: "var_set", category: "المتغيرات", title: "تعيين قيمة متغير", color: "#DC2626"),
        BlockOption(opcode: "ui_set_text", category: "واجهة المستخدم", title: "تغيير نص عنصر", color: "#2563EB"),
        BlockOption(opcode: "ui_alert", category: "واجهة المستخدم", title: "عرض رسالة تنبيه", color: "#2563EB"),
        BlockOption(opcode: "storage_set", category: "التخزين", title: "حفظ قيمة محلياً", color: "#475569")
    ]

    private var blocks: [BlockNode] {
        var result: [BlockNode] = []
        for root in store.currentScreen?.blocks ?? [] {
            var cursor: BlockNode? = root
            var safety = 0
            while let item = cursor, safety < 100 {
                result.append(item); cursor = item.next; safety += 1
            }
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("مكتبة البلوكات التنفيذية").font(.headline)
                    Text("هذه المجموعة تعمل فعلياً داخل المعاينة: الأحداث، المتغيرات، النصوص، التنبيهات والتخزين المحلي.")
                        .font(.caption).foregroundStyle(AppColors.muted)
                }
                Text("إضافة بلوك").font(.subheadline.weight(.semibold))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(catalog) { item in
                        Button { store.addBlock(opcode: item.opcode, category: item.category) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.category).font(.caption2).foregroundStyle(Color(hex: item.color))
                                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                Text(item.opcode).font(.caption2.monospaced()).foregroundStyle(AppColors.muted)
                            }
                            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                            .padding(10)
                            .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: item.color).opacity(0.55), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    Text("سلسلة التنفيذ").font(.headline)
                    Spacer()
                    Text("\(blocks.count) بلوك").font(.caption).foregroundStyle(AppColors.muted)
                }
                if blocks.isEmpty {
                    Text("لم تتم إضافة بلوكات بعد. ابدأ ببلوك الحدث ثم أضف الأوامر التابعة له.")
                        .font(.caption).foregroundStyle(AppColors.muted)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 12))
                } else {
                    VStack(spacing: 8) {
                        ForEach(blocks.indices, id: \.self) { index in
                            let block = blocks[index]
                            HStack(spacing: 10) {
                                Text("\(index + 1)").font(.caption.bold()).foregroundStyle(AppColors.muted).frame(width: 24)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(block.opcode).font(.subheadline.bold()).foregroundStyle(.white)
                                    Text(blockSummary(block)).font(.caption).foregroundStyle(AppColors.muted)
                                }
                                Spacer()
                                Image(systemName: "line.3.horizontal").foregroundStyle(AppColors.muted)
                            }
                            .padding(12)
                            .background(AppColors.elevated, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                Button(role: .destructive) {
                    store.commit { project in
                        guard let index = project.screens.firstIndex(where: { $0.id == store.activeScreenID }) else { return }
                        project.screens[index].blocks = []
                    }
                } label: {
                    Label("مسح سلسلة البلوكات", systemImage: "trash")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
            }
            .padding(14)
        }
    }

    private func blockSummary(_ block: BlockNode) -> String {
        switch block.opcode {
        case "event_on_click": return "العنصر: \(block.inputs["ELEMENT_ID"]?.stringValue ?? "غير محدد")"
        case "var_change_by": return "\(block.inputs["VAR_NAME"]?.stringValue ?? "متغير") + \(block.inputs["DELTA"]?.stringValue ?? "1")"
        case "var_set": return "\(block.inputs["VAR_NAME"]?.stringValue ?? "متغير") = \(block.inputs["VALUE"]?.stringValue ?? "0")"
        case "ui_set_text": return "تعديل \(block.inputs["ELEMENT_ID"]?.stringValue ?? "عنصر")"
        case "ui_alert": return block.inputs["MESSAGE"]?.stringValue ?? "رسالة"
        case "storage_set": return "حفظ المفتاح \(block.inputs["KEY"]?.stringValue ?? "")"
        default: return block.category
        }
    }
}
