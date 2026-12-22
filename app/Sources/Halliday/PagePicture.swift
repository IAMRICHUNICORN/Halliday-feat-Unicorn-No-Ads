import AppKit
import Metal
import QuartzCore

// One of Halliday's own windows drawn from its own layers, with no screen capture
// (docs/COMFORT.md F17, C8).
//
// Why: a window shown in VR was captured from the screen, and any capture puts macOS's recording
// indicator on every display, the headset's too. With it there the headset's picture goes
// through the window server, and with a window for it to keep as well every frame reaches the
// panel one to two refreshes later, unevenly: the page, the dock and everything else lagged and
// stuttered as the head moved (the orientation 32 to 36 ms old when seen, 19 with nothing
// captured). Another program's window can only be had by capturing it. Halliday's own need not
// be: a web view's page is a tree of layers in Halliday's own process, the tiles holding their
// pictures, and Core Animation can draw a tree of layers into a Metal texture (`CARenderer`).
//
// How: the window's content view's layer is the renderer's layer, where it is (it stays in its
// window, which stays on the virtual display for the mouse and the keyboard). Its sublayers are
// scaled to the texture's pixels and turned upright by the layer's `sublayerTransform` (the
// renderer draws a point a pixel, with rows the other way up than a texture's); nobody sees that
// window, and the transform is taken off when the window is to be captured after all (an
// immersive page: `setActive`). The renderer says what changed since it last drew
// (`updateBounds`): nothing is drawn, and no mipmaps made, for a page that stands still.
@MainActor
final class PagePicture {
    /// `--capture-pages`: Halliday's own windows captured from the screen, as before.
    static let enabled = !CommandLine.arguments.contains("--capture-pages")

    private let view: NSView
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var renderer: CARenderer?
    private(set) var texture: MTLTexture?
    private var active = false
    private var drawnOnce = false
    /// The last texture something was drawn into: the only one ever handed out. A new one has
    /// no picture, and its mipmaps hold whatever was in memory (black, or pink, at a resize).
    private var shown: MTLTexture?
    private var handedOver = 0.0
    private var redrawnWhole = 0.0
    /// Pictures drawn since `takeCount` (the `[stat]` line).
    private var count = 0

    init(view: NSView, device: MTLDevice, queue: MTLCommandQueue) {
        self.view = view
        self.device = device
        self.queue = queue
    }

    /// Off: the window is as AppKit has it (to be captured). On: drawn from here.
    func setActive(_ on: Bool) {
        guard on != active else { return }
        active = on
        if !on {
            renderer?.layer = nil
            renderer = nil
            view.layer?.sublayerTransform = CATransform3DIdentity
            drawnOnce = false
            shown = nil
        }
    }

    func takeCount() -> Int { defer { count = 0 }; return count }

    /// Draws the window's layers if they changed. The texture to show (nil until the first
    /// picture), and whether it was drawn into just now: its mipmaps are then made in `blit`.
    func update(blit: () -> MTLBlitCommandEncoder?) -> MTLTexture? {
        guard active, let layer = view.layer else { return nil }
        let scale: CGFloat = 2
        let w = Int(layer.bounds.width * scale), h = Int(layer.bounds.height * scale)
        guard w > 0, h > 0 else { return nil }
        if texture?.width != w || texture?.height != h || renderer == nil {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: true)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            guard let made = device.makeTexture(descriptor: d) else { return nil }
            clear(made)
            // On the frames' own queue: what the renderer draws is then done before the frame
            // that reads it.
            let renderer = CARenderer(mtlTexture: made, options: [kCARendererMetalCommandQueue: queue])
            renderer.layer = layer
            renderer.bounds = CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h))
            // A point (x, y) of the layer at pixel (2x, 2 × height − 2y). The transform is about
            // the layer's anchor point (its corner, for a view's layer).
            let ax = layer.bounds.width * layer.anchorPoint.x, ay = layer.bounds.height * layer.anchorPoint.y
            layer.sublayerTransform = CATransform3DConcat(
                CATransform3DMakeScale(scale, -scale, 1),
                CATransform3DMakeTranslation((scale - 1) * ax, scale * layer.bounds.height - (1 + scale) * ay, 0))
            self.renderer = renderer
            texture = made
            drawnOnce = false
            handedOver = CACurrentMediaTime()
            // The picture before stays until the new one is drawn.
            return shown
        }
        // A renderer draws nothing of a layer it was given in the same turn (measured: an
        // empty picture; a moment later, the page).
        guard let renderer, let texture, CACurrentMediaTime() - handedOver > 0.1 else { return shown }
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        // The first picture can be drawn before the web view has anything to show, and a page
        // that stands still reports no change after it: drawn whole again for a while, and now
        // and then from then on.
        let now = CACurrentMediaTime()
        if !drawnOnce || now - redrawnWhole > (now - handedOver < 3 ? 0.1 : 2) {
            renderer.addUpdate(renderer.bounds)
            redrawnWhole = now
        }
        let changed = renderer.updateBounds()
        if !changed.isEmpty {
            // The whole page, not only what changed: drawn in part, the rest may come out
            // black (seen while scrolling).
            renderer.addUpdate(renderer.bounds)
            renderer.render()
            count += 1
        }
        renderer.endFrame()
        if !changed.isEmpty {
            drawnOnce = true
            shown = texture
            blit()?.generateMipmaps(for: texture)
        }
        return shown
    }

    /// A new texture holds whatever was in its memory (seen as pink where nothing was drawn):
    /// dark, as the backdrop, instead.
    private func clear(_ texture: MTLTexture) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.035, green: 0.040, blue: 0.058, alpha: 1)
        guard let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.endEncoding()
        commands.commit()
    }
}
