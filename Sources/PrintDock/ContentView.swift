import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var dropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            filesPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            SidebarView()
                .frame(width: 310)
        }
        .frame(minWidth: 780, minHeight: 600)
        .dropDestination(for: URL.self) { urls, _ in
            store.add(urls); return true
        } isTargeted: { dropTargeted = $0 }
        .fileImporter(isPresented: $store.showImporter, allowedContentTypes: [.item],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { store.add(urls) }
        }
        .toolbar {
            ToolbarItemGroup {
                if !store.items.isEmpty {
                    Button { store.clear() } label: { Label("Clear", systemImage: "trash") }
                        .disabled(store.isPrinting)
                        .help("Remove all files")
                }
                Button { store.showImporter = true } label: { Label("Add Files", systemImage: "plus") }
                    .help("Add files (⌘O)")
            }
        }
        .overlay(alignment: .bottom) { bannerView }
        .animation(.spring(duration: 0.3), value: store.items)
        .animation(.easeInOut(duration: 0.2), value: store.banner)
    }

    @ViewBuilder private var filesPane: some View {
        ZStack {
            if store.items.isEmpty {
                EmptyDropZone(targeted: dropTargeted) { store.showImporter = true }
                    .padding(28)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 18)], spacing: 18) {
                        ForEach(store.items) { item in
                            FileCard(item: item) { store.remove(item) }
                                .transition(.scale(scale: 0.85).combined(with: .opacity))
                        }
                    }
                    .padding(22)
                }
                if dropTargeted {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                        .background(Color.accentColor.opacity(0.06).clipShape(RoundedRectangle(cornerRadius: 14)))
                        .padding(10)
                        .allowsHitTesting(false)
                }
            }
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    @ViewBuilder private var bannerView: some View {
        if let b = store.banner {
            HStack(spacing: 8) {
                Image(systemName: b.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(b.isError ? .red : .green)
                Text(b.text).lineLimit(2)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
            .padding(.bottom, 18)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .onTapGesture { store.banner = nil }
        }
    }
}

struct EmptyDropZone: View {
    let targeted: Bool
    let choose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: targeted ? "arrow.down.doc.fill" : "printer.fill")
                .font(.system(size: 54, weight: .regular))
                .foregroundStyle(targeted ? Color.accentColor : .secondary)
                .contentTransition(.symbolEffect(.replace))
            Text(targeted ? "Drop to add" : "Drop files to print")
                .font(.title2.weight(.semibold))
            Text("PDF, images, Word, RTF, text and web pages")
                .foregroundStyle(.secondary)
            Button("Choose Files…", action: choose)
                .controlSize(.large)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(targeted ? Color.accentColor : Color.secondary.opacity(0.35),
                              style: StrokeStyle(lineWidth: targeted ? 3 : 2, dash: [10, 7]))
                .background(RoundedRectangle(cornerRadius: 18)
                    .fill(targeted ? Color.accentColor.opacity(0.07) : Color.clear))
        )
        .animation(.easeInOut(duration: 0.15), value: targeted)
    }
}

struct FileCard: View {
    let item: PrintItem
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor))
                Group {
                    if let t = item.thumbnail {
                        Image(nsImage: t).resizable().scaledToFit()
                    } else {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().scaledToFit()
                            .padding(26)
                    }
                }
                .padding(8)
                statusOverlay
            }
            .frame(height: 180)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(borderColor, lineWidth: borderWidth))
            .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
            .overlay(alignment: .topTrailing) {
                if hovering && item.status != .sending {
                    Button(action: remove) {
                        Image(systemName: "xmark.circle.fill").font(.title2)
                            .symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6))
                    }
                    .buttonStyle(.plain).padding(6).help("Remove")
                }
            }

            VStack(spacing: 2) {
                Text(item.name).font(.callout).lineLimit(1).truncationMode(.middle)
                Text(subtitle).font(.caption).foregroundStyle(item.status.isFailure ? .red : .secondary)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
        }
        .onHover { hovering = $0 }
        .help(item.status.failureText ?? item.url.path)
    }

    private var subtitle: String {
        switch item.status {
        case .sending: return "Sending…"
        case .sent: return "Sent"
        case .failed(let m): return m
        case .ready:
            if let n = item.pageCount { return "\(n) page\(n == 1 ? "" : "s")" }
            return item.url.pathExtension.uppercased()
        }
    }

    private var borderColor: Color {
        switch item.status {
        case .failed: return .red
        case .sent: return .green
        case .sending: return .accentColor
        default: return .primary.opacity(0.08)
        }
    }
    private var borderWidth: CGFloat { item.status == .ready ? 1 : 2 }

    @ViewBuilder private var statusOverlay: some View {
        switch item.status {
        case .sending:
            ZStack { Color.black.opacity(0.25); ProgressView().controlSize(.large) }
                .clipShape(RoundedRectangle(cornerRadius: 8))
        case .sent:
            ZStack {
                Color.black.opacity(0.2)
                Image(systemName: "checkmark.circle.fill").font(.system(size: 44))
                    .symbolRenderingMode(.palette).foregroundStyle(.white, .green)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
        default: EmptyView()
        }
    }
}

extension PrintItem.Status {
    var isFailure: Bool { if case .failed = self { return true }; return false }
    var failureText: String? { if case .failed(let m) = self { return m }; return nil }
}
