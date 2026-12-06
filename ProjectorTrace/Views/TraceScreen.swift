import SwiftUI

/// Full-screen tracing surface shared by all three modes.
struct TraceScreen: View {
    let mode: TraceMode
    @EnvironmentObject private var session: TraceSession
    @Environment(\.dismiss) private var dismiss

    @StateObject private var camera = CameraController()
    @StateObject private var arStatus = ARStatus()
    @State private var showControls = true
    @State private var lightboxDark = false
    @State private var savedBrightness: CGFloat?

    var body: some View {
        ZStack {
            background
                .ignoresSafeArea()

            if mode != .ar {
                TransformableImage(session: session)
                    .ignoresSafeArea()
            }

            if session.isLocked {
                LockedOverlay(session: session, absorbTouches: mode == .lightbox)
            } else {
                chrome
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear(perform: enter)
        .onDisappear(perform: leave)
    }

    @ViewBuilder
    private var background: some View {
        switch mode {
        case .camera:
            CameraBackground(camera: camera)
        case .ar:
            ARTraceView(session: session, status: arStatus)
        case .lightbox:
            (lightboxDark ? Color.black : Color.white)
        }
    }

    private var chrome: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                CircleButton(systemImage: "xmark") { dismiss() }
                Spacer()
                if mode == .ar {
                    Text(arStatus.message)
                        .font(.footnote)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                CircleButton(systemImage: showControls ? "slider.horizontal.below.square.filled.and.square" : "slider.horizontal.3") {
                    withAnimation { showControls.toggle() }
                }
                CircleButton(systemImage: "lock.open") {
                    withAnimation { session.isLocked = true }
                }
            }
            .padding()

            Spacer()

            if showControls {
                ControlsPanel(session: session, mode: mode, lightboxDark: $lightboxDark)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private func enter() {
        UIApplication.shared.isIdleTimerDisabled = true
        if mode == .lightbox {
            savedBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1
            if session.opacity < 0.9 { session.opacity = 1 }
        }
        if mode == .camera { camera.start() }
    }

    private func leave() {
        UIApplication.shared.isIdleTimerDisabled = false
        if let savedBrightness { UIScreen.main.brightness = savedBrightness }
        if mode == .camera { camera.stop() }
        session.isLocked = false
    }
}

struct CircleButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .foregroundStyle(.primary)
    }
}

/// Shown while locked: blocks edits, and (in lightbox mode) swallows every touch.
struct LockedOverlay: View {
    @ObservedObject var session: TraceSession
    let absorbTouches: Bool
    @State private var pressing = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if absorbTouches {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0))
            }

            Label("Hold to unlock", systemImage: "lock.fill")
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .scaleEffect(pressing ? 1.15 : 1)
                .animation(.easeInOut(duration: 1.0), value: pressing)
                .onLongPressGesture(minimumDuration: 1.0, perform: {
                    withAnimation { session.isLocked = false }
                }, onPressingChanged: { pressing = $0 })
                .padding()
        }
    }
}

/// The image overlay used in camera and lightbox modes: drag, pinch and rotate to fit.
struct TransformableImage: View {
    @ObservedObject var session: TraceSession
    @GestureState private var dragDelta: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var twist: Angle = .zero

    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle())

            if let image = session.displayImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .opacity(session.opacity)
                    .overlay {
                        if session.showGrid {
                            GridOverlay(divisions: session.gridDivisions)
                        }
                    }
                    .scaleEffect(x: session.flipHorizontal ? -1 : 1, y: 1)
                    .scaleEffect(session.scale * pinch)
                    .rotationEffect(.radians(session.rotation.radians + twist.radians))
                    .offset(x: session.offset.width + dragDelta.width,
                            y: session.offset.height + dragDelta.height)
                    .allowsHitTesting(false)
            }
        }
        .gesture(transformGesture, including: session.isLocked ? GestureMask.none : GestureMask.all)
    }

    private var transformGesture: some Gesture {
        let drag = DragGesture()
            .updating($dragDelta) { value, state, _ in state = value.translation }
            .onEnded { value in
                session.offset.width += value.translation.width
                session.offset.height += value.translation.height
            }
        let magnify = MagnificationGesture()
            .updating($pinch) { value, state, _ in state = value }
            .onEnded { value in session.scale = min(max(session.scale * value, 0.1), 10) }
        let rotate = RotationGesture()
            .updating($twist) { value, state, _ in state = value }
            .onEnded { value in session.rotation = .radians(session.rotation.radians + value.radians) }
        return drag.simultaneously(with: magnify).simultaneously(with: rotate)
    }
}

struct GridOverlay: View {
    let divisions: Int

    var body: some View {
        Canvas { context, size in
            var path = Path()
            let n = max(divisions, 1)
            for i in 1..<n {
                let x = size.width * CGFloat(i) / CGFloat(n)
                let y = size.height * CGFloat(i) / CGFloat(n)
                path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height))
                path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y))
            }
            path.addRect(CGRect(origin: .zero, size: size))
            context.stroke(path, with: .color(.red.opacity(0.8)), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}
