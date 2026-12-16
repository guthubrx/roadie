import Foundation
import RoadieAX
import RoadieCore

public enum TextFormatter {
    public static func windows(_ windows: [ScopedWindowSnapshot]) -> String {
        let scopedWindows = windows.filter { $0.scope != nil }
        guard !scopedWindows.isEmpty else { return "No tileable windows found." }
        var lines = ["WID\tPID\tAPP\tTITLE\tSCOPE\tPIN\tFRAME"]
        for entry in scopedWindows {
            let window = entry.window
            let scope = entry.scope?.description ?? "-"
            let pin = entry.pin?.pinScope.rawValue ?? "-"
            let frame = "\(Int(window.frame.x)),\(Int(window.frame.y)) \(Int(window.frame.width))x\(Int(window.frame.height))"
            lines.append("\(window.id.rawValue)\t\(window.pid)\t\(window.appName)\t\(window.title)\t\(scope)\t\(pin)\t\(frame)")
        }
        return lines.joined(separator: "\n")
    }

    public static func displays(_ displays: [DisplaySnapshot], state: PersistentStageState? = nil) -> String {
        guard !displays.isEmpty else { return "No displays found." }
        var lines = ["ACTIVE\tINDEX\tMAIN\tNAME\tUUID\tFRAME"]
        for display in displays {
            let main = display.isMain ? "*" : ""
            let active = display.id == state?.activeDisplayID ? "*" : ""
            let frame = "\(Int(display.frame.x)),\(Int(display.frame.y)) \(Int(display.frame.width))x\(Int(display.frame.height))"
            lines.append("\(active)\t\(display.index)\t\(main)\t\(display.name)\t\(display.id.rawValue)\t\(frame)")
        }
        return lines.joined(separator: "\n")
    }

    /// Écran actif : celui de l'état persistant, sinon celui de la fenêtre focalisée, sinon le premier.
    public static func currentDisplaySnapshot(_ snapshot: DaemonSnapshot, state: PersistentStageState? = nil) -> DisplaySnapshot? {
        let activeDisplay = state?.activeDisplayID.flatMap { id in
            snapshot.displays.first { $0.id == id }
        }
        return activeDisplay ?? displayContainingFocusedWindow(in: snapshot) ?? snapshot.displays.first
    }

    public static func currentDisplay(_ snapshot: DaemonSnapshot, state: PersistentStageState? = nil) -> String {
        guard let display = currentDisplaySnapshot(snapshot, state: state) else {
            return "No displays found."
        }
        let frame = "\(Int(display.frame.x)),\(Int(display.frame.y)) \(Int(display.frame.width))x\(Int(display.frame.height))"
        return [
            "INDEX\tMAIN\tNAME\tUUID\tFRAME",
            "\(display.index)\t\(display.isMain ? "*" : "")\t\(display.name)\t\(display.id.rawValue)\t\(frame)"
        ].joined(separator: "\n")
    }

    /// Permissions du daemon s'il tourne (statut publié), sinon celles du processus `roadie`.
    public static func permissions(daemon: DaemonStatusReading, localAccessibility: Bool, localScreenRecording: Bool) -> String {
        if daemon.isRunning, let status = daemon.status {
            return [
                "daemon=running",
                "accessibilityTrusted=\(status.accessibilityTrusted)",
                "screenRecordingGranted=\(status.screenRecordingGranted)",
                "source=roadied pid=\(status.pid)"
            ].joined(separator: "\n")
        }
        return [
            "daemon=stopped reason=\(daemon.state)",
            "accessibilityTrusted=\(localAccessibility)",
            "screenRecordingGranted=\(localScreenRecording)",
            "source=roadie-cli"
        ].joined(separator: "\n")
    }

    public static func focusStatus(_ snapshot: DaemonSnapshot) -> String {
        guard let focusedWindowID = snapshot.focusedWindowID else {
            return "No focused tileable window."
        }
        guard let entry = snapshot.windows.first(where: { $0.window.id == focusedWindowID }) else {
            return "Focused window \(focusedWindowID.rawValue) is not tileable."
        }
        let window = entry.window
        let scope = entry.scope?.description ?? "-"
        let frame = "\(Int(window.frame.x)),\(Int(window.frame.y)) \(Int(window.frame.width))x\(Int(window.frame.height))"
        return [
            "WID\tAPP\tTITLE\tSCOPE\tFRAME",
            "\(window.id.rawValue)\t\(window.appName)\t\(window.title)\t\(scope)\t\(frame)"
        ].joined(separator: "\n")
    }

    public static func targets(_ report: TargetQueryReport) -> String {
        guard !report.targets.isEmpty else {
            return report.error.map { "No targets found. error=\($0)" } ?? "No targets found."
        }
        var lines = ["LABEL\tKIND\tACTIVE\tTITLE\tSUBTITLE\tID\tACTIONS"]
        for target in report.targets {
            lines.append([
                target.label,
                target.kind.rawValue,
                target.isActive ? "*" : "",
                target.title,
                target.subtitle,
                target.id,
                target.actions.map(\.rawValue).joined(separator: ",")
            ].joined(separator: "\t"))
        }
        if let error = report.error {
            lines.append("partial_error=\(error)")
        }
        return lines.joined(separator: "\n")
    }

    public static func targetInspection(_ inspection: TargetInspection) -> String {
        var lines = [
            "id=\(inspection.target.id)",
            "label=\(inspection.target.label)",
            "kind=\(inspection.target.kind.rawValue)",
            "summary=\(inspection.summary)",
            "source=\(inspection.state.source)"
        ]
        if let app = inspection.identity.app { lines.append("app=\(app)") }
        if let bundleID = inspection.identity.bundleId { lines.append("bundleId=\(bundleID)") }
        if let title = inspection.identity.title { lines.append("title=\(title)") }
        if let windowID = inspection.identity.windowId { lines.append("windowId=\(windowID)") }
        if let displayID = inspection.identity.displayId { lines.append("displayId=\(displayID)") }
        if let desktopID = inspection.identity.desktopId { lines.append("desktopId=\(desktopID)") }
        if let stageID = inspection.identity.stageId { lines.append("stageId=\(stageID)") }
        if let tileable = inspection.state.tileable { lines.append("tileable=\(tileable)") }
        if let floating = inspection.state.floating { lines.append("floating=\(floating)") }
        if let pinned = inspection.state.pinned { lines.append("pinned=\(pinned)") }
        if let focused = inspection.state.focused { lines.append("focused=\(focused)") }
        if let activeStage = inspection.state.activeStage { lines.append("activeStage=\(activeStage)") }
        if !inspection.reasons.isEmpty {
            lines.append("reasons=\(inspection.reasons.joined(separator: ","))")
        }
        return lines.joined(separator: "\n")
    }

    public static func targetPick(_ pick: TargetPickResult) -> String {
        if let result = pick.result {
            return result.message
        }
        if !pick.candidates.isEmpty {
            var lines = ["ambiguous target: \(pick.query)", "LABEL\tKIND\tTITLE\tSUBTITLE\tID\tACTIONS"]
            for target in pick.candidates {
                lines.append([
                    target.label,
                    target.kind.rawValue,
                    target.title,
                    target.subtitle,
                    target.id,
                    target.actions.map(\.rawValue).joined(separator: ",")
                ].joined(separator: "\t"))
            }
            return lines.joined(separator: "\n")
        }
        return pick.error.map { "target pick failed: \($0)" } ?? "target pick: no result"
    }

    public static func targetOverlay(_ state: TargetOverlayState) -> String {
        if !state.visible {
            return "targets overlay hidden"
        }
        let mode = state.labelsOnly ? "labels-only" : "overlay"
        return [targets(state.report), "overlay=\(mode)"].joined(separator: "\n")
    }

    public static func targetGrid(_ report: TargetGridReport) -> String {
        if let error = report.error {
            return "grid error=\(error)"
        }
        var lines = ["PATH\tLABEL\tDISPLAY\tROW\tCOL\tFRAME"]
        for cell in report.cells {
            lines.append([
                cell.path,
                cell.label,
                "\(cell.display.index):\(cell.display.name)",
                "\(cell.row + 1)",
                "\(cell.column + 1)",
                "\(Int(cell.frame.x)),\(Int(cell.frame.y)) \(Int(cell.frame.width))x\(Int(cell.frame.height))"
            ].joined(separator: "\t"))
        }
        return lines.joined(separator: "\n")
    }

    public static func targetMacroList(_ report: TargetMacroListReport) -> String {
        guard !report.names.isEmpty else {
            return "No recordings found. directory=\(report.directory)"
        }
        return (["RECORDING"] + report.names).joined(separator: "\n")
    }

    public static func targetMacro(_ recording: TargetMacroRecording) -> String {
        [
            "name=\(recording.name)",
            "createdAt=\(recording.createdAt)",
            "durationSeconds=\(recording.durationSeconds)",
            "events=\(recording.events.count)"
        ].joined(separator: "\n")
    }

    /// Diagnostic : état réel du daemon et de ses permissions (statut publié), validité
    /// de la config, puis état courant des écrans, stages et fenêtres.
    public static func doctor(
        daemon: DaemonStatusReading,
        config: ConfigValidationReport,
        snapshot: DaemonSnapshot,
        plan: ApplyPlan,
        persistentState: PersistentStageState? = nil
    ) -> String {
        let tileable = snapshot.windows.filter { $0.window.isTileCandidate && $0.scope != nil }
        let focused = snapshot.focusedWindowID.map(String.init(describing:)) ?? "-"
        let activeDisplayID = persistentState?.activeDisplayID ?? displayContainingFocusedWindow(in: snapshot)?.id
        let activeDisplay = activeDisplayID.flatMap { id in snapshot.displays.first { $0.id == id } }
        let activeDesktop = activeDisplayID.flatMap { persistentState?.currentDesktopID(for: $0).rawValue }
        let activeStage = activeDisplayID.flatMap { displayID -> String? in
            let desktopID = persistentState?.currentDesktopID(for: displayID) ?? DesktopID(rawValue: 1)
            return persistentState?
                .scopes
                .first { $0.displayID == displayID && $0.desktopID == desktopID }?
                .activeStageID
                .rawValue
        }
        let status = daemon.status
        let daemonLine = daemon.isRunning
            ? "daemon=running pid=\(status?.pid ?? 0) mode=\(status?.mode ?? "-") version=\(status?.roadieVersion ?? "-")"
            : "daemon=stopped reason=\(daemon.state)"
        let accessibility = daemon.isRunning ? status.map { String($0.accessibilityTrusted) } ?? "unknown" : "unknown"
        let screenRecording = daemon.isRunning ? status.map { String($0.screenRecordingGranted) } ?? "unknown" : "unknown"
        let configError = config.items.first { $0.level == .error }
        let configLine = configError.map { "config=error \($0.path): \($0.message)" } ?? "config=ok"
        let healthy = daemon.isRunning
            && status?.accessibilityTrusted == true
            && !config.hasErrors
            && !snapshot.displays.isEmpty
        return [
            "status=\(healthy ? "ok" : "needs-attention")",
            daemonLine,
            "accessibilityTrusted=\(accessibility)",
            "screenRecordingGranted=\(screenRecording)",
            configLine,
            "displays=\(snapshot.displays.count)",
            "activeDisplay=\(activeDisplay?.index.description ?? "-") \(activeDisplay?.name ?? "-")",
            "activeDesktop=\(activeDesktop.map(String.init) ?? "-")",
            "activeStage=\(activeStage ?? "-")",
            "tileableWindows=\(tileable.count)",
            "focusedWindow=\(focused)",
            "pendingLayoutCommands=\(plan.commands.count)"
        ].joined(separator: "\n")
    }

    public static func selfTest(_ report: SelfTestReport) -> String {
        let status = report.failed ? "fail" : "ok"
        var lines = ["status=\(status)"]
        for check in report.checks {
            lines.append("\(check.level.rawValue)\t\(check.name)\t\(check.message)")
        }
        return lines.joined(separator: "\n")
    }

    public static func stateAudit(_ report: StateAuditReport) -> String {
        let status = report.failed ? "fail" : "ok"
        var lines = ["status=\(status)"]
        for check in report.checks {
            lines.append("\(check.level.rawValue)\t\(check.name)\t\(check.message)")
        }
        return lines.joined(separator: "\n")
    }

    public static func stateHeal(_ report: StateHealReport) -> String {
        var lines = ["repaired=\(report.repaired)"]
        lines.append(contentsOf: stateAudit(report.audit).split(separator: "\n").map(String.init))
        return lines.joined(separator: "\n")
    }

    public static func daemonHealth(_ report: DaemonHealthReport) -> String {
        let status = report.failed ? "fail" : "ok"
        var lines = ["status=\(status)"]
        for check in report.checks {
            lines.append("\(check.level.rawValue)\t\(check.name)\t\(check.message)")
        }
        return lines.joined(separator: "\n")
    }

    public static func daemonHeal(_ report: DaemonHealReport) -> String {
        [
            "status=\(report.failed ? "fail" : "ok")",
            "parking=\(displayParking(report.parking).replacingOccurrences(of: "\n", with: " "))",
            "stateRepaired=\(report.state.repaired)",
            "layoutAttempted=\(report.layout.attempted)",
            "layoutApplied=\(report.layout.applied)",
            "layoutClamped=\(report.layout.clamped)",
            "layoutFailed=\(report.layout.failed)",
            "healthFailed=\(report.health.failed)"
        ].joined(separator: "\n")
    }

    public static func displayParking(_ report: DisplayParkingReport) -> String {
        var lines = [
            "kind=\(report.kind.rawValue)",
            "reason=\(report.reason.rawValue)",
            "parkedStages=\(report.parkedStageCount)",
            "restoredStages=\(report.restoredStageCount)",
            "skippedStages=\(report.skippedStageCount)"
        ]
        if let originDisplayID = report.originDisplayID {
            lines.append("originDisplay=\(originDisplayID.rawValue)")
        }
        if let originLogicalDisplayID = report.originLogicalDisplayID {
            lines.append("originLogicalDisplay=\(originLogicalDisplayID.rawValue)")
        }
        if let hostDisplayID = report.hostDisplayID {
            lines.append("hostDisplay=\(hostDisplayID.rawValue)")
        }
        if let restoredDisplayID = report.restoredDisplayID {
            lines.append("restoredDisplay=\(restoredDisplayID.rawValue)")
        }
        if !report.candidateDisplayIDs.isEmpty {
            lines.append("candidateDisplays=\(report.candidateDisplayIDs.map(\.rawValue).joined(separator: ","))")
        }
        if let confidence = report.confidence {
            lines.append("confidence=\(String(format: "%.3f", confidence))")
        }
        return lines.joined(separator: "\n")
    }

    public static func metrics(_ metrics: RoadieMetrics) -> String {
        [
            "displays=\(metrics.displays)",
            "tileableWindows=\(metrics.tileableWindows)",
            "scopedWindows=\(metrics.scopedWindows)",
            "activeStages=\(metrics.activeStages)",
            "persistentScopes=\(metrics.persistentScopes)",
            "pendingLayoutCommands=\(metrics.pendingLayoutCommands)",
            "staleScopes=\(metrics.staleScopes)",
            "duplicateWindows=\(metrics.duplicateWindows)",
            "staleMembers=\(metrics.staleMembers)"
        ].joined(separator: "\n")
    }

    public static func treeDump(_ dump: TreeDump) -> String {
        guard !dump.displays.isEmpty else { return "No displays found." }
        var lines: [String] = []
        for display in dump.displays {
            lines.append("Display \(display.index): \(display.name) \(display.id.rawValue)")
            for desktop in display.desktops {
                lines.append("  \(desktop.active ? "*" : "-") Desktop \(desktop.id.rawValue)")
                for stage in desktop.stages {
                    lines.append("    \(stage.active ? "*" : "-") Stage \(stage.id.rawValue) \(stage.mode.rawValue) \(stage.name)")
                    for window in stage.windows {
                        lines.append("      \(window.live ? "*" : "!") \(window.id.rawValue) \(window.appName) \(window.title)")
                    }
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    public static func configValidation(_ report: ConfigValidationReport) -> String {
        let status = report.hasErrors ? "error" : "ok"
        var lines = ["status=\(status)"]
        for item in report.items {
            lines.append("\(item.level.rawValue)\t\(item.path)\t\(item.message)")
        }
        return lines.joined(separator: "\n")
    }

    public static func fileAdmin(_ report: FileAdminReport) -> String {
        var lines = [
            "dryRun=\(report.dryRun)",
            "candidateCount=\(report.candidateCount)",
            "reclaimableBytes=\(report.reclaimedBytes)"
        ]
        for action in report.actions {
            lines.append("\(action.kind.rawValue)\t\(action.applied ? "applied" : "pending")\t\(action.sizeBytes)\t\(action.reason)\t\(action.path)")
        }
        return lines.joined(separator: "\n")
    }

    public static func performanceSummary(_ report: PerformanceSummaryReport) -> String {
        var lines = [
            "source=\(report.source)",
            "sampleCount=\(report.sampleCount)",
            "thresholds=stageSwitchP95:\(report.thresholds.stageSwitchP95Ms)ms desktopSwitchP95:\(report.thresholds.desktopSwitchP95Ms)ms altTabP90:\(report.thresholds.altTabActivationP90Ms)ms"
        ]
        guard !report.rows.isEmpty else {
            lines.append("No interaction events found.")
            return lines.joined(separator: "\n")
        }
        lines.append("COUNT\tTYPE\tFIRST\tLAST")
        let formatter = ISO8601DateFormatter()
        for row in report.rows {
            lines.append([
                String(row.count),
                row.eventType,
                row.firstSeen.map { formatter.string(from: $0) } ?? "-",
                row.lastSeen.map { formatter.string(from: $0) } ?? "-"
            ].joined(separator: "\t"))
            if let wait = row.maxWaitMs, let execution = row.maxExecutionMs {
                lines.append(String(format: tr("  Attente maximale %.3f ms · Traitement maximal %.3f ms",
                                               "  Maximum wait %.3f ms · Maximum processing %.3f ms"), wait, execution))
            }
        }
        return lines.joined(separator: "\n")
    }

    public static func performanceRecent(_ events: [PerformanceRecentEvent]) -> String {
        guard !events.isEmpty else { return "No interaction events found." }
        let formatter = ISO8601DateFormatter()
        var lines = ["TIME\tTYPE\tSCOPE\tSUBJECT"]
        for event in events {
            lines.append([
                formatter.string(from: event.timestamp),
                event.type,
                event.scope ?? "-",
                event.subject ?? "-"
            ].joined(separator: "\t"))
        }
        return lines.joined(separator: "\n")
    }

    public static func performanceThresholds(_ thresholds: PerformanceThresholds) -> String {
        [
            "stageSwitchP95Ms=\(thresholds.stageSwitchP95Ms)",
            "desktopSwitchP95Ms=\(thresholds.desktopSwitchP95Ms)",
            "altTabActivationP90Ms=\(thresholds.altTabActivationP90Ms)",
            "note=\(thresholds.note)"
        ].joined(separator: "\n")
    }

    public static func restoreStatus(_ status: RestoreSafetyStatus) -> String {
        let formatter = ISO8601DateFormatter()
        return [
            "path=\(status.path)",
            "exists=\(status.exists)",
            "generatedAt=\(status.generatedAt.map { formatter.string(from: $0) } ?? "-")",
            "windowCount=\(status.windowCount)",
            "sizeBytes=\(status.sizeBytes)"
        ].joined(separator: "\n")
    }

    public static func restoreApply(_ result: RestoreSafetyApplyResult) -> String {
        var lines = [
            tr("Sauvegarde", "Snapshot") + " · " + result.path,
            tr("Tentatives", "Attempts") + " · \(result.attempted)",
            tr("Restaurées", "Restored") + " · \(result.applied)"
        ]
        if result.failed > 0 { lines.append(tr("Échecs", "Failed") + " · \(result.failed)") }
        let mismatches = result.identityMismatches ?? 0
        if result.missing > mismatches {
            lines.append(tr("Introuvables", "Missing") + " · \(result.missing - mismatches)")
        }
        if mismatches > 0 {
            lines.append(tr("Ignorées car le propriétaire a changé ou l’identité est incertaine",
                            "Skipped because the owner changed or the identity is uncertain") + " · \(mismatches)")
        }
        return lines.joined(separator: "\n")
    }

    public static func rules(_ rules: [WindowRule]) -> String {
        guard !rules.isEmpty else { return "No rules configured." }
        var lines = ["ID\tENABLED\tPRIORITY\tMATCH\tACTION"]
        for rule in rules {
            lines.append([
                rule.id,
                String(rule.enabled),
                String(rule.priority),
                rule.match.summary,
                rule.action.summary
            ].joined(separator: "\t"))
        }
        return lines.joined(separator: "\n")
    }

    public static func ruleExplanation(_ explanation: RuleExplanation) -> String {
        func actionLabel(_ action: String) -> String {
            switch action {
            case "manage": tr("Gestion", "Management")
            case "exclude": tr("Exclusion", "Exclusion")
            case "assign_desktop": tr("Bureau", "Desktop")
            case "assign_display": tr("Écran", "Display")
            case "assign_stage": tr("Stage", "Stage")
            case "follow": tr("Suivi", "Follow")
            case "floating": tr("Fenêtre flottante", "Floating window")
            case "layout": tr("Disposition", "Layout")
            case "gap_override": tr("Espacement", "Spacing")
            case "scratchpad": tr("Bloc-notes", "Scratchpad")
            case "emit_event": tr("Émission d’événement", "Event")
            case "remember_frame": tr("Mémorisation de la position", "Remember position")
            default: tr("Autre action", "Other action")
            }
        }
        let none = tr("aucune", "none")
        var lines = [tr("Règle retenue", "Selected rule") + " · " + (explanation.matchedRuleID ?? none)]
        for evaluation in explanation.evaluations {
            let state: String
            if !evaluation.matched {
                state = tr("Critères non remplis", "Did not match")
            } else if evaluation.ruleId == explanation.matchedRuleID {
                state = tr("Retenue", "Selected")
            } else {
                state = tr("Écartée par priorité", "Lower priority")
            }
            lines.append(([evaluation.ruleId, state] + evaluation.actionsApplied.map(actionLabel)).joined(separator: " · "))
        }
        for id in explanation.notEvaluated ?? [] {
            lines.append(id + " · " + tr("Non examinée après arrêt", "Not evaluated after stop"))
        }
        return lines.joined(separator: "\n")
    }

    public static func applyPlan(_ plan: ApplyPlan) -> String {
        guard !plan.commands.isEmpty else { return "No layout commands." }
        var lines = ["WID\tAPP\tTITLE\tFRAME"]
        for command in plan.commands {
            let frame = command.frame
            lines.append("\(command.window.id.rawValue)\t\(command.window.appName)\t\(command.window.title)\t\(Int(frame.x)),\(Int(frame.y)) \(Int(frame.width))x\(Int(frame.height))")
        }
        return lines.joined(separator: "\n")
    }

    public static func applyResult(_ result: ApplyResult) -> String {
        var lines = ["attempted=\(result.attempted) applied=\(result.applied) clamped=\(result.clamped) failed=\(result.failed)"]
        for item in result.items where item.status != .applied {
            let actual = item.actual.map { "\(Int($0.x)),\(Int($0.y)) \(Int($0.width))x\(Int($0.height))" } ?? "-"
            let requested = "\(Int(item.requested.x)),\(Int(item.requested.y)) \(Int(item.requested.width))x\(Int(item.requested.height))"
            lines.append("wid=\(item.windowID.rawValue) status=\(item.status.rawValue) requested=\(requested) actual=\(actual)")
        }
        return lines.joined(separator: "\n")
    }

    private static func displayContainingFocusedWindow(in snapshot: DaemonSnapshot) -> DisplaySnapshot? {
        guard let focusedWindowID = snapshot.focusedWindowID,
              let entry = snapshot.windows.first(where: { $0.window.id == focusedWindowID })
        else { return nil }
        if let displayID = entry.scope?.displayID {
            return snapshot.displays.first { $0.id == displayID }
        }
        return snapshot.displays.first { $0.frame.cgRect.contains(entry.window.frame.center) }
    }
}

private extension RuleMatch {
    var summary: String {
        [
            app.map { "app=\($0)" },
            appRegex.map { "app_regex=\($0)" },
            title.map { "title=\($0)" },
            titleRegex.map { "title_regex=\($0)" },
            commandRegex.map { "command_regex=\($0)" },
            role.map { "role=\($0)" },
            subrole.map { "subrole=\($0)" },
            display.map { "display=\($0)" },
            desktop.map { "desktop=\($0)" },
            stage.map { "stage=\($0)" },
            isFloating.map { "is_floating=\($0)" }
        ].compactMap(\.self).joined(separator: ",")
    }
}

private extension RuleAction {
    var summary: String {
        [
            manage.map { "manage=\($0)" },
            exclude.map { "exclude=\($0)" },
            assignDesktop.map { "assign_desktop=\($0)" },
            assignDisplay.map { "assign_display=\($0)" },
            assignStage.map { "assign_stage=\($0)" },
            follow.map { "follow=\($0)" },
            floating.map { "floating=\($0)" },
            layout.map { "layout=\($0)" },
            gapOverride.map { "gap_override=\($0)" },
            scratchpad.map { "scratchpad=\($0)" },
            emitEvent.map { "emit_event=\($0)" }
        ].compactMap(\.self).joined(separator: ",")
    }
}
