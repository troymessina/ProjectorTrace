import SwiftUI

struct ControlsPanel: View {
    @ObservedObject var session: TraceSession
    let mode: TraceMode
    @Binding var lightboxDark: Bool

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "circle.lefthalf.filled")
                Slider(value: $session.opacity, in: 0.05...1)
                Text("\(Int(session.opacity * 100))%")
                    .monospacedDigit()
                    .frame(width: 48, alignment: .trailing)
            }

            Picker("Style", selection: $session.filter) {
                ForEach(TraceFilter.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            if session.filter == .outline {
                HStack(spacing: 10) {
                    Text("Detail").font(.subheadline)
                    Slider(value: $session.outlineDetail, in: 0...1)
                    if session.isProcessing {
                        ProgressView().frame(width: 24)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ToggleChip(title: "Flip", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                               isOn: $session.flipHorizontal)
                    ToggleChip(title: "Grid", systemImage: "grid", isOn: $session.showGrid)
                    if session.showGrid {
                        Stepper("\(session.gridDivisions)×\(session.gridDivisions)",
                                value: $session.gridDivisions, in: 2...12)
                            .fixedSize()
                    }
                    if mode == .lightbox {
                        ToggleChip(title: "Dark", systemImage: "moon", isOn: $lightboxDark)
                    }
                    if mode == .ar {
                        ActionChip(title: "Re-place", systemImage: "arrow.counterclockwise") {
                            session.resetARPlacement()
                        }
                    } else {
                        ActionChip(title: "Reset", systemImage: "arrow.counterclockwise") {
                            withAnimation { session.resetTransform() }
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            Text(hint)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .frame(maxWidth: 640)
        .padding()
    }

    private var hint: String {
        switch mode {
        case .camera: return "Drag, pinch and twist to line the image up with your paper. Then lock it."
        case .ar: return "Tap a surface to place. Drag to move, pinch to resize, twist to rotate."
        case .lightbox: return "Position the image, lock it, then lay paper on the screen."
        }
    }
}

private struct ToggleChip: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(isOn ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.15),
                            in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct ActionChip: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.secondary.opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
