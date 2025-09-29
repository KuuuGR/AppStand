import SwiftUI

struct RunnerGameView: View {
    private struct Car {
        static let size = CGSize(width: 60, height: 30)
        static let jumpVelocity: CGFloat = 12
        static let gravity: CGFloat = -28
        static let groundY: CGFloat = 0
    }

    private struct Obstacle: Identifiable {
        let id = UUID()
        var x: CGFloat
        let width: CGFloat
        let height: CGFloat
    }

    @State private var carY: CGFloat = Car.groundY
    @State private var carVelocity: CGFloat = 0
    @State private var isOnGround: Bool = true
    @State private var obstacles: [Obstacle] = []
    @State private var gameSpeed: CGFloat = 220
    @State private var lastTimestamp: TimeInterval = 0
    @State private var isRunning: Bool = true
    @State private var score: Int = 0
    @State private var highScore: Int = 0

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: [Color.black.opacity(0.2), Color.black.opacity(0.5)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack {
                        Text("Score: \(score)")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        Text("Best: \(highScore)")
                            .font(.headline)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    ZStack(alignment: .bottomLeading) {
                        Color.clear

                        // Ground line
                        Rectangle()
                            .fill(Color.white.opacity(0.25))
                            .frame(height: 2)
                            .offset(y: -Car.groundY)

                        // Car
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(LinearGradient(colors: [.white, .white.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: Car.size.width, height: Car.size.height)
                            .overlay(alignment: .bottom) {
                                HStack(spacing: 8) {
                                    Circle().fill(Color.black).frame(width: 10, height: 10)
                                    Circle().fill(Color.black).frame(width: 10, height: 10)
                                }
                                .offset(y: 5)
                            }
                            .offset(x: 40, y: -Car.groundY - 10 + carY)

                        // Obstacles
                        ForEach(obstacles) { obs in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.white.opacity(0.9))
                                .frame(width: obs.width, height: obs.height)
                                .offset(x: obs.x, y: -Car.groundY - obs.height)
                        }

                        if !isRunning {
                            VStack(spacing: 12) {
                                Text("Game Over")
                                    .font(.title2.weight(.bold))
                                    .foregroundStyle(.white)
                                Button("Restart") {
                                    restart(in: proxy.size)
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.black.opacity(0.35))
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(TapGesture().onEnded {
                        jump()
                    })
                    .simultaneousGesture(DragGesture(minimumDistance: 0).onEnded { _ in
                        jump()
                    })
                    .onAppear {
                        setup(in: proxy.size)
                    }
                    .onChange(of: proxy.size) { _, newSize in
                        // Adjust obstacle spawn bounds when layout changes
                        clampObstacles(to: newSize)
                    }
                    .overlay {
                        TimelineView(.animation) { timeline in
                            Color.clear
                                .onChange(of: timeline.date) { _, newDate in
                                    step(timestamp: newDate.timeIntervalSinceReferenceDate, size: proxy.size)
                                }
                        }
                        .allowsHitTesting(false)
                    }

                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func setup(in size: CGSize) {
        carY = Car.groundY
        carVelocity = 0
        isOnGround = true
        score = 0
        isRunning = true
        obstacles.removeAll(keepingCapacity: true)
        spawnInitialObstacles(in: size)
    }

    private func restart(in size: CGSize) {
        setup(in: size)
    }

    private func spawnInitialObstacles(in size: CGSize) {
        let laneWidth = size.width
        var x: CGFloat = laneWidth * 0.6
        while x < laneWidth * 2.2 {
            obstacles.append(makeObstacle(at: x))
            x += randomGap()
        }
    }

    private func makeObstacle(at x: CGFloat) -> Obstacle {
        let h = CGFloat.random(in: 24...54)
        let w = CGFloat.random(in: 12...26)
        return Obstacle(x: x, width: w, height: h)
    }

    private func randomGap() -> CGFloat {
        CGFloat.random(in: 160...280)
    }

    private func clampObstacles(to size: CGSize) {
        obstacles = obstacles.filter { $0.x > -60 && $0.x < size.width * 2.5 }
    }

    private func jump() {
        guard isRunning else { return }
        if isOnGround {
            isOnGround = false
            carVelocity = Car.jumpVelocity
        }
    }

    private func step(timestamp: TimeInterval, size: CGSize) {
        guard isRunning else { return }
        defer { lastTimestamp = timestamp }
        guard lastTimestamp > 0 else { return }

        let dt = CGFloat(timestamp - lastTimestamp)

        // Update car vertical physics
        carVelocity += Car.gravity * dt
        carY += carVelocity
        if carY <= Car.groundY {
            carY = Car.groundY
            carVelocity = 0
            isOnGround = true
        }

        // Move obstacles
        let dx = gameSpeed * dt
        for i in obstacles.indices {
            obstacles[i].x -= dx
        }

        // Recycle off-screen obstacles and increment score
        if let first = obstacles.first, first.x + first.width < -10 {
            obstacles.removeFirst()
            let newX = (obstacles.last?.x ?? (size.width * 0.8)) + randomGap()
            obstacles.append(makeObstacle(at: newX))
            score += 1
            if score % 5 == 0 {
                gameSpeed = min(gameSpeed + 12, 520)
            }
        }

        // Collision detection (AABB)
        let carFrame = CGRect(x: 40, y: size.height - Car.groundY - 10 - Car.size.height - carY, width: Car.size.width, height: Car.size.height)
        for obs in obstacles {
            let obsFrame = CGRect(x: obs.x, y: size.height - Car.groundY - obs.height, width: obs.width, height: obs.height)
            if carFrame.intersects(obsFrame) {
                isRunning = false
                highScore = max(highScore, score)
                break
            }
        }
    }
}

#Preview {
    RunnerGameView()
}


