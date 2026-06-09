import SwiftUI
import SpriteKit

/// Scène SpriteKit des effets météo (particules natives, GPU). Fond transparent
/// → le dégradé de l'île reste visible dessous.
final class WeatherScene: SKScene {
    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .fill
        backgroundColor = .clear
        anchorPoint = .zero
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(sky: WeatherManager.Sky, isDay: Bool) {
        removeAllChildren()
        switch sky {
        case .rain:    addChild(rain())
        case .thunder: addChild(rain()); addLightning()
        case .snow:    addChild(snow())
        case .fog:     addChild(fog())
        case .clear:   if !isDay { addChild(stars()) }
        case .cloudy:  break
        }
    }

    // MARK: - Émetteurs

    private func rain() -> SKEmitterNode {
        let e = base(texture: drop)
        e.particleBirthRate = 260
        e.particleLifetime = 1.4
        e.position = CGPoint(x: size.width / 2, y: size.height + 12)
        e.particlePositionRange = CGVector(dx: size.width + 60, dy: 0)
        e.emissionAngle = -.pi / 2
        e.particleSpeed = 620; e.particleSpeedRange = 140
        e.particleAlpha = 0.35; e.particleAlphaRange = 0.15
        e.particleScaleRange = 0.4
        return e
    }

    private func snow() -> SKEmitterNode {
        let e = base(texture: dot(6))
        e.particleBirthRate = 50
        e.particleLifetime = 8
        e.position = CGPoint(x: size.width / 2, y: size.height + 8)
        e.particlePositionRange = CGVector(dx: size.width + 40, dy: 0)
        e.emissionAngle = -.pi / 2; e.emissionAngleRange = .pi / 5
        e.particleSpeed = 55; e.particleSpeedRange = 25
        e.particleAlpha = 0.7; e.particleAlphaRange = 0.2
        e.particleScale = 0.5; e.particleScaleRange = 0.3
        return e
    }

    private func fog() -> SKEmitterNode {
        let e = base(texture: dot(90))
        e.particleBirthRate = 3
        e.particleLifetime = 16
        e.position = CGPoint(x: -50, y: size.height / 2)
        e.particlePositionRange = CGVector(dx: 0, dy: size.height)
        e.emissionAngle = 0
        e.particleSpeed = 28; e.particleSpeedRange = 10
        e.particleAlpha = 0.10; e.particleAlphaRange = 0.05
        e.particleScale = 2; e.particleScaleRange = 1
        return e
    }

    private func stars() -> SKEmitterNode {
        let e = base(texture: dot(3))
        e.particleBirthRate = 7
        e.particleLifetime = 4
        e.position = CGPoint(x: size.width / 2, y: size.height * 0.65)
        e.particlePositionRange = CGVector(dx: size.width, dy: size.height * 0.7)
        e.particleSpeed = 0
        e.particleScale = 0.5; e.particleScaleRange = 0.3
        // Scintillement : alpha 0 → ~0.9 → 0.
        e.particleAlpha = 0
        let seq = SKKeyframeSequence(keyframeValues: [0.0, 0.9, 0.0], times: [0, 0.5, 1])
        e.particleAlphaSequence = seq
        return e
    }

    private func addLightning() {
        let flash = SKSpriteNode(color: .white, size: size)
        flash.anchorPoint = .zero
        flash.alpha = 0
        flash.zPosition = 10
        addChild(flash)
        let strike = SKAction.sequence([
            .fadeAlpha(to: 0.4, duration: 0.05),
            .fadeAlpha(to: 0, duration: 0.12),
            .fadeAlpha(to: 0.25, duration: 0.05),
            .fadeAlpha(to: 0, duration: 0.2)
        ])
        let wait = SKAction.wait(forDuration: 7, withRange: 6)
        flash.run(.repeatForever(.sequence([wait, strike])))
    }

    private func base(texture: SKTexture) -> SKEmitterNode {
        let e = SKEmitterNode()
        e.particleTexture = texture
        e.particleColor = .white
        e.particleColorBlendFactor = 1
        e.zPosition = 1
        return e
    }

    // MARK: - Textures générées

    private lazy var drop: SKTexture = shapeTexture(CGSize(width: 2, height: 12)) {
        NSBezierPath(roundedRect: $0, xRadius: 1, yRadius: 1)
    }
    private func dot(_ d: CGFloat) -> SKTexture {
        shapeTexture(CGSize(width: d, height: d)) { NSBezierPath(ovalIn: $0) }
    }
    private func shapeTexture(_ size: CGSize, _ path: (NSRect) -> NSBezierPath) -> SKTexture {
        let img = NSImage(size: size)
        img.lockFocus()
        NSColor.white.setFill()
        path(NSRect(origin: .zero, size: size)).fill()
        img.unlockFocus()
        return SKTexture(image: img)
    }
}

/// Pont SwiftUI : utilise la scène PERSISTANTE du manager (pas recréée lors des
/// transitions d'onglets) ; elle se reconfigure seulement quand la météo change.
struct WeatherSceneView: View {
    @ObservedObject var weather: WeatherManager

    var body: some View {
        SpriteView(scene: weather.scene, options: [.allowsTransparency])
            .allowsHitTesting(false)
            .onAppear { weather.applySky() }
            .onChange(of: weather.now) { _, _ in weather.applySky() }
    }
}
