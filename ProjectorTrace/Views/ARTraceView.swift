import SwiftUI
import ARKit
import SceneKit

final class ARStatus: ObservableObject {
    @Published var message = "Move your device slowly to find a surface."
}

/// Pins the image to a real-world surface (table, floor or wall) using ARKit.
struct ARTraceView: UIViewRepresentable {
    @ObservedObject var session: TraceSession
    @ObservedObject var status: ARStatus

    func makeCoordinator() -> Coordinator {
        Coordinator(status: status)
    }

    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView(frame: .zero)
        view.automaticallyUpdatesLighting = true
        view.delegate = context.coordinator   // also receives ARSessionObserver callbacks
        context.coordinator.sceneView = view

        let c = context.coordinator
        let recognizers: [UIGestureRecognizer] = [
            UITapGestureRecognizer(target: c, action: #selector(Coordinator.handleTap(_:))),
            UIPanGestureRecognizer(target: c, action: #selector(Coordinator.handlePan(_:))),
            UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.handlePinch(_:))),
            UIRotationGestureRecognizer(target: c, action: #selector(Coordinator.handleRotation(_:)))
        ]
        for r in recognizers {
            r.delegate = c
            view.addGestureRecognizer(r)
        }

        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        view.session.run(config)
        return view
    }

    func updateUIView(_ view: ARSCNView, context: Context) {
        context.coordinator.apply(session)
    }

    static func dismantleUIView(_ view: ARSCNView, coordinator: Coordinator) {
        view.session.pause()
    }

    final class Coordinator: NSObject, ARSCNViewDelegate, UIGestureRecognizerDelegate {
        weak var sceneView: ARSCNView?
        private let status: ARStatus

        /// Sits on the surface (position + surface orientation).
        private var anchorNode: SCNNode?
        /// User rotation and scale.
        private let contentNode = SCNNode()
        /// The textured image, laid flat in the surface plane.
        private let imageNode = SCNNode()

        private let baseWidth: CGFloat = 0.3   // metres, before user scaling
        private var baseYaw: Float = 0
        private var userYaw: Float = 0
        private var userScale: Float = 1

        private var isLocked = false
        private var lastResetToken = 0
        private weak var textureSource: UIImage?
        private var textureGrid: Int = 0       // 0 = no grid

        init(status: ARStatus) {
            self.status = status
            super.init()
            imageNode.eulerAngles.x = -.pi / 2
            contentNode.addChildNode(imageNode)
        }

        // MARK: State from SwiftUI

        @MainActor
        func apply(_ session: TraceSession) {
            isLocked = session.isLocked

            if session.arResetToken != lastResetToken {
                lastResetToken = session.arResetToken
                removePlacement()
            }

            if let image = session.displayImage {
                let grid = session.showGrid ? session.gridDivisions : 0
                if image !== textureSource || grid != textureGrid {
                    textureSource = image
                    textureGrid = grid
                    let texture = grid > 0 ? ImageProcessor.addingGrid(to: image, divisions: grid) : image
                    setTexture(texture)
                }
            }

            imageNode.opacity = CGFloat(session.opacity)
            imageNode.scale = SCNVector3(session.flipHorizontal ? -1 : 1, 1, 1)
        }

        private func setTexture(_ image: UIImage) {
            let aspect = image.size.height > 0 ? image.size.width / image.size.height : 1
            let plane = SCNPlane(width: baseWidth, height: baseWidth / aspect)
            let material = SCNMaterial()
            material.diffuse.contents = image
            material.lightingModel = .constant
            material.isDoubleSided = true
            plane.materials = [material]
            imageNode.geometry = plane
        }

        // MARK: Placement

        private func raycast(_ point: CGPoint) -> ARRaycastResult? {
            guard let view = sceneView else { return nil }
            if let q = view.raycastQuery(from: point, allowing: .existingPlaneGeometry, alignment: .any),
               let hit = view.session.raycast(q).first {
                return hit
            }
            if let q = view.raycastQuery(from: point, allowing: .estimatedPlane, alignment: .any) {
                return view.session.raycast(q).first
            }
            return nil
        }

        private func place(at result: ARRaycastResult) {
            guard let view = sceneView else { return }
            let node = SCNNode()
            node.simdTransform = result.worldTransform
            node.addChildNode(contentNode)
            view.scene.rootNode.addChildNode(node)
            anchorNode = node

            baseYaw = uprightYaw(for: node, in: view)
            userYaw = 0
            userScale = 1
            updateContentTransform()
            setStatus("Placed. Drag to move, pinch to resize, twist to rotate, then lock.")
        }

        /// Turns the image so it reads the right way up: facing the viewer on tables,
        /// top-side-up on walls. The surface normal is the node's local +Y axis.
        private func uprightYaw(for node: SCNNode, in view: ARSCNView) -> Float {
            let world = node.simdWorldTransform
            let inverse = simd_inverse(world)
            let normal = simd_normalize(simd_make_float3(world.columns.1))

            if abs(normal.y) > 0.7 {
                // Horizontal surface: image bottom (+Z after the flat rotation) toward the camera.
                guard let cam = view.session.currentFrame?.camera.transform.columns.3 else { return 0 }
                let local = inverse * cam
                return atan2(local.x, local.z)
            } else {
                // Vertical surface: image top (-Z after the flat rotation) toward world up.
                let up = inverse * simd_float4(0, 1, 0, 0)
                return atan2(-up.x, -up.z)
            }
        }

        private func updateContentTransform() {
            contentNode.eulerAngles.y = baseYaw + userYaw
            contentNode.scale = SCNVector3(userScale, userScale, userScale)
        }

        private func removePlacement() {
            contentNode.removeFromParentNode()
            anchorNode?.removeFromParentNode()
            anchorNode = nil
            setStatus("Tap a surface to place the image.")
        }

        // MARK: Gestures

        @objc func handleTap(_ g: UITapGestureRecognizer) {
            guard anchorNode == nil, let view = sceneView else { return }
            if let hit = raycast(g.location(in: view)) {
                place(at: hit)
            } else {
                setStatus("No surface there yet. Keep moving the device slowly.")
            }
        }

        @objc func handlePan(_ g: UIPanGestureRecognizer) {
            guard let node = anchorNode, let view = sceneView, g.state == .changed,
                  let hit = raycast(g.location(in: view)) else { return }
            let t = hit.worldTransform.columns.3
            node.simdWorldPosition = simd_make_float3(t)
        }

        @objc func handlePinch(_ g: UIPinchGestureRecognizer) {
            guard anchorNode != nil else { return }
            userScale = min(max(userScale * Float(g.scale), 0.1), 20)
            g.scale = 1
            updateContentTransform()
        }

        @objc func handleRotation(_ g: UIRotationGestureRecognizer) {
            guard anchorNode != nil else { return }
            userYaw -= Float(g.rotation)
            g.rotation = 0
            updateContentTransform()
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            !isLocked
        }

        func gestureRecognizer(_ g: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        // MARK: AR callbacks

        func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
            switch camera.trackingState {
            case .notAvailable:
                setStatus("AR tracking isn't available.")
            case .limited(.excessiveMotion):
                setStatus("Slow down a little.")
            case .limited(.insufficientFeatures):
                setStatus("Point at a textured surface with good light.")
            case .limited:
                setStatus("Finding surfaces…")
            case .normal:
                if anchorNode == nil { setStatus("Tap a surface to place the image.") }
            }
        }

        func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
            if anchor is ARPlaneAnchor {
                DispatchQueue.main.async {
                    if self.anchorNode == nil { self.setStatus("Surface found. Tap it to place the image.") }
                }
            }
        }

        private func setStatus(_ text: String) {
            if Thread.isMainThread {
                status.message = text
            } else {
                DispatchQueue.main.async { self.status.message = text }
            }
        }
    }
}
