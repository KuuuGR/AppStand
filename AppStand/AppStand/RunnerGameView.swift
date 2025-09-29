import SwiftUI

struct RunnerGameView: View {
    private struct GameConfig {
        static let playerSize: CGFloat = 40
        static let bulletSize = CGSize(width: 6, height: 16)
        static let bulletSpeed: CGFloat = 520
        static let enemyBaseSpeed: CGFloat = 120
        static let enemyMaxSpeed: CGFloat = 420
        static let playerYFraction: CGFloat = 0.85
        static let fireInterval: CGFloat = 0.18
        static let initialSpawnInterval: CGFloat = 1.1
        static let minSpawnInterval: CGFloat = 0.35
        static let laneMarkerHeight: CGFloat = 26
        static let laneMarkerWidth: CGFloat = 4
        static let backgroundSpeed: CGFloat = 220
        static let maxLives: Int = 3
    }

    private struct Bullet: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var speed: CGFloat
    }

    private struct Enemy: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var speed: CGFloat
        var emoji: String
        var size: CGFloat
    }

    @State private var playerX: CGFloat = 0
    @State private var bullets: [Bullet] = []
    @State private var enemies: [Enemy] = []
    @State private var score: Int = 0
    @State private var highScore: Int = 0
    @State private var lives: Int = GameConfig.maxLives
    @State private var isRunning: Bool = true

    @State private var lastTimestamp: TimeInterval = 0
    @State private var fireAccumulator: CGFloat = 0
    @State private var spawnAccumulator: CGFloat = 0
    @State private var spawnInterval: CGFloat = GameConfig.initialSpawnInterval
    @State private var bgOffset: CGFloat = 0

    private let enemyEmoji = ["🚚", "🚌", "🚓", "🚕", "🚑", "🚒", "🚜", "🏎️", "🚙", "🛻"]
    private let playerEmoji = "🚗"

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                // Background road
                LinearGradient(colors: [Color.black.opacity(0.15), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()

                // Center lane markers for motion parallax
                laneMarkers(height: proxy.size.height)

                // Gameplay area
                ZStack {
                    // Bullets
                    ForEach(bullets) { bullet in
                        Capsule()
                            .fill(Color.white)
                            .frame(width: GameConfig.bulletSize.width, height: GameConfig.bulletSize.height)
                            .position(x: bullet.x, y: bullet.y)
                            .shadow(radius: 2)
                    }

                    // Enemies
                    ForEach(enemies) { enemy in
                        Text(enemy.emoji)
                            .font(.system(size: enemy.size))
                            .position(x: enemy.x, y: enemy.y)
                            .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
                    }

                    // Player
                    Text(playerEmoji)
                        .font(.system(size: GameConfig.playerSize))
                        .position(x: playerX, y: proxy.size.height * GameConfig.playerYFraction)
                        .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 3)
                        .accessibilityIdentifier("Player")
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        playerX = clamp(value.location.x, 24, proxy.size.width - 24)
                    }
                )
                .onAppear { setup(in: proxy.size) }
                .overlay {
                    TimelineView(.animation) { timeline in
                        Color.clear
                            .onChange(of: timeline.date) { _, newDate in
                                step(timestamp: newDate.timeIntervalSinceReferenceDate, size: proxy.size)
                            }
                    }
                    .allowsHitTesting(false)
                }

                // HUD
                VStack {
                    HStack {
                        Text("🏁 \(score)")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(0..<lives, id: \.self) { _ in Text("❤️") }
                        }
                        .font(.headline)
                        Text("⏫ \(highScore)")
                            .font(.headline)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    Spacer()
                }

                if !isRunning {
                    VStack(spacing: 14) {
                        Text("Game Over")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                        Text("Score: \(score) • Best: \(highScore)")
                            .foregroundStyle(.white.opacity(0.9))
                        Button("Restart") { restart(in: proxy.size) }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.35))
                }
            }
        }
    }

    private func setup(in size: CGSize) {
        playerX = size.width * 0.5
        bullets.removeAll(keepingCapacity: true)
        enemies.removeAll(keepingCapacity: true)
        score = 0
        lives = GameConfig.maxLives
        isRunning = true
        spawnInterval = GameConfig.initialSpawnInterval
        fireAccumulator = 0
        spawnAccumulator = 0
        lastTimestamp = 0
        bgOffset = 0
    }

    private func restart(in size: CGSize) {
        setup(in: size)
    }

    private func step(timestamp: TimeInterval, size: CGSize) {
        guard isRunning else { return }
        defer { lastTimestamp = timestamp }
        guard lastTimestamp > 0 else { return }

        let dt = CGFloat(timestamp - lastTimestamp)

        // Background scrolling
        bgOffset += GameConfig.backgroundSpeed * dt

        // Auto-fire
        fireAccumulator += dt
        while fireAccumulator >= GameConfig.fireInterval {
            fireAccumulator -= GameConfig.fireInterval
            bullets.append(Bullet(x: playerX, y: size.height * GameConfig.playerYFraction - (GameConfig.playerSize * 0.6), speed: GameConfig.bulletSpeed))
        }

        // Spawn enemies
        spawnAccumulator += dt
        while spawnAccumulator >= spawnInterval {
            spawnAccumulator -= spawnInterval
            spawnWave(in: size)
            // Ramp difficulty
            spawnInterval = max(GameConfig.minSpawnInterval, spawnInterval * 0.97)
        }

        // Update bullets
        for i in bullets.indices { bullets[i].y -= bullets[i].speed * dt }
        bullets.removeAll { $0.y < -40 }

        // Update enemies
        for i in enemies.indices { enemies[i].y += enemies[i].speed * dt }

        // Collisions: bullets vs enemies
        resolveBulletEnemyCollisions()

        // Collisions: enemies vs player or missed
        let playerFrame = CGRect(
            x: playerX - GameConfig.playerSize * 0.5,
            y: size.height * GameConfig.playerYFraction - GameConfig.playerSize * 0.5,
            width: GameConfig.playerSize,
            height: GameConfig.playerSize
        )

        var lostLife = false
        enemies.removeAll { enemy in
            let enemyFrame = CGRect(x: enemy.x - enemy.size * 0.45, y: enemy.y - enemy.size * 0.45, width: enemy.size * 0.9, height: enemy.size * 0.9)
            if enemyFrame.intersects(playerFrame) {
                lostLife = true
                return true
            }
            if enemy.y > size.height + 40 {
                lostLife = true
                return true
            }
            return false
        }

        if lostLife {
            lives -= 1
            if lives <= 0 {
                isRunning = false
                highScore = max(highScore, score)
            }
        }
    }

    private func spawnWave(in size: CGSize) {
        let count = Int.random(in: 1...3)
        let laneCount = 6
        let laneWidth = size.width / CGFloat(laneCount)
        var chosen: Set<Int> = []

        for _ in 0..<count {
            var lane = Int.random(in: 0..<laneCount)
            while chosen.contains(lane) { lane = Int.random(in: 0..<laneCount) }
            chosen.insert(lane)

            let x = laneWidth * (CGFloat(lane) + 0.5)
            let emoji = enemyEmoji.randomElement() ?? "🚚"
            let sizeFactor: CGFloat = [.random(in: 0.9...1.1)].first!
            let enemySize = GameConfig.playerSize * sizeFactor
            let speed = min(GameConfig.enemyMaxSpeed, GameConfig.enemyBaseSpeed + CGFloat(score) * 2.0 + CGFloat.random(in: 0...40))
            enemies.append(Enemy(x: clamp(x, 24, size.width - 24), y: -40, speed: speed, emoji: emoji, size: enemySize))
        }
    }

    private func resolveBulletEnemyCollisions() {
        var toRemoveEnemy: Set<UUID> = []
        var toRemoveBullet: Set<UUID> = []

        for enemy in enemies {
            let enemyFrame = CGRect(x: enemy.x - enemy.size * 0.45, y: enemy.y - enemy.size * 0.45, width: enemy.size * 0.9, height: enemy.size * 0.9)
            for bullet in bullets {
                let bulletFrame = CGRect(x: bullet.x - GameConfig.bulletSize.width * 0.5, y: bullet.y - GameConfig.bulletSize.height * 0.5, width: GameConfig.bulletSize.width, height: GameConfig.bulletSize.height)
                if bulletFrame.intersects(enemyFrame) {
                    toRemoveEnemy.insert(enemy.id)
                    toRemoveBullet.insert(bullet.id)
                    score += 1
                }
            }
        }

        enemies.removeAll { toRemoveEnemy.contains($0.id) }
        bullets.removeAll { toRemoveBullet.contains($0.id) }
    }

    private func laneMarkers(height: CGFloat) -> some View {
        let spacing = GameConfig.laneMarkerHeight * 1.2
        let count = Int(ceil((height + spacing) / spacing)) + 2
        let startY = -GameConfig.laneMarkerHeight + (bgOffset.truncatingRemainder(dividingBy: spacing))

        return ZStack {
            ForEach(0..<count, id: \.self) { i in
                Rectangle()
                    .fill(Color.white.opacity(0.25))
                    .frame(width: GameConfig.laneMarkerWidth, height: GameConfig.laneMarkerHeight)
                    .position(x: UIScreen.main.bounds.width * 0.5, y: startY + CGFloat(i) * spacing)
            }
        }
        .allowsHitTesting(false)
    }

    private func clamp(_ value: CGFloat, _ minV: CGFloat, _ maxV: CGFloat) -> CGFloat {
        max(minV, min(maxV, value))
    }
}

#Preview { RunnerGameView() }


