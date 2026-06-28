import SwiftUI

@main
struct EyeBeeApp: App {

    // MARK: - Infrastructure

    @State private var coordinator: AppCoordinator
    @State private var engine: EyeTrackingEngine
    @State private var blinkClassifier: BlinkClassifier
    @State private var sleepManager: SleepModeManager
    @State private var settingsStore: UserSettingsStore
    @State private var fixationFilter = FixationFilter()
    @State private var calibrationManager = GazeCalibrationManager()
    @State private var tickCoordinator = GazeTickCoordinator(targetFrameRate: 30)

    @State private var showDebugOverlay = true
    @State private var showMountAlignment = false   // trigger TBD; debug-opened for now
    @State private var showAccuracyTest = false

    /// The unified depth-based flow (root = intent), loaded at launch.
    @State private var unifiedGraph: FlowGraph?

    // MARK: - Init

    init() {
        let settingsStore = UserSettingsStore()
        let loader = CardTreeLoader()
        let flows = loader.loadFlows()
        let resolver = CardTreeResolver(treeData: loader.loadTree())
        let v2Graphs = loader.loadV2Graphs()
        let unified = loader.loadUnifiedGraph()
        let coord = AppCoordinator(flows: flows, resolver: resolver, settings: settingsStore, v2Graphs: v2Graphs)

        let eng = EyeTrackingEngine()
        let classifier = BlinkClassifier()
        let sleepMgr = SleepModeManager(engine: eng)
        eng.blinkClassifier = classifier
        classifier.onSleepTrigger = { [weak sleepMgr] in
            sleepMgr?.enterSleep()
        }

        let calManager = GazeCalibrationManager()
        _ = calManager.load()
        eng.calibrationManager = calManager

        _coordinator = State(initialValue: coord)
        _engine = State(initialValue: eng)
        _blinkClassifier = State(initialValue: classifier)
        _sleepManager = State(initialValue: sleepMgr)
        _settingsStore = State(initialValue: settingsStore)
        _calibrationManager = State(initialValue: calManager)
        _unifiedGraph = State(initialValue: unified)
    }

    // MARK: - Body

    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .topLeading) {
                if !calibrationManager.isCalibrated {
                    // Calibration is isolated — no NavigationStack, no tick timers.
                    CalibrationView(
                        engine: engine,
                        calibrationManager: calibrationManager
                    )
                } else if let unifiedGraph {
                    // App root: DepthNavigator owns depth, so no NavigationStack.
                    CardFlowView(
                        graph: unifiedGraph,
                        engine: engine,
                        fixationFilter: fixationFilter,
                        isActive: { true },
                        onExit: {}             // root depth has no back
                    )
                    .environment(coordinator)
                    .environment(tickCoordinator)
                } else {
                    Text("카드 데이터를 불러올 수 없습니다")
                        .foregroundStyle(DSColor.textPrimary)
                }

                // Hidden ARKit anchor (drives tracking for calibration and main flow).
                EyeTrackingView(engine: engine)
                    .frame(width: 1, height: 1)

                GazeCursorLiveView(engine: engine, fixationFilter: fixationFilter)

                #if DEBUG
                if showDebugOverlay {
                    GazeDebugOverlayLiveView(
                        engine: engine,
                        fixationFilter: fixationFilter,
                        calibrationManager: calibrationManager,
                        onOpenAlignment: { showMountAlignment = true },
                        onOpenAccuracy: { showAccuracyTest = true },
                        onResetCalibration: { calibrationManager.reset() }
                    )
                }
                #endif

                if sleepManager.isSleeping {
                    SleepScreenView(sleepManager: sleepManager, engine: engine)
                        .transition(.opacity)
                }

                if showMountAlignment {
                    MountAlignmentView(engine: engine, onClose: { showMountAlignment = false })
                        .transition(.opacity)
                }

                // Gaze accuracy harness (debug-only; paper measurement #1).
                if showAccuracyTest {
                    GazeAccuracyTestView(engine: engine, onClose: { showAccuracyTest = false })
                        .transition(.opacity)
                }
            }
            .onAppear {
                if calibrationManager.isCalibrated {
                    coordinator.start()
                }
            }
            .onChange(of: calibrationManager.isCalibrated) { _, isCalibrated in
                if isCalibrated {
                    settingsStore.update { $0.hasCompletedOnboarding = true }
                    coordinator.start()
                }
            }
            #if DEBUG
            .onTapGesture(count: 3) {
                showDebugOverlay.toggle()
            }
            #endif
            .statusBarHidden(true)
        }
    }
}

// MARK: - Debug overlay wrapper (isolates @Observable reads)

#if DEBUG
struct GazeDebugOverlayLiveView: View {
    let engine: EyeTrackingEngine
    let fixationFilter: FixationFilter
    let calibrationManager: GazeCalibrationManager
    var onOpenAlignment: () -> Void = {}
    var onOpenAccuracy: () -> Void = {}
    var onResetCalibration: () -> Void = {}

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Full-screen positional layer (3 gaze points + card-center refs).
            GazeDebugPointsOverlay(
                rawProjectedPoint: engine.rawProjectedPoint,
                gazeScreenPoint: engine.gazeScreenPoint,
                filteredPoint: fixationFilter.filteredPoint,
                isGazeValid: engine.isGazeScreenPointValid,
                isBlinking: engine.isGazeInputBlockedByBlink
            )

            // Numeric readout panel (top-left).
            VStack(alignment: .leading, spacing: 0) {
                GazeDebugOverlay(
                    rawX: engine.rawLookAtX,
                    isTracking: engine.isTracking,
                    leftBlink: engine.leftEyeBlink,
                    rightBlink: engine.rightEyeBlink,
                    rawProjectedPoint: engine.rawProjectedPoint,
                    gazeScreenPoint: engine.gazeScreenPoint,
                    filteredPoint: fixationFilter.filteredPoint,
                    isFixating: fixationFilter.isFixating
                )

                // Calibration status + debug entries.
                HStack(spacing: 8) {
                    Text("Cal: \(calibrationManager.isCalibrated ? "ON" : "OFF") sX=\(String(format:"%.1f", calibrationManager.calibrationData.scaleX)) sY=\(String(format:"%.1f", calibrationManager.calibrationData.scaleY))")
                        .font(.caption2.monospaced())
                    Button(action: onOpenAlignment) {
                        Text("거치 정렬")
                            .font(.caption2.monospaced().bold())
                    }
                    .buttonStyle(.bordered)
                    Button(action: onOpenAccuracy) {
                        Text("정확도 측정")
                            .font(.caption2.monospaced().bold())
                    }
                    .buttonStyle(.bordered)
                    Button(action: onResetCalibration) {
                        Text("재보정")
                            .font(.caption2.monospaced().bold())
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(8)
            }
        }
    }
}
#endif
