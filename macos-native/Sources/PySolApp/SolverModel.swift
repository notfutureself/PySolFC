import Foundation
import PySolEngine

/// The two sides of the current-game page.
enum CurrentSection: Hashable {
    case actions
    case solver
}

enum InterruptChoice {
    case proceed
    case cancel
}

enum DealChange: Equatable {
    case newDeal
    case restart
    case commitField(Int)
    case select(String)
    case returnToPrevious
}

extension AppModel {
    var automaticSolverAvailable: Bool {
        AutomaticSolverPolicy.isAvailable(gameID: game.metadata.id)
    }

    var automaticSolverSwitchOn: Bool {
        automaticSolverAvailable && profile.automaticSolver
    }

    func solverVerdictText() -> String? {
        switch solverVerdict {
        case .winnable: text("solver.winnable")
        case .unwinnable: text("solver.unwinnable")
        case .undetermined: text("solver.undetermined")
        case nil: nil
        }
    }

    func solverProgressText() -> String {
        StringCatalog.format("solver.running", catalogLanguage, solverNodes)
    }

    func setAutomaticSolver(_ enabled: Bool) {
        guard automaticSolverAvailable else { return }
        profile.automaticSolver = enabled
        persist()
        if enabled {
            holdAutomatic = false
            if !solverRunning {
                scheduleAutomaticSolver()
            }
        } else if solverRunning, !solverManual {
            stopSolver()
        }
    }

    func startManualSolver() {
        guard !isReplaying else { return }
        holdAutomatic = false
        beginSolver(budget: AutomaticSolverPolicy.manualBudget, manual: true)
    }

    /// Menu and sidebar hard stop. The search ends on the next position it checks.
    func stopSolver() {
        holdAutomatic = true
        cancelSolverSearch()
    }

    func solverAllows(_ change: DealChange) -> Bool {
        guard solverRunning else { return true }
        pendingDealChange = change
        interruptChoice = .cancel
        confirmSolverCancel = true
        return false
    }

    func solverDialogDismissed() {
        let proceed = interruptChoice == .proceed
        let change = pendingDealChange
        guard change != nil || proceed else { return }
        interruptChoice = .cancel
        pendingDealChange = nil
        guard proceed, let change else {
            dealField = String(game.state.dealNumber)
            return
        }
        holdAutomatic = false
        cancelSolverSearch()
        switch change {
        case .newDeal:
            performNewDeal()
        case .restart:
            performRestartDeal()
        case .commitField(let number):
            performCommitDealField(number)
        case .select(let id):
            performSelectGame(id)
        case .returnToPrevious:
            performReturnToPreviousGame()
        }
    }

    func noteSolverPositionChanged(played action: MoveAction? = nil) {
        if !isReplaying {
            holdAutomatic = false
        }
        noteHintRoute(played: action)
        cancelSolverSearch()
        if !isReplaying {
            scheduleAutomaticSolver()
        }
    }

    /// A move that follows the stored route keeps the hint option. Any other change turns it off.
    func noteHintRoute(played action: MoveAction?) {
        guard !hintRoute.isEmpty else {
            solverAsHint = false
            return
        }
        if let action, hintRoute.indices.contains(hintRouteIndex), action == hintRoute[hintRouteIndex] {
            hintRouteIndex += 1
            if !hintRoute.indices.contains(hintRouteIndex) {
                clearHintRoute()
            }
            return
        }
        clearHintRoute()
    }

    func clearHintRoute() {
        hintRoute = []
        hintRouteIndex = 0
        solverAsHint = false
    }

    func scheduleAutomaticSolver() {
        guard profile.automaticSolver, automaticSolverAvailable, !holdAutomatic else { return }
        guard !solverRunning, !isReplaying, !game.state.won else { return }
        beginSolver(budget: AutomaticSolverPolicy.automaticBudget, manual: false)
    }

    func beginSolver(budget: SolverBudget, manual: Bool) {
        solverControl?.cancel()
        let control = SolverControl()
        solverControl = control
        solverRunID += 1
        let run = solverRunID
        solverManual = manual
        solverRunning = true
        solverVerdict = nil
        solverRoute = []
        solverNodes = 0
        let snapshot = game
        solverTask = Task { [weak self] in
            let handle = await SolverCoordinator.shared.start(
                game: snapshot,
                budget: budget,
                control: control,
                progress: { progress in
                    let nodes = progress.nodes
                    Task { @MainActor in
                        self?.noteSolverNodes(nodes, run: run)
                    }
                }
            )
            let result = await handle.value()
            await MainActor.run {
                self?.finishSolver(result, run: run)
            }
        }
    }

    func cancelSolverSearch() {
        solverControl?.cancel()
        solverControl = nil
        solverRunID += 1
        solverRunning = false
        solverVerdict = nil
        solverRoute = []
        solverNodes = 0
    }

    func noteSolverNodes(_ nodes: Int, run: UInt64) {
        guard run == solverRunID, solverRunning else { return }
        solverNodes = nodes
    }

    func finishSolver(_ result: SolverResult, run: UInt64) {
        guard run == solverRunID else { return }
        solverRunning = false
        solverNodes = result.nodes
        guard result.stop != .cancelled else {
            solverVerdict = nil
            solverRoute = []
            return
        }
        solverVerdict = result.verdict
        solverRoute = result.verdict == .winnable ? result.route : []
        if result.verdict == .winnable, !result.route.isEmpty {
            hintRoute = result.route
            hintRouteIndex = 0
        } else if result.verdict == .unwinnable {
            clearHintRoute()
        }
    }
}
