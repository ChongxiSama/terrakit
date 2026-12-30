import SwiftUI
import UIKit

struct WorldMap: View {
    let save: WorldSave
    @Binding var selected: Int?
    let focusTrigger: Int
    let compactControls: Bool
    var bottomInset: CGFloat = 0
    let editTerrain: (CGPoint) -> Void
    @State private var editPoint: CGPoint?
    @State private var layers = MapLayers()
    var onChestTapped: ((Int) -> Void)? = nil
    @State private var toolsPresented = false
    @State private var layer: MapLayer?
    @State private var target: CGPoint?
    @State private var zoom: CGFloat = 1
    @State private var center: CGPoint?
    @State private var showPins = true
    @State private var mapRevealed = false
    @State private var pinScale: CGFloat = 0
    @State private var hudRevealed = false
    @State private var hoverPoint: CGPoint?
    @State private var feedbackCount = 0

    private var maximumZoom: CGFloat { layers.textures == nil ? 128 : 1024 }

    private var matchCount: Int {
        if let survey = layers.survey { return survey.count }
        if let layer { return save.atlas.points[layer]?.count ?? 0 }
        return 0
    }

    private func cycle(_ direction: Int) {
        guard matchCount > 0 else { return }
        let index = layers.index < 0 ? (direction > 0 ? 0 : matchCount - 1) : (layers.index + direction + matchCount) % matchCount
        let hit = layers.survey?.point(at: index) ?? layer.flatMap { save.atlas.points[$0]?[index] }
        if let hit {
            layers.index = index
            focus(hit)
        }
    }

    private func focus(_ point: CGPoint) {
        selected = nil
        target = point
        animateCamera(zoom: max(zoom, 18), center: point)
    }

    private var bounds: CGRect {
        CGRect(x: 0, y: 0, width: save.width, height: save.height)
    }

    private var resolvedCenter: CGPoint {
        center ?? CGPoint(x: bounds.midX, y: bounds.midY)
    }

    private var focused: WorldChest? {
        guard let selected, save.chests.indices.contains(selected) else { return nil }
        return save.chests[selected]
    }

    private nonisolated func coordinate(_ chest: WorldChest) -> CGPoint {
        CGPoint(x: chest.x + 1, y: chest.y + 1)
    }

    private func limited(_ point: CGPoint) -> CGPoint {
        CGPoint(x: max(0, min(point.x, bounds.width)), y: max(0, min(point.y, bounds.height)))
    }

    private func animateCamera(zoom targetZoom: CGFloat, center targetCenter: CGPoint?) {
        let clamped = max(1, min(targetZoom, maximumZoom))
        withAnimation(.spring(duration: 0.36, bounce: 0.06)) {
            zoom = clamped
            center = clamped == 1 ? nil : targetCenter.map(limited)
        }
    }

    private func reset() {
        feedbackCount += 1
        withAnimation(.spring(duration: 0.36, bounce: 0.06)) {
            selected = nil
            target = nil
            zoom = 1
            center = nil
        }
    }

    private func focusOnChest(_ id: Int?) {
        guard let id, save.chests.indices.contains(id) else { return }
        animateCamera(zoom: max(zoom, 18), center: coordinate(save.chests[id]))
    }

    private func focusOnSpawn() {
        feedbackCount += 1
        animateCamera(zoom: max(zoom, 12), center: CGPoint(x: save.spawnX, y: save.spawnY))
    }

    private func compassText(for point: CGPoint) -> String {
        let x = max(0, min(save.width - 1, Int(point.x.rounded())))
        let y = max(0, min(save.height - 1, Int(point.y.rounded())))
        return save.compassLocation(x: x, y: y)
    }

    private func runReveal() {
        guard !mapRevealed else { return }
        pinScale = 0
        hudRevealed = false
        withAnimation(.smooth(duration: 0.32)) {
            mapRevealed = true
        }
        withAnimation(.spring(duration: 0.36, bounce: 0.28).delay(0.1)) {
            pinScale = 1
        }
        withAnimation(.spring(duration: 0.38, bounce: 0.12).delay(0.15)) {
            hudRevealed = true
        }
    }

    var body: some View {
        WorldMapSurface(
            save: save,
            bounds: bounds,
            zoom: zoom,
            centerX: resolvedCenter.x,
            centerY: resolvedCenter.y,
            pinScale: pinScale,
            showPins: showPins,
            focused: focused,
            highlights: layer.flatMap { save.atlas.points[$0] } ?? [],
            layers: layers,
            records: layers.recordType.pins(save),
            target: target,
            onHold: { location, size in
                let scale = max(0.001, min(size.width / bounds.width, size.height / bounds.height)) * zoom
                let point = CGPoint(x: resolvedCenter.x + (location.x - size.width / 2) / scale,
                                    y: resolvedCenter.y + (location.y - size.height / 2) / scale)
                guard bounds.contains(point) else { return }
                target = CGPoint(x: floor(point.x), y: floor(point.y))
                feedbackCount += 1
                toolsPresented = true
            },
            onPanDelta: { delta, scale in
                let base = resolvedCenter
                center = limited(CGPoint(x: base.x - delta.width / scale, y: base.y - delta.height / scale))
            },
            onZoomAt: { factor, viewPoint, viewSize in
                let fit = max(0.001, min(viewSize.width / bounds.width, viewSize.height / bounds.height))
                let oldScale = fit * zoom
                let base = resolvedCenter
                let worldX = base.x + (viewPoint.x - viewSize.width / 2) / oldScale
                let worldY = base.y + (viewPoint.y - viewSize.height / 2) / oldScale
                let nextZoom = max(1, min(maximumZoom, zoom * factor))
                let newScale = fit * nextZoom
                zoom = nextZoom
                if nextZoom <= 1.001 {
                    center = nil
                } else {
                    center = limited(CGPoint(
                        x: worldX - (viewPoint.x - viewSize.width / 2) / newScale,
                        y: worldY - (viewPoint.y - viewSize.height / 2) / newScale
                    ))
                }
            },
            onDoubleTapAt: { viewPoint, viewSize in
                let fit = max(0.001, min(viewSize.width / bounds.width, viewSize.height / bounds.height))
                let oldScale = fit * zoom
                let base = resolvedCenter
                let world = limited(CGPoint(
                    x: base.x + (viewPoint.x - viewSize.width / 2) / oldScale,
                    y: base.y + (viewPoint.y - viewSize.height / 2) / oldScale
                ))
                feedbackCount += 1
                animateCamera(zoom: zoom * 2, center: world)
            },
            onSingleTapAt: { viewPoint, viewSize in
                let fit = max(0.001, min(viewSize.width / bounds.width, viewSize.height / bounds.height))
                let scale = fit * zoom
                let base = resolvedCenter
                let target = CGPoint(
                    x: base.x + (viewPoint.x - viewSize.width / 2) / scale,
                    y: base.y + (viewPoint.y - viewSize.height / 2) / scale
                )
                func distance(_ box: WorldChest) -> CGFloat {
                    let spot = coordinate(box)
                    return hypot(target.x - spot.x, target.y - spot.y)
                }
                if showPins, let box = save.chests.min(by: { distance($0) < distance($1) }), distance(box) * scale < 22 {
                    feedbackCount += 1
                    withAnimation(.spring(duration: 0.36, bounce: 0.06)) {
                        selected = box.id
                        center = coordinate(box)
                        zoom = max(zoom, 16)
                    }
                    onChestTapped?(box.id)
                } else if selected != nil {
                    withAnimation(.snappy(duration: 0.22)) {
                        selected = nil
                    }
                }
            },
            onHoverAt: { viewPoint, viewSize in
                guard let viewPoint else {
                    hoverPoint = nil
                    return
                }
                let fit = max(0.001, min(viewSize.width / bounds.width, viewSize.height / bounds.height))
                let scale = fit * zoom
                let base = resolvedCenter
                let world = CGPoint(
                    x: base.x + (viewPoint.x - viewSize.width / 2) / scale,
                    y: base.y + (viewPoint.y - viewSize.height / 2) / scale
                )
                hoverPoint = bounds.contains(world) ? world : nil
            }
        )
        .scaleEffect(mapRevealed ? 1 : 0.985)
        .opacity(mapRevealed ? 1 : 0)
        .background(Color(uiColor: .systemGroupedBackground))
        .overlay(alignment: .topTrailing) {
            Button("地图工具", systemImage: layer == nil ? "map" : "map.fill") { toolsPresented = true }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .padding(12)
        }
        .sheet(isPresented: $toolsPresented, onDismiss: {
            if let point = editPoint {
                editPoint = nil
                editTerrain(point)
            }
        }) {
            WorldMapTools(save: save, origin: target ?? resolvedCenter, showChests: showPins,
                          layer: $layer, target: $target, layers: $layers,
                          editTerrain: { editPoint = $0 }, jump: focus)
        }
        .overlay(alignment: .topLeading) {
            if matchCount > 0 {
                HStack(spacing: 6) {
                    Button("上一个", systemImage: "chevron.left") { cycle(-1) }
                    Text("\(max(0, layers.index + 1))/\(matchCount)")
                        .font(.caption.monospacedDigit())
                    Button("下一个", systemImage: "chevron.right") { cycle(1) }
                    Button("关闭高亮", systemImage: "xmark") {
                        layers.survey = nil
                        layer = nil
                        layers.index = -1
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .glassEffect(.regular, in: .capsule)
                .padding(.leading, 14)
                .padding(.top, 56)
            }
        }
        .overlay(alignment: .topLeading) {
            statusPill
                .padding(14)
                .offset(y: hudRevealed ? 0 : -12)
                .opacity(hudRevealed ? 1 : 0)
        }
        .overlay(alignment: compactControls ? .trailing : .bottom) {
            Group {
                if compactControls {
                    verticalControls
                        .padding(.trailing, 12)
                        .padding(.bottom, bottomInset)
                        .offset(x: hudRevealed ? 0 : 18)
                } else {
                    horizontalControls
                        .padding(.bottom, max(16, bottomInset))
                        .offset(y: hudRevealed ? 0 : 18)
                }
            }
            .opacity(hudRevealed ? 1 : 0)
        }
        .background {
            Group {
                Button("") { animateCamera(zoom: zoom * 1.6, center: resolvedCenter) }
                    .keyboardShortcut("=", modifiers: [])
                Button("") { animateCamera(zoom: zoom * 1.6, center: resolvedCenter) }
                    .keyboardShortcut("+", modifiers: [])
                Button("") { animateCamera(zoom: zoom / 1.6, center: resolvedCenter) }
                    .keyboardShortcut("-", modifiers: [])
                Button("") { reset() }
                    .keyboardShortcut("0", modifiers: [])
                Button("") {
                    if selected != nil {
                        withAnimation(.snappy(duration: 0.2)) { selected = nil }
                    }
                }
                .keyboardShortcut(.escape, modifiers: [])
            }
            .frame(width: 0, height: 0)
            .opacity(0)
            .allowsHitTesting(false)
        }
        .sensoryFeedback(.selection, trigger: feedbackCount)
        .onAppear {
            layers.loadPins(save)
            runReveal()
            if let selected { focusOnChest(selected) }
        }
        .onChange(of: focusTrigger) { _, _ in
            focusOnChest(selected)
        }
        .onChange(of: ObjectIdentifier(save.map)) {
            zoom = 1
            center = nil
            selected = nil
            target = nil
            layer = nil
            layers = MapLayers()
            layers.loadPins(save)
            toolsPresented = false
            mapRevealed = false
            runReveal()
        }
    }

    private var statusPill: some View {
        HStack(spacing: 8) {
            if let hoverPoint {
                Text(compassText(for: hoverPoint))
            } else {
                if let survey = layers.survey {
                    Text(survey.title).foregroundStyle(.cyan)
                } else if let layer {
                    Text(layer.rawValue).foregroundStyle(.cyan)
                } else {
                    Text("\(save.width) × \(save.height)")
                }
                Text("·").foregroundStyle(.tertiary)
                HStack(spacing: 4) {
                    Circle().fill(.green).frame(width: 6, height: 6)
                    Text("出生")
                }
                Text("·").foregroundStyle(.tertiary)
                HStack(spacing: 4) {
                    Circle().fill(.yellow).stroke(Color.black.opacity(0.45), lineWidth: 0.5).frame(width: 6, height: 6)
                    Text("\(save.chests.count)")
                }
            }
            if zoom > 1.05 {
                Text("·").foregroundStyle(.tertiary)
                Text("\(Int(zoom.rounded()))×")
                    .contentTransition(.numericText())
            }
        }
        .font(.caption.weight(.medium).monospacedDigit())
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
        .animation(.snappy(duration: 0.2), value: zoom > 1.05)
    }

    private var horizontalControls: some View {
        HStack(spacing: 2) {
            controlButton("放大 (+)", systemImage: "plus", disabled: zoom >= maximumZoom) {
                feedbackCount += 1
                animateCamera(zoom: zoom * 1.8, center: resolvedCenter)
            }
            controlButton("缩小 (-)", systemImage: "minus", disabled: zoom <= 1) {
                feedbackCount += 1
                animateCamera(zoom: zoom / 1.8, center: resolvedCenter)
            }
            controlButton("重置视图 (0)", systemImage: "arrow.up.left.and.arrow.down.right") {
                reset()
            }
            Divider()
                .frame(height: 18)
                .padding(.horizontal, 4)
            controlButton("出生点", systemImage: "house") {
                focusOnSpawn()
            }
            controlButton(showPins ? "隐藏宝箱" : "显示宝箱", systemImage: showPins ? "shippingbox.fill" : "shippingbox", active: showPins) {
                feedbackCount += 1
                withAnimation(.spring(duration: 0.3, bounce: 0.25)) {
                    showPins.toggle()
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .capsule)
    }

    private var verticalControls: some View {
        VStack(spacing: 2) {
            controlButton("放大", systemImage: "plus", disabled: zoom >= maximumZoom) {
                feedbackCount += 1
                animateCamera(zoom: zoom * 1.8, center: resolvedCenter)
            }
            controlButton("缩小", systemImage: "minus", disabled: zoom <= 1) {
                feedbackCount += 1
                animateCamera(zoom: zoom / 1.8, center: resolvedCenter)
            }
            controlButton("重置视图", systemImage: "arrow.up.left.and.arrow.down.right") {
                reset()
            }
            Divider()
                .frame(width: 22)
                .padding(.vertical, 4)
            controlButton("出生点", systemImage: "house") {
                focusOnSpawn()
            }
            controlButton(showPins ? "隐藏宝箱" : "显示宝箱", systemImage: showPins ? "shippingbox.fill" : "shippingbox", active: showPins) {
                feedbackCount += 1
                withAnimation(.spring(duration: 0.3, bounce: 0.25)) {
                    showPins.toggle()
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
    }

    private func controlButton(
        _ title: String,
        systemImage: String,
        disabled: Bool = false,
        active: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body.weight(.medium))
                .foregroundStyle(active ? Color.orange : Color.primary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(MapButtonStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .help(title)
        .accessibilityLabel(title)
    }
}

private struct MapButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
    }
}

private struct WorldMapSurface: View, Animatable {
    let save: WorldSave
    let bounds: CGRect
    var zoom: CGFloat
    var centerX: CGFloat
    var centerY: CGFloat
    var pinScale: CGFloat
    let showPins: Bool
    let focused: WorldChest?
    let highlights: [CGPoint]
    let layers: MapLayers
    let records: [WorldPin]
    let target: CGPoint?
    let onHold: (CGPoint, CGSize) -> Void
    let onPanDelta: (CGSize, CGFloat) -> Void
    let onZoomAt: (CGFloat, CGPoint, CGSize) -> Void
    let onDoubleTapAt: (CGPoint, CGSize) -> Void
    let onSingleTapAt: (CGPoint, CGSize) -> Void
    let onHoverAt: (CGPoint?, CGSize) -> Void

    nonisolated var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(
                AnimatablePair(zoom, pinScale),
                AnimatablePair(centerX, centerY)
            )
        }
        set {
            zoom = newValue.first.first
            pinScale = newValue.first.second
            centerX = newValue.second.first
            centerY = newValue.second.second
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let fit = max(0.001, min(size.width / bounds.width, size.height / bounds.height))
            let scale = fit * zoom
            let offset = CGPoint(x: size.width / 2 - centerX * scale, y: size.height / 2 - centerY * scale)

            ZStack {
                Canvas { context, viewport in
                    let worldRect = CGRect(origin: offset, size: CGSize(width: bounds.width * scale, height: bounds.height * scale))
                    let map = Image(decorative: save.map, scale: 1).interpolation(.none)
                    context.draw(map, in: worldRect)

                    layers.textures?.draw(&context, offset: offset, scale: scale, viewport: viewport)
                    if let mask = layers.mask {
                        var dim = context
                        dim.blendMode = .multiply
                        dim.draw(Image(decorative: mask.image, scale: 1).interpolation(.none), in: worldRect)
                    }
                    if let survey = layers.survey {
                        context.fill(Path(worldRect), with: .color(.black.opacity(0.47)))
                        var overlay = context
                        overlay.blendMode = .screen
                        overlay.draw(Image(decorative: survey.image, scale: 1).interpolation(.none), in: worldRect)
                        if scale < 1.5 {
                            for point in survey.representatives {
                                let x = offset.x + point.x * scale
                                let y = offset.y + point.y * scale
                                context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 3, height: 3)), with: .color(.white))
                            }
                        }
                    }
                    if !highlights.isEmpty {
                        var dots = Path()
                        let visible = CGRect(origin: .zero, size: viewport).insetBy(dx: -6, dy: -6)
                        let radius = min(5, max(2, scale * 1.6))
                        for hit in highlights {
                            let point = CGPoint(x: offset.x + hit.x * scale, y: offset.y + hit.y * scale)
                            if visible.contains(point) {
                                dots.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius,
                                                           width: 2 * radius, height: 2 * radius))
                            }
                        }
                        context.stroke(dots, with: .color(.black), lineWidth: 1.5)
                        context.fill(dots, with: .color(.cyan))
                    }
                    if pinScale > 0.02 {
                        let spawnPoint = CGPoint(x: offset.x + CGFloat(save.spawnX) * scale, y: offset.y + CGFloat(save.spawnY) * scale)
                        if CGRect(origin: .zero, size: viewport).contains(spawnPoint) {
                            let r = 5 * pinScale
                            let spawnRing = Path(ellipseIn: CGRect(x: spawnPoint.x - r, y: spawnPoint.y - r, width: r * 2, height: r * 2))
                            context.fill(spawnRing, with: .color(.green))
                            context.stroke(spawnRing, with: .color(.white), lineWidth: 1.5)
                        }

                        if showPins {
                            let radius = max(1.8, min(5, scale * 1.9)) * pinScale
                            var markers = Path()
                            for box in save.chests {
                                let point = CGPoint(
                                    x: offset.x + CGFloat(box.x + 1) * scale,
                                    y: offset.y + CGFloat(box.y + 1) * scale
                                )
                                if CGRect(origin: .zero, size: viewport).contains(point) {
                                    markers.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
                                }
                            }
                            context.stroke(markers, with: .color(.black.opacity(0.85)), lineWidth: 1.5)
                            context.fill(markers, with: .color(.yellow))
                        }
                    }
                    for pin in layers.pins + records {
                        let spot = CGPoint(x: offset.x + CGFloat(pin.x) * scale, y: offset.y + CGFloat(pin.y) * scale)
                        guard CGRect(origin: .zero, size: viewport).contains(spot) else { continue }
                        let dot = Path(ellipseIn: CGRect(x: spot.x - 4, y: spot.y - 4, width: 8, height: 8))
                        context.fill(dot, with: .color(.orange))
                        context.stroke(dot, with: .color(.black), lineWidth: 1.5)
                        if scale >= 1 || records.count + layers.pins.count < 15 {
                            let label = Text(pin.name).font(.caption2.bold()).foregroundStyle(.white)
                            context.draw(label, at: CGPoint(x: spot.x, y: spot.y - 6), anchor: .bottom)
                        }
                    }
                }
                .allowsHitTesting(false)

                if let target {
                    Image(systemName: "scope")
                        .font(.title2.bold())
                        .foregroundStyle(.pink)
                        .shadow(color: .black, radius: 2)
                        .position(x: offset.x + target.x * scale, y: offset.y + target.y * scale)
                        .allowsHitTesting(false)
                }

                if let focused {
                    let x = offset.x + CGFloat(focused.x + 1) * scale
                    let y = offset.y + CGFloat(focused.y + 1) * scale
                    if CGRect(origin: .zero, size: size).insetBy(dx: -24, dy: -24).contains(CGPoint(x: x, y: y)) {
                        ChestReticle()
                            .position(x: x, y: y)
                            .allowsHitTesting(false)
                            .id(focused.id)
                    }
                }

                MapInteractionLayer(
                    onHold: { point in onHold(point, size) },
                    onPanDelta: { delta in onPanDelta(delta, scale) },
                    onZoomAt: { factor, point in onZoomAt(factor, point, size) },
                    onDoubleTapAt: { point in onDoubleTapAt(point, size) },
                    onSingleTapAt: { point in onSingleTapAt(point, size) },
                    onHoverAt: { point in onHoverAt(point, size) }
                )
            }
            .accessibilityLabel("世界地图，\(save.width) × \(save.height)，\(save.chests.count) 个宝箱")
        }
    }
}

private struct MapInteractionLayer: UIViewRepresentable {
    let onHold: (CGPoint) -> Void
    let onPanDelta: (CGSize) -> Void
    let onZoomAt: (CGFloat, CGPoint) -> Void
    let onDoubleTapAt: (CGPoint) -> Void
    let onSingleTapAt: (CGPoint) -> Void
    let onHoverAt: (CGPoint?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true

        let drag = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDrag(_:)))
        drag.maximumNumberOfTouches = 2
        drag.allowedScrollTypesMask = []
        drag.delegate = context.coordinator
        view.addGestureRecognizer(drag)

        let scrollZoom = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleScroll(_:)))
        scrollZoom.allowedTouchTypes = []
        scrollZoom.allowedScrollTypesMask = .all
        scrollZoom.delegate = context.coordinator
        view.addGestureRecognizer(scrollZoom)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        pinch.delegate = context.coordinator
        view.addGestureRecognizer(pinch)

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        view.addGestureRecognizer(singleTap)

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        view.addGestureRecognizer(doubleTap)
        singleTap.require(toFail: doubleTap)

        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleHold(_:)))
        view.addGestureRecognizer(hold)

        let hover = UIHoverGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleHover(_:)))
        view.addGestureRecognizer(hover)

        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: MapInteractionLayer
        private var lastPan = CGPoint.zero
        private var lastScrollY: CGFloat = 0

        init(parent: MapInteractionLayer) {
            self.parent = parent
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            (gestureRecognizer is UIPinchGestureRecognizer && otherGestureRecognizer is UIPanGestureRecognizer) ||
            (gestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer is UIPinchGestureRecognizer)
        }

        @objc func handleDrag(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view else { return }
            let translation = recognizer.translation(in: view)
            switch recognizer.state {
            case .began:
                lastPan = translation
            case .changed:
                let delta = CGSize(width: translation.x - lastPan.x, height: translation.y - lastPan.y)
                lastPan = translation
                parent.onPanDelta(delta)
            default:
                lastPan = .zero
            }
        }

        @objc func handleScroll(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view else { return }
            let translation = recognizer.translation(in: view)
            let location = recognizer.location(in: view)
            switch recognizer.state {
            case .began:
                lastScrollY = translation.y
            case .changed:
                let dy = translation.y - lastScrollY
                lastScrollY = translation.y
                if abs(dy) > 0.01 {
                    let factor = exp(-dy * 0.006)
                    parent.onZoomAt(factor, location)
                }
            default:
                lastScrollY = 0
            }
        }

        @objc func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
            guard let view = recognizer.view else { return }
            if recognizer.state == .changed {
                let factor = recognizer.scale
                recognizer.scale = 1
                parent.onZoomAt(factor, recognizer.location(in: view))
            }
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view else { return }
            parent.onSingleTapAt(recognizer.location(in: view))
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view else { return }
            parent.onDoubleTapAt(recognizer.location(in: view))
        }

        @objc func handleHold(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began, let view = recognizer.view else { return }
            parent.onHold(recognizer.location(in: view))
        }

        @objc func handleHover(_ recognizer: UIHoverGestureRecognizer) {
            guard let view = recognizer.view else { return }
            switch recognizer.state {
            case .began, .changed:
                parent.onHoverAt(recognizer.location(in: view))
            default:
                parent.onHoverAt(nil)
            }
        }
    }
}

private struct ChestReticle: View {
    @State private var pulsing = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.yellow.opacity(pulsing ? 0 : 0.75), lineWidth: 2)
                .frame(width: 28, height: 28)
                .scaleEffect(pulsing ? 1.85 : 1)
            Circle()
                .stroke(Color.black.opacity(0.85), lineWidth: 5)
                .frame(width: 26, height: 26)
            Circle()
                .stroke(Color.white, lineWidth: 2.5)
                .frame(width: 26, height: 26)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                pulsing = true
            }
        }
    }
}
