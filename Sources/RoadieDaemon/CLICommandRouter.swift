import Foundation
import CoreGraphics
import Darwin
import RoadieAX
import RoadieCore

/// Résultat d'une commande CLI : sorties en tampon et code de retour (pas d'`exit`).
/// Même forme que la réponse du socket daemon (contrat `cli-daemon-socket.md`).
public struct CLIResponse: Codable, Equatable, Sendable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String

    public init(exitCode: Int32, stdout: String = "", stderr: String = "") {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

/// Statut d'une commande d'action (REL-042) : le code de sortie CLI en découle.
public enum CommandOutcome: String, Codable, Equatable, Sendable {
    case changed
    case noOp
    case failed
}

/// Résultat d'une commande d'action portant son statut (REL-042). Le code de sortie CLI se lit sur
/// `outcome`, jamais sur `message`, qui peut contenir une valeur utilisateur. `outcome` nil (aucun
/// résultat du code livré n'en laisse) : code 0.
protocol CommandResult {
    var message: String { get }
    var changed: Bool { get }
    var outcome: CommandOutcome? { get }
    init(message: String, changed: Bool, outcome: CommandOutcome?)
}

extension CommandResult {
    /// Échec : rien n'a changé, code de sortie 1.
    static func failure(_ message: String) -> Self {
        Self(message: message, changed: false, outcome: .failed)
    }

    /// Action sans objet : rien à faire, code de sortie 0.
    static func noChange(_ message: String) -> Self {
        Self(message: message, changed: false, outcome: .noOp)
    }

    /// Résultat partiel (REL-021) : une écriture reste alors que la commande a échoué et que son
    /// retour arrière aussi. `changed` vrai, code de sortie 1.
    static func partial(_ message: String) -> Self {
        Self(message: message, changed: true, outcome: .failed)
    }

    /// Changement si `changed`, sinon échec : commandes dont toutes les écritures AX ont échoué.
    static func changedOrFailed(_ message: String, changed: Bool) -> Self {
        Self(message: message, changed: changed, outcome: changed ? .changed : .failed)
    }

    /// Changement si `changed`, sinon action sans objet.
    static func changedOrNoOp(_ message: String, changed: Bool) -> Self {
        Self(message: message, changed: changed, outcome: changed ? .changed : .noOp)
    }

    /// Échec de persistance (REL-021). Un retour arrière lui-même en échec (`PartialCommitError`)
    /// est signalé comme résultat partiel. « failed » reste dans le message pour les journaux.
    static func persistenceFailure(_ command: String, _ error: Error) -> Self {
        let message = JSONPersistence.commandFailureMessage(command, error)
        return error is PartialCommitError ? .partial(message) : .failure(message)
    }
}

/// Arrêt anticipé d'une commande depuis un helper profond (remplace `exit()`).
struct CLIExit: Error {
    let code: Int32
}

/// Entrée de la table des commandes : source unique de l'aide.
struct CLICommandSpec {
    let usage: String
    var implemented = true

    /// Noms de commande couverts par la ligne (`move|warp|resize ...` -> 3 noms).
    var names: [String] {
        usage.split(separator: " ").first.map { $0.split(separator: "|").map(String.init) } ?? []
    }
}

/// Dispatch des commandes `roadie`. Exécuté en local par le binaire `roadie`
/// ou par le daemon via `CommandSocketServer`. N'appelle jamais `exit` ni `print`.
@MainActor
public final class CLICommandRouter {
    private let makeService: (_ readOnly: Bool) -> SnapshotService
    private let streamSink: ((String) -> Void)?
    /// Service de configuration du processus : `config reload` doit agir sur celui que lisent
    /// les composants (REL-014), donc l'instance partagée par défaut.
    private let configReload: ConfigReloadService
    private let railRuntimeStore: RailRuntimeStateStore
    private let oneShotRules: OneShotWindowRulesStore
    private let workflowInstallationFolder: URL
    private let launcherHistoryPath: String?
    private var cachedService: SnapshotService?
    private var stdoutBuffer = ""
    private var stderrBuffer = ""
    /// Commande en cours, pour limiter l'aide d'une erreur d'usage à cette commande.
    private var currentCommand: String?

    /// Commande en cours de lecture seule (`isReadOnly`).
    private var currentIsReadOnly = false

    /// `makeService(readOnly)` : `readOnly` vaut `true` pour une commande de lecture (`isReadOnly`).
    /// `streamSink` : sortie directe des commandes en flux continu (`events subscribe`),
    /// fourni seulement en exécution locale.
    public init(
        makeService: @escaping (_ readOnly: Bool) -> SnapshotService = CLICommandRouter.defaultService,
        streamSink: ((String) -> Void)? = nil,
        configReload: ConfigReloadService = .shared,
        railRuntimeStore: RailRuntimeStateStore = RailRuntimeStateStore(),
        oneShotRules: OneShotWindowRulesStore = .shared,
        workflowInstallationFolder: URL? = nil,
        launcherHistoryPath: String? = nil
    ) {
        self.makeService = makeService
        self.streamSink = streamSink
        self.configReload = configReload
        self.railRuntimeStore = railRuntimeStore
        self.oneShotRules = oneShotRules
        self.workflowInstallationFolder = workflowInstallationFolder ?? AlfredWorkflowIndex.roadieFolder
        self.launcherHistoryPath = launcherHistoryPath
    }

    /// SnapshotService en lecture seule destiné aux commandes exécutées hors `@MainActor` (`roadie agent …`, Spec 173).
    func backgroundSnapshotService() -> SnapshotService {
        makeService(true)
    }

    /// Service par défaut. Une lecture n'écrit pas l'état et ne fait pas suivre le focus par la
    /// stage (FR-009) : `UserInputActivity` sans moniteur refuse ce suivi.
    nonisolated public static func defaultService(readOnly: Bool) -> SnapshotService {
        let config = ConfigReloadService.shared.currentConfig()
        guard readOnly else { return SnapshotService(config: config) }
        return SnapshotService(config: config, persistStateChanges: false, userInput: UserInputActivity())
    }

    /// Commandes de lecture : leur snapshot n'écrit rien et ne change pas la stage active (T211).
    // O(1).
    nonisolated public static func isReadOnly(_ args: [String]) -> Bool {
        let verb = args.dropFirst().first ?? ""
        switch args.first {
        case "windows", "tree", "query", "metrics", "doctor":
            return true
        case "display", "desktop":
            return verb == "list" || verb == "current"
        case "state":
            return verb == "dump" || verb == "audit"
        case "layout":
            return verb == "plan"
        case "focus":
            return verb == "status"
        case "stage", "bookmark", "targets", "scratchpad":
            return verb == "list"
        case "project":
            return verb == "list" || verb == "info"
        case "daemon":
            return verb == "health"
        case "timer":
            return verb == "status"
        case "clipboard":
            return verb == "list" || verb == "search"
        case "snippet":
            return verb == "list" || (verb == "expand" && !args.contains("--copy"))
        default:
            return false
        }
    }

    /// Service créé à la demande, une fois par commande (config à jour, pas de scan inutile).
    private var service: SnapshotService {
        if let cachedService { return cachedService }
        let created = makeService(currentIsReadOnly)
        cachedService = created
        return created
    }

    public func run(_ args: [String]) -> CLIResponse {
        stdoutBuffer = ""
        stderrBuffer = ""
        cachedService = nil
        currentCommand = args.first
        currentIsReadOnly = Self.isReadOnly(args)
        let code: Int32
        do {
            if let help = helpRequest(args) {
                code = help
            } else {
                code = try dispatch(args)
            }
        } catch let early as CLIExit {
            code = early.code
        } catch {
            err("roadie: \(error)")
            code = 1
        }
        cachedService = nil
        return CLIResponse(exitCode: code, stdout: stdoutBuffer, stderr: stderrBuffer)
    }

    private func out(_ text: String) {
        stdoutBuffer += text + "\n"
    }

    private func err(_ text: String) {
        stderrBuffer += text + "\n"
    }

    /// Vide le tampon stdout vers `streamSink` (commandes en flux continu).
    private func flushStream() {
        streamSink?(stdoutBuffer)
        stdoutBuffer = ""
    }

    static let launchdLabel = "com.roadie.roadied"

    /// Table des commandes : source unique de l'aide (`help`, `help COMMANDE`, erreurs d'usage).
    static let commandTable: [CLICommandSpec] = [
        CLICommandSpec(usage: "help [COMMAND]"),
        CLICommandSpec(usage: "--version"),
        CLICommandSpec(usage: "completion zsh"),
        CLICommandSpec(usage: "update check"),
        CLICommandSpec(usage: "windows list [--json]"),
        CLICommandSpec(usage: "display list|current [--json]"),
        CLICommandSpec(usage: "display focus N|left|right|up|down"),
        CLICommandSpec(usage: "display swap [N|left|right|up|down]"),
        CLICommandSpec(usage: "state dump|audit|heal [--json]"),
        CLICommandSpec(usage: "tree dump [--json]"),
        CLICommandSpec(usage: "layout plan [--json]"),
        CLICommandSpec(usage: "layout apply [--yes] [--json]"),
        CLICommandSpec(usage: "layout split horizontal|vertical"),
        CLICommandSpec(usage: "layout toggle-split [left|right|up|down]"),
        CLICommandSpec(usage: "layout join-with|insert left|right|up|down"),
        CLICommandSpec(usage: "layout flatten|zoom-parent"),
        CLICommandSpec(usage: "layout rotate 90|180|270"),
        CLICommandSpec(usage: "layout mirror x|y"),
        CLICommandSpec(usage: "layout width next|prev|nudge [DELTA]|ratio RATIO [--all]"),
        CLICommandSpec(usage: "config show|validate|reload|init [--preset standard|vim|minimal|none] [--force] [--json] [--config PATH]"),
        CLICommandSpec(usage: "shortcuts list|presets|apply-preset PRESET|add KEYS COMMAND|remove KEYS|check [--replace] [--dry-run] [--json] [--config PATH]"),
        CLICommandSpec(usage: "rules validate|list|explain|add-once|list-once|clear-once [--json] [--config PATH]"),
        CLICommandSpec(usage: "group create|add|remove|focus|dissolve|list ..."),
        CLICommandSpec(usage: "query state|windows|displays|desktops|stages|groups|rules|health|events|event_catalog|performance|restore|targets|components"),
        CLICommandSpec(usage: "targets list|pick|inspect|activate|show|interactive|search|screen|actions|hide ..."),
        CLICommandSpec(usage: "overview show|toggle|hide|status [--json]"),
        CLICommandSpec(usage: "project save [NAME] [--url URL]... [--app BUNDLE_OR_PATH]... [--note TEXT] | open NAME | info NAME [--json] | list [--json] | delete NAME"),
        CLICommandSpec(usage: "scratchpad assign|toggle|show|hide|release|list [NAME] [--window ID] [--json]"),
        CLICommandSpec(usage: "undo"),
        CLICommandSpec(usage: "launcher history [--clear] [--json]"),
        CLICommandSpec(usage: "launcher reset"),
        CLICommandSpec(usage: "workflow list [--json] [--hotkeys] | check FOLDER [--json] | install FILE.alfredworkflow [--replace] | remove ID"),
        CLICommandSpec(usage: "workflow run ID OBJECT [ARGUMENT] [--var NAME=VALUE] | trigger ID TRIGGER [ARGUMENT] [--var NAME=VALUE] | tasks update"),
        CLICommandSpec(usage: "workflow alfred search TEXT | trigger WORKFLOW NAME [ARGUMENT] | set WORKFLOW KEY VALUE | remove WORKFLOW KEY | reload WORKFLOW | reveal WORKFLOW"),
        CLICommandSpec(usage: "launch --open-items [--tabs]"),
        CLICommandSpec(usage: "launch PATH [--stage NAME | --here [--mouse] | --new-stage] [--position left|right|full|float] [--preview-only]"),
        CLICommandSpec(usage: "switcher show [--profile ID] | cycle [--profile ID] [--hold cmd] [--backwards] | next | previous | accept | cancel [--json]"),
        CLICommandSpec(usage: "timer start DURATION [LABEL] | pomodoro [DURATION] [LABEL] | status | cancel [ID]"),
        CLICommandSpec(usage: "clipboard list [N] [--json] | search QUERY [--json] | copy ID | pin ID | delete ID | clear [--all]"),
        CLICommandSpec(usage: "snippet list [--json] | expand KEYWORD [--copy] [--json]"),
        CLICommandSpec(usage: "grid show|interactive|click|double-click|right-click|move|scroll-up|scroll-down|drag [--scope display|focused_window] ..."),
        CLICommandSpec(usage: "record start NAME [--duration S] [--stop-file PATH]"),
        CLICommandSpec(usage: "record replay|list|inspect|delete ..."),
        CLICommandSpec(usage: "rail status|pin|unpin|toggle"),
        CLICommandSpec(usage: "rail labels show|hide|status"),
        CLICommandSpec(usage: "doctor"),
        CLICommandSpec(usage: "self-test"),
        CLICommandSpec(usage: "events tail [N] [--redacted]"),
        CLICommandSpec(usage: "events subscribe [--from-now] [--initial-state] [--type TYPE] [--scope SCOPE]"),
        CLICommandSpec(usage: "performance summary|recent|thresholds [--json] [--limit N]"),
        CLICommandSpec(usage: "restore snapshot|status|apply|unhide-all [--yes] [--json]"),
        CLICommandSpec(usage: "cleanup [--dry-run|--apply] [--json]"),
        CLICommandSpec(usage: "metrics [--json]"),
        CLICommandSpec(usage: "permissions [--prompt]"),
        CLICommandSpec(usage: "focus status"),
        CLICommandSpec(usage: "focus back-and-forth|left|right|up|down"),
        CLICommandSpec(usage: "bookmark set|focus|jump|clear|list NAME"),
        CLICommandSpec(usage: "move|warp|resize left|right|up|down"),
        CLICommandSpec(usage: "tab next|prev|stack left|right|up|down|unstack [left|right|up|down]|move left|right"),
        CLICommandSpec(usage: "mode bsp|spatialBsp|masterStack|tabbed|scrolling|float"),
        CLICommandSpec(usage: "toggle maximize|fullscreen|native-fullscreen"),
        CLICommandSpec(usage: "toggle floating"),
        CLICommandSpec(usage: "window display N|UUID|NAME [--window ID] [--follow|--no-follow]"),
        CLICommandSpec(usage: "window resize [--window ID] --size WxH"),
        CLICommandSpec(usage: "window desktop N [--follow]"),
        CLICommandSpec(usage: "window swap left|right|up|down"),
        CLICommandSpec(usage: "window bookmark set|focus|jump|clear|list NAME"),
        CLICommandSpec(usage: "window reset"),
        CLICommandSpec(usage: "window explain [WINDOW_ID]"),
        CLICommandSpec(usage: "window close [WINDOW_ID]"),
        CLICommandSpec(usage: "window gather-app"),
        CLICommandSpec(usage: "desktop list|current"),
        CLICommandSpec(usage: "desktop focus N|prev|next|last|back|back-and-forth"),
        CLICommandSpec(usage: "desktop next|prev|last|back|back-and-forth"),
        CLICommandSpec(usage: "desktop summon N"),
        CLICommandSpec(usage: "desktop label N NAME"),
        CLICommandSpec(usage: "desktop move N POSITION"),
        CLICommandSpec(usage: "stage list"),
        CLICommandSpec(usage: "stage create|delete N"),
        CLICommandSpec(usage: "stage prune-empty"),
        CLICommandSpec(usage: "stage rename N NAME"),
        CLICommandSpec(usage: "stage reorder N POSITION"),
        CLICommandSpec(usage: "stage switch|assign N [--window ID] [--display N|UUID|NAME] [--stage-position N] [--follow|--no-follow]"),
        CLICommandSpec(usage: "stage switch-position|assign-position N [--window ID] [--display N|UUID|NAME] [--follow|--no-follow]"),
        CLICommandSpec(usage: "stage switch-visible prev|next"),
        CLICommandSpec(usage: "stage assign-empty"),
        CLICommandSpec(usage: "stage summon WINDOW_ID"),
        CLICommandSpec(usage: "stage move-to-display N|left|right|up|down [--follow|--no-follow]"),
        CLICommandSpec(usage: "stage mode bsp|spatialBsp|masterStack|tabbed|scrolling|float"),
        CLICommandSpec(usage: "stage prev|next"),
        CLICommandSpec(usage: "balance"),
        CLICommandSpec(usage: "daemon health|heal [--json]"),
        CLICommandSpec(usage: "daemon restart"),
        CLICommandSpec(usage: "agent find QUERY [--window ID] [--source ax|ocr|all] [--limit N] [--json]"),
        CLICommandSpec(usage: "agent read [--window ID] [--source ax|ocr|all] [--rect X,Y,W,H] [--around TEXT [--occurrence N] [--pad PX|--pad-x PX --pad-y PX|--box WxH]] [--json]"),
        CLICommandSpec(usage: "agent capture [--window ID] [--out PATH] [--rect X,Y,W,H] [--around TEXT [--occurrence N|union|all] [--pad PX|--pad-x PX --pad-y PX|--box WxH]] [--source ax|ocr|all] [--json]"),
        CLICommandSpec(usage: "agent wait --text QUERY [--window ID] [--source ax|ocr|all] [--timeout S] [--interval S] [--absent] [--json]"),
    ]

    /// Texte d'aide, complet ou limité à une commande. `nil` si la commande est inconnue.
    // O(n), n = lignes de la table (< 100).
    static func usage(for command: String?) -> String? {
        let specs = command.map { name in commandTable.filter { $0.names.contains(name) } } ?? commandTable
        guard !specs.isEmpty else { return nil }
        let lines = specs.map { "  roadie \($0.usage)" + ($0.implemented ? "" : "  (not implemented)") }
        return (["usage:"] + lines).joined(separator: "\n")
    }

    static func usage() -> String {
        usage(for: nil) ?? ""
    }

    /// `help`, `-h`, `--help` (seuls ou après une commande) : aide sur stdout, code 0.
    private func helpRequest(_ args: [String]) -> Int32? {
        let isHelpVerb = ["help", "-h", "--help"].contains(args.first ?? "")
        guard isHelpVerb || args.contains("--help") || args.contains("-h") else { return nil }
        let command = isHelpVerb ? args.dropFirst().first : args.first
        guard let text = Self.usage(for: command) else {
            err("roadie: unknown command \(command ?? "")")
            err(Self.usage())
            return 64
        }
        out(text)
        if command == "windows" || command == "query" {
            out(tr("windows list lit les fenêtres depuis le terminal. query windows interroge le service actif et ses espaces.",
                   "windows list reads windows locally. query windows uses the running service and its workspaces."))
        }
        return 0
    }

    /// Erreur d'usage : aide de la commande sur stderr, code 64.
    private func usageError() -> Int32 {
        err(Self.usage(for: currentCommand) ?? Self.usage())
        return 64
    }

    /// Fin d'une commande d'action : message sur stdout, code 0 si changement ou action
    /// sans objet, 1 si la commande a échoué (FR-039).
    /// `RailRuntimeStateStore` rend nil si l'état n'a pas été écrit (REL-021) : code 1, pas de succès perdu.
    private func railNotPersisted() -> Int32 {
        err("roadie: rail state not persisted (rail.json unreadable or not writable); see roadied stderr")
        return 1
    }

    /// Fin d'une commande dont le résultat porte son statut (REL-042) : code calculé sur ce statut.
    private func finish(_ result: some CommandResult) -> Int32 {
        out(result.message)
        return Self.actionExitCode(outcome: result.outcome)
    }

    /// Statut explicite (REL-042) : 1 pour un échec, 0 sinon, sans lire le message, qui peut
    /// contenir une valeur utilisateur (stage nommée « failed »). O(1).
    nonisolated static func actionExitCode(outcome: CommandOutcome?) -> Int32 {
        outcome == .failed ? 1 : 0
    }

    /// Identifiant de fenêtre d'un argument : entier positif. `WindowID(rawValue: 0)` arrête le
    /// processus (précondition), donc zéro est refusé ici (REL-001). O(1).
    nonisolated static func windowID(_ raw: String) -> WindowID? {
        guard let value = UInt32(raw), value > 0 else { return nil }
        return WindowID(rawValue: value)
    }

    /// Commandes que le binaire `roadie` envoie au daemon (liste explicite, contrat
    /// `cli-daemon-socket.md`) : actions finies sans boucle AppKit ni flux continu.
    /// Tout le reste s'exécute toujours dans le processus `roadie`.
    // O(1).
    nonisolated public static func isDaemonRouted(_ args: [String]) -> Bool {
        guard let command = args.first, !args.contains("--help"), !args.contains("-h") else { return false }
        switch command {
        // `bookmark` : `set` lit la fenêtre active, donc l'Accessibilité du daemon. En local, un
        // raccourci Karabiner ne voyait aucune fenêtre (« no active tiled window »).
        case "focus", "move", "warp", "wrap", "resize", "tab", "balance", "stage", "desktop", "display", "window", "layout", "rules", "query", "bookmark", "timer", "scratchpad", "clipboard", "snippet", "agent":
            return true
        // `floating` lit la fenêtre active : il faut l'Accessibilité du daemon (SPEC-047).
        case "toggle":
            return ["maximize", "floating"].contains(args.dropFirst().first ?? "")
        case "restore":
            return args.dropFirst().first == "unhide-all"
        case "state":
            return ["dump", "audit"].contains(args.dropFirst().first ?? "")
        // Le diagnostic utilise les permissions du daemon, pas celles du terminal appelant.
        case "daemon":
            return args.dropFirst().first == "health"
        case "onboarding":
            return true
        // `config reload` : l'instance partagée à recharger est celle du daemon (REL-014).
        case "config":
            return args.dropFirst().first == "reload"
        // `shortcuts` : appliquer/ajouter/retirer recharge directement `RoadieCommandHotkeys` dans le daemon (Spec 166).
        case "shortcuts":
            return !args.contains("--config") && ["apply-preset", "add", "remove"].contains(args.dropFirst().first ?? "")
        default:
            return false
        }
    }

    /// Commandes daemon longues ou de vision qui s'exécutent sur une file concurrente hors `@MainActor`
    /// afin de ne jamais bloquer la boucle WM 120 Hz (Spec 173).
    nonisolated public static func isBackgroundDaemonCommand(_ args: [String]) -> Bool {
        guard let command = args.first, !args.contains("--help"), !args.contains("-h") else { return false }
        return command == "agent"
    }

    /// Commandes de lecture pure (`roadie query ...`) exécutables hors `@MainActor` sur le snapshot
    /// déjà publié en mémoire (Palier 3, Spec 177 : 0 ms de blocage `@MainActor`).
    nonisolated public static func isReadOnlyBackgroundQuery(_ args: [String]) -> Bool {
        guard args.first == "query",
              !args.contains("--help"), !args.contains("-h"),
              let name = args.dropFirst().first, !name.hasPrefix("-")
        else { return false }
        return ["state", "windows", "displays", "desktops", "stages", "groups", "rules",
                "events", "event_catalog", "performance", "restore", "components"].contains(name)
    }

    private func dispatch(_ args: [String]) throws -> Int32 {
        switch args.first {
        case "onboarding":
            let perms = service.snapshot(followFocus: false).permissions
            let path = RoadieConfigLoader.defaultConfigPath()
            let checklist = OnboardingChecklist.evaluate(
                permissions: perms,
                config: service.effectiveConfig,
                configFileExists: FileManager.default.fileExists(atPath: path)
            )
            if args.contains("--json") {
                try printCodableJSON(checklist)
            } else {
                out(checklist.ready ? tr("Roadie est prêt.", "Roadie is ready.") : tr("Roadie nécessite encore quelques étapes :", "Roadie still needs a few steps:"))
                for step in checklist.steps {
                    out("[\(step.done ? "OK" : "  ")] \(step.title)")
                    if !step.done { out("     -> \(step.actionHint)") }
                }
                out("")
                for tip in checklist.quickActions {
                    out("• \(tip)")
                }
            }
            return 0
        case "profile":
            guard let verb = args.dropFirst().first else { return usageError() }
            let profileService = DisplayProfileService()
            switch verb {
            case "list":
                let list = profileService.list()
                if args.contains("--json") {
                    try printCodableJSON(list)
                } else if list.isEmpty {
                    out(tr("Aucun profil d'écran enregistré.", "No display profiles saved."))
                } else {
                    for p in list {
                        out("\(p.name)\tdisplays=\(p.signature.displayCount) (\(p.signature.description))\tstrategy=\(p.defaultStrategy.rawValue)")
                    }
                }
                return 0
            case "save":
                guard let name = args.dropFirst(2).first(where: { !$0.hasPrefix("--") }) else {
                    err("roadie: profile save requires a name")
                    return 64
                }
                let projectName = value(after: "--project", in: Array(args.dropFirst(2)))
                let snap = service.snapshot(followFocus: false)
                do {
                    let saved = try profileService.saveCurrent(
                        name: name,
                        displays: snap.displays,
                        tiling: service.effectiveConfig.tiling,
                        projectName: projectName
                    )
                    if args.contains("--json") {
                        try printCodableJSON(saved)
                    } else {
                        out("saved profile \(saved.name) signature=\(saved.signature.description) strategy=\(saved.defaultStrategy.rawValue)")
                    }
                    return 0
                } catch {
                    err("roadie: profile save failed: \(error.localizedDescription)")
                    return 1
                }
            case "delete", "remove":
                guard let name = args.dropFirst(2).first(where: { !$0.hasPrefix("--") }) else {
                    err("roadie: profile delete requires a name")
                    return 64
                }
                let removed = (try? profileService.delete(name: name)) ?? false
                out(removed ? "deleted profile \(name)" : "profile not found: \(name)")
                return removed ? 0 : 1
            case "match":
                let snap = service.snapshot(followFocus: false)
                if let matched = profileService.match(displays: snap.displays) {
                    if args.contains("--json") {
                        try printCodableJSON(matched)
                    } else {
                        out("matched \(matched.name) strategy=\(matched.defaultStrategy.rawValue)")
                    }
                    return 0
                }
                out("no matching profile")
                return 0
            default:
                return usageError()
            }
        case "tab":
            guard let verb = args.dropFirst().first else {
                return usageError()
            }
            let commands = WindowCommandService(service: service)
            switch verb {
            case "next":
                return finish(commands.tabCycle(delta: 1))
            case "prev", "previous":
                return finish(commands.tabCycle(delta: -1))
            case "stack":
                guard let rawDir = args.dropFirst(2).first, let dir = Direction(rawValue: rawDir) else {
                    err("roadie: tab stack requires left|right|up|down")
                    return 64
                }
                return finish(commands.tabStack(dir))
            case "unstack", "detach":
                if let rawDir = args.dropFirst(2).first {
                    guard let dir = Direction(rawValue: rawDir) else {
                        err("roadie: tab unstack accepts optional left|right|up|down")
                        return 64
                    }
                    return finish(commands.tabUnstack(dir))
                }
                return finish(commands.tabUnstack(nil))
            case "move":
                guard let rawDir = args.dropFirst(2).first else {
                    err("roadie: tab move requires left|right")
                    return 64
                }
                switch rawDir {
                case "left", "prev":
                    return finish(commands.tabMove(delta: -1))
                case "right", "next":
                    return finish(commands.tabMove(delta: 1))
                default:
                    err("roadie: tab move requires left|right")
                    return 64
                }
            default:
                return usageError()
            }
        case "windows":
            guard args.dropFirst().first == "list" else {
                return usageError()
            }
            let snapshot = service.snapshot()
            if args.contains("--json") {
                try printJSON(snapshot.windows, label: "windows")
            } else {
                out(TextFormatter.windows(snapshot.windows))
            }
        case "display":
            let verb = args.dropFirst().first
            guard verb == "list" || verb == "current" || verb == "focus" || verb == "swap" else {
                return usageError()
            }
            if verb == "focus" {
                guard let target = args.dropFirst(2).first else {
                    err("roadie: display focus requires N|left|right|up|down")
                    return 64
                }
                let commandService = DisplayCommandService(service: service)
                let result: StageCommandResult
                if let index = Int(target), index > 0 {
                    result = commandService.focus(index: index)
                } else if let direction = Direction(rawValue: target) {
                    result = commandService.focus(direction)
                } else {
                    err("roadie: display focus requires N|left|right|up|down")
                    return 64
                }
                return finish(result)
            }
            if verb == "swap" {
                let commandService = DisplayCommandService(service: service)
                let result: StageCommandResult
                if let target = args.dropFirst(2).first {
                    if let index = Int(target), index > 0 {
                        result = commandService.swap(index: index)
                    } else if let direction = Direction(rawValue: target) {
                        result = commandService.swap(direction)
                    } else {
                        err("roadie: display swap requires [N|left|right|up|down]")
                        return 64
                    }
                } else {
                    result = commandService.swapDefault()
                }
                return finish(result)
            }
            let snapshot = service.snapshot()
            if args.contains("--json"), verb == "current" {
                guard let display = TextFormatter.currentDisplaySnapshot(snapshot, state: service.effectiveStageStore.state()) else {
                    err("roadie: no displays found")
                    return 1
                }
                try printJSON(display, label: "display")
            } else if args.contains("--json") {
                try printJSON(snapshot.displays, label: "displays")
            } else if verb == "current" {
                out(TextFormatter.currentDisplay(snapshot, state: service.effectiveStageStore.state()))
            } else {
                out(TextFormatter.displays(snapshot.displays, state: service.effectiveStageStore.state()))
            }
        case "state":
            let verb = args.dropFirst().first
            guard verb == "dump" || verb == "audit" || verb == "heal" else {
                return usageError()
            }
            if verb == "dump" {
                try printJSON(service.snapshot())
            } else if verb == "audit" {
                let report = StateAuditService(service: service).run()
                if args.contains("--json") {
                    try printJSON(report, label: "state audit")
                } else {
                    out(TextFormatter.stateAudit(report))
                }
                return report.failed ? 1 : 0
            } else {
                let report = StateAuditService(service: service).heal()
                if args.contains("--json") {
                    try printJSON(report, label: "state heal")
                } else {
                    out(TextFormatter.stateHeal(report))
                }
                // Réparations non écrites (REL-021) : signalées et code non nul.
                if let persistenceError = report.persistenceError {
                    err("roadie: \(persistenceError)")
                }
                return report.failed ? 1 : 0
            }
        case "layout":
            let verb = args.dropFirst().first
            // Relevé et plan seulement pour `plan` et `apply` : les autres verbes relèvent eux-mêmes ;
            // un relevé de plus doublerait l'énumération AX du raccourci (audit QUAL-101).
            switch verb {
            case "plan":
                let plan = service.applyPlan(from: service.snapshot())
                if args.contains("--json") {
                    try printJSON(plan, label: "layout plan")
                } else {
                    out(TextFormatter.applyPlan(plan))
                }
            case "apply":
                let snapshot = service.snapshot()
                guard args.contains("--yes") else {
                    err("roadie: refusing to move windows without --yes")
                    out(TextFormatter.applyPlan(service.applyPlan(from: snapshot)))
                    return 2
                }
                // Génération ouverte à l'entrée de la commande (A13, T223) : le plan est recalculé
                // dedans, pour que les frames acceptées d'une autre génération ne le filtrent pas.
                let generation = PlacementGeneration.shared.next()
                let result = service.apply(service.applyPlan(from: snapshot, generation: generation), generation: generation)
                if args.contains("--json") {
                    try printJSON(result, label: "apply result")
                } else {
                    out(TextFormatter.applyResult(result))
                }
            case "flatten":
                let result = LayoutCommandService(service: service).flatten()
                return finish(result)
            case "split":
                let result = LayoutCommandService(service: service).split(args.dropFirst(2).first ?? "")
                return finish(result)
            case "toggle-split":
                let rawDirection = args.dropFirst(2).first
                let direction = rawDirection.flatMap(Direction.init(rawValue:))
                if rawDirection != nil && direction == nil {
                    err("roadie: layout toggle-split expects optional left|right|up|down")
                    return 64
                }
                let result = LayoutCommandService(service: service).toggleSplit(direction)
                return finish(result)
            case "insert":
                guard let rawDirection = args.dropFirst(2).first, let direction = Direction(rawValue: rawDirection) else {
                    err("roadie: layout insert requires left|right|up|down")
                    return 64
                }
                let result = LayoutCommandService(service: service).insert(direction)
                return finish(result)
            case "join-with":
                guard let rawDirection = args.dropFirst(2).first, let direction = Direction(rawValue: rawDirection) else {
                    err("roadie: layout join-with requires left|right|up|down")
                    return 64
                }
                let result = LayoutCommandService(service: service).join(with: direction)
                return finish(result)
            case "zoom-parent":
                let result = LayoutCommandService(service: service).zoomParent()
                return finish(result)
            case "rotate":
                guard let raw = args.dropFirst(2).first, let degrees = Int(raw), degrees == 90 || degrees == 180 || degrees == 270 else {
                    err("roadie: layout rotate requires 90|180|270")
                    return 64
                }
                let result = LayoutCommandService(service: service).rotate(degrees)
                return finish(result)
            case "mirror":
                guard let axis = args.dropFirst(2).first, axis.lowercased() == "x" || axis.lowercased() == "y" else {
                    err("roadie: layout mirror requires x|y")
                    return 64
                }
                let result = LayoutCommandService(service: service).mirror(axis)
                return finish(result)
            case "width":
                let result = runWidthLayoutCommand(Array(args.dropFirst(2)))
                return finish(result)
            default:
                return usageError()
            }
        case "tree":
            guard args.dropFirst().first == "dump" else {
                return usageError()
            }
            let dump = TreeDumpService(service: service).dump()
            if args.contains("--json") {
                try printJSON(dump, label: "tree dump")
            } else {
                out(TextFormatter.treeDump(dump))
            }
        case "permissions":
            // Permissions du daemon (statut publié) ; à défaut celles de ce processus.
            let local = AXPermissions.snapshot(prompt: args.contains("--prompt"))
            out(TextFormatter.permissions(
                daemon: DaemonStatusReading.read(),
                localAccessibility: local.accessibilityTrusted,
                localScreenRecording: CGPreflightScreenCaptureAccess()
            ))
        case "doctor":
            let snapshot = service.snapshot()
            out(TextFormatter.doctor(
                daemon: DaemonStatusReading.read(),
                config: RoadieConfigLoader.validate(path: nil),
                snapshot: snapshot,
                plan: service.applyPlan(from: snapshot),
                persistentState: service.effectiveStageStore.state()
            ))
        case "self-test":
            let report = SelfTestService(service: service).run()
            out(TextFormatter.selfTest(report))
            return report.failed ? 1 : 0
        case "events":
            let verb = args.dropFirst().first
            guard verb == "tail" || verb == "subscribe" else {
                return usageError()
            }
            if verb == "tail" {
                let params = args.dropFirst(2).filter { $0 != "--redacted" }
                guard params.count <= 1, let limit = Int(params.first ?? "20"), limit > 0 else { return usageError() }
                let log = EventLog()
                let lines = args.contains("--redacted") ? log.redactedTail(limit: limit) : log.tail(limit: limit)
                out(lines.joined(separator: "\n"))
            } else {
                return try runEventSubscription(Array(args.dropFirst(2)))
            }
        case "performance":
            return try runPerformanceCommand(Array(args.dropFirst()))
        case "restore":
            return try runRestoreCommand(Array(args.dropFirst()))
        case "cleanup":
            // Simulation par défaut ; `--apply` seul applique, `--dry-run` l'interdit.
            if args.contains("--dry-run"), args.contains("--apply") {
                err("roadie: cleanup accepts only one of --dry-run or --apply")
                return 64
            }
            let dryRun = !args.contains("--apply")
            let report = FileAdministrationService().run(dryRun: dryRun)
            if args.contains("--json") {
                try printCodableJSON(report)
            } else {
                out(TextFormatter.fileAdmin(report))
            }
        case "metrics":
            let metrics = MetricsService(service: service).collect()
            if args.contains("--json") {
                try printJSON(metrics, label: "metrics")
            } else {
                out(TextFormatter.metrics(metrics))
            }
        case "config":
            let verb = args.dropFirst().first
            guard verb == "show" || verb == "validate" || verb == "reload" || verb == "init" || verb == "export" || verb == "import" else {
                return usageError()
            }
            let configPath = value(after: "--config", in: Array(args.dropFirst(2)))
            if verb == "export" {
                let tail = Array(args.dropFirst(2))
                let positional = tail.first(where: { !$0.hasPrefix("--") })
                let destPath = positional ?? FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("roadie-config-export.json").path
                do {
                    let bundle = try PortableConfigService().exportBundle(
                        to: URL(fileURLWithPath: (destPath as NSString).expandingTildeInPath),
                        configPath: configPath ?? RoadieConfigLoader.defaultConfigPath()
                    )
                    if args.contains("--json") {
                        try printCodableJSON(bundle)
                    } else {
                        out("exported \(destPath) projects=\(bundle.projects.count) profiles=\(bundle.displayProfiles.count)")
                    }
                    return 0
                } catch {
                    err("roadie: config export failed: \(error.localizedDescription)")
                    return 1
                }
            }
            if verb == "import" {
                let tail = Array(args.dropFirst(2))
                guard let sourcePath = tail.first(where: { !$0.hasPrefix("--") }) else {
                    err("roadie: config import requires a bundle path")
                    return 64
                }
                let report = PortableConfigService().importBundle(
                    from: URL(fileURLWithPath: (sourcePath as NSString).expandingTildeInPath),
                    configPath: configPath ?? RoadieConfigLoader.defaultConfigPath(),
                    dryRun: args.contains("--dry-run"),
                    force: args.contains("--force")
                )
                if args.contains("--json") {
                    try printCodableJSON(report)
                } else if report.valid {
                    out("import \(report.dryRun ? "dry-run " : "")ok projects=\(report.projectsImported) profiles=\(report.profilesImported)" + (report.backupPath.map { " backup=\($0)" } ?? ""))
                } else {
                    err("roadie: config import failed: \(report.error ?? "unknown")")
                }
                return report.valid ? 0 : 1
            }
            if verb == "init" {
                let rawPreset = value(after: "--preset", in: Array(args.dropFirst(2))) ?? "standard"
                let preset: ShortcutPresetID?
                if rawPreset == "none" {
                    preset = nil
                } else if let parsed = ShortcutPresetID(rawValue: rawPreset) {
                    preset = parsed
                } else {
                    err("roadie: config init unknown preset \(rawPreset) (expected standard|vim|minimal|none)")
                    return 64
                }
                do {
                    let result = try ShortcutConfigService(configReload: configReload).initConfig(
                        at: configPath,
                        preset: preset,
                        force: args.contains("--force")
                    )
                    if args.contains("--json") {
                        try printCodableJSON(result)
                    } else {
                        out("initialized \(result.path) preset=\(result.preset) shortcuts=\(result.shortcutCount)")
                    }
                    return 0
                } catch {
                    err("roadie: config init failed: \(error.localizedDescription)")
                    return 1
                }
            }
            if verb == "validate" {
                let report = RoadieConfigLoader.validate(path: configPath)
                if args.contains("--json") {
                    try printCodableJSON(report)
                } else {
                    out(TextFormatter.configValidation(report))
                }
                return report.hasErrors ? 1 : 0
            } else if verb == "reload" {
                let result = configReload.reload(path: configPath ?? RoadieConfigLoader.defaultConfigPath())
                if args.contains("--json") {
                    try printCodableJSON(result)
                } else {
                    out("status=\(result.status.rawValue)")
                    if let error = result.error {
                        out("error=\(error)")
                    }
                }
                return result.status == .applied ? 0 : 1
            }
            do {
                let config = try RoadieConfigLoader.load(from: configPath)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                out(String(decoding: try encoder.encode(config), as: UTF8.self))
            } catch {
                err("roadie: config load failed: \(error)")
                return 1
            }
        case "shortcuts":
            return try runShortcutsCommand(Array(args.dropFirst()))
        case "rules":
            return try runRulesCommand(Array(args.dropFirst()))
        case "group":
            return try runGroupCommand(Array(args.dropFirst()))
        case "query":
            return try runQueryCommand(Array(args.dropFirst()))
        case "targets":
            return try runTargetsCommand(Array(args.dropFirst()))
        case "undo":
            // SPEC-081 : remettre la fenêtre du dernier déplacement dans sa stage d'origine.
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "launcher.undo"), json: args.contains("--json"))
        case "project":
            // SPEC-080 / SPEC-162 : enregistrer et rouvrir passent par le démon (lecture AX) ; liste et info se lisent ici.
            let sub = args.count >= 2 ? args[1] : ""
            let name = args.count >= 3 && !args[2].hasPrefix("--") ? args[2] : nil
            switch sub {
            case "list":
                let projects = StageProjectStore().load().projects.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                if args.contains("--json") {
                    let rows = projects.map { ["name": $0.name, "windows": String($0.windows.count), "savedAt": ISO8601DateFormatter().string(from: $0.savedAt)] }
                    out(String(data: try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys, .prettyPrinted]), encoding: .utf8) ?? "[]")
                } else {
                    out(projects.isEmpty ? tr("aucun projet", "no projects") : projects.map { "\($0.name)\t\($0.windows.count) " + tr("fenêtre(s)", "window(s)") }.joined(separator: "\n"))
                }
                return 0
            case "info":
                guard let name else { return usageError() }
                guard let project = StageProjectStore().load().project(named: name) else {
                    err(tr("projet introuvable : \(name)", "project not found: \(name)"))
                    return 1
                }
                if args.contains("--json") {
                    try printCodableJSON(project)
                } else {
                    out("project=\(project.name) windows=\(project.windows.count) displays=\(project.displayCount) savedAt=\(ISO8601DateFormatter().string(from: project.savedAt))")
                    if !project.launchApps.isEmpty {
                        out("apps=\(project.launchApps.joined(separator: ", "))")
                    }
                    if !project.extraURLs.isEmpty {
                        out("urls=\(project.extraURLs.joined(separator: ", "))")
                    }
                    if let notes = project.notes, !notes.isEmpty {
                        out("notes=\(notes)")
                    }
                }
                return 0
            case "save":
                var payload: [String: String] = [:]
                var urls: [String] = []
                var apps: [String] = []
                var note: String?
                var idx = 2
                if idx < args.count, !args[idx].hasPrefix("--") {
                    payload["name"] = args[idx]
                    idx += 1
                }
                while idx < args.count {
                    let arg = args[idx]
                    switch arg {
                    case "--json":
                        idx += 1
                    case "--url":
                        guard idx + 1 < args.count else { return usageError() }
                        urls.append(args[idx + 1])
                        idx += 2
                    case "--app":
                        guard idx + 1 < args.count else { return usageError() }
                        apps.append(args[idx + 1])
                        idx += 2
                    case "--note":
                        guard idx + 1 < args.count else { return usageError() }
                        note = args[idx + 1]
                        idx += 2
                    default:
                        return usageError()
                    }
                }
                if let encodedURLs = StageProject.encodeStringList(urls) { payload["urls"] = encodedURLs }
                if let encodedApps = StageProject.encodeStringList(apps) { payload["apps"] = encodedApps }
                if let note { payload["note"] = note }
                return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "project.save", arguments: payload),
                                                         json: args.contains("--json"))
            case "open", "delete":
                guard let name else { return usageError() }
                return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "project.\(sub)", arguments: ["name": name]),
                                                         json: args.contains("--json"))
            default:
                return usageError()
            }
        case "scratchpad":
            return try runScratchpadCommand(Array(args.dropFirst()))
        case "workflow":
            return try runWorkflowCommand(Array(args.dropFirst()))
        case "launcher":
            // Session 105 : effacer la connaissance (classement appris), comme le bouton d'Alfred.
            if args.count >= 2, args[1] == "reset" {
                let url = LauncherRankingStore().url
                if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                out(tr("classement appris effacé", "learned ranking erased"))
                return 0
            }
            // SPEC-090 : historique des saisies de la barre, gardé sur ce Mac.
            guard args.count >= 2, args[1] == "history" else { return usageError() }
            let store = launcherHistoryPath.map { LauncherHistoryStore(path: $0) } ?? LauncherHistoryStore()
            if args.contains("--clear") {
                try store.clear()
                out(tr("historique effacé", "history erased"))
                return 0
            }
            let entries = store.load().entries.reversed()
            if args.contains("--json") {
                let rows = entries.map { ["query": $0.query, "at": ISO8601DateFormatter().string(from: $0.at)] }
                out(String(data: try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys, .prettyPrinted]), encoding: .utf8) ?? "[]")
            } else {
                out(entries.isEmpty ? "historique vide" : entries.map(\.query).joined(separator: "\n"))
            }
            return 0
        case "launch":
            // SPEC-082 : diagnostic des documents (et onglets avec --tabs) que la barre trouverait.
            if args.count >= 2, args[1] == "--open-items" {
                return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "launcher.open_items",
                                                                                  arguments: args.contains("--tabs") ? ["tabs": "true"] : [:]),
                                                         json: args.contains("--json"))
            }
            // SPEC-077 : fichier, dossier ou application ouvert comme Retour dans la barre.
            guard args.count >= 2, !args[1].hasPrefix("--") else { return usageError() }
            if args.contains("--mouse"),
               !args.contains("--here") || args.contains("--stage") || args.contains("--new-stage") {
                return usageError()
            }
            let expanded = NSString(string: args[1]).expandingTildeInPath
            let path = URL(fileURLWithPath: expanded, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
                .standardizedFileURL.path
            guard FileManager.default.fileExists(atPath: path) else {
                err("launch: introuvable : \(args[1])")
                return 2
            }
            var payload = ["path": path]
            if let stage = value(after: "--stage", in: args) { payload["stage"] = stage }
            if args.contains("--new-stage") { payload["newStage"] = "true" }
            if args.contains("--here") { payload["here"] = "true" }
            if args.contains("--mouse") { payload["mouse"] = "true" }
            if let position = value(after: "--position", in: args) {
                guard ["left", "right", "full", "float"].contains(position) else { return usageError() }
                payload["position"] = position
            }
            // SPEC-078 : aperçu actif seul, 2 s, puis restauration ; rien n'est ouvert (diagnostic).
            if args.contains("--preview-only") { payload["previewOnly"] = "true" }
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "launcher.launch", arguments: payload), json: args.contains("--json"))
        case "overview":
            guard let command = OverviewController.command(Array(args.dropFirst())) else { return usageError() }
            if command.name == "overview.status" {
                let c = configReload.currentConfig().overview
                let status: [String: String] = ["enabled": String(c.enabled), "presentation": c.presentation, "loupe": String(c.loupe), "magnification": String(c.magnification), "receiver_available": String(OverviewController.receiverAvailable)]
                out(String(data: try JSONSerialization.data(withJSONObject: status, options: [.sortedKeys]), encoding: .utf8) ?? "{}")
                return 0
            }
            guard OverviewController.receiverAvailable else {
                err("roadie: overview receiver unavailable; restart Roadie with this version"); return 1
            }
            guard configReload.currentConfig().overview.enabled || command.name == "overview.hide" else {
                err("roadie: overview disabled"); return 1
            }
            return try queueTargetModeRuntimeCommand(command, json: args.contains("--json"), notificationName: OverviewController.notificationName)
        case "switcher":
            let arguments = Array(args.dropFirst())
            guard let command = WindowSwitcherRuntimeBridge.command(arguments) else { return usageError() }
            return try queueTargetModeRuntimeCommand(command, json: args.contains("--json"),
                                                      notificationName: WindowSwitcherRuntimeBridge.notificationName)
        case "timer":
            return runTimerCommand(Array(args.dropFirst()))
        case "clipboard":
            return try runClipboardCommand(Array(args.dropFirst()))
        case "snippet":
            return try runSnippetCommand(Array(args.dropFirst()))
        case "grid":
            return try runGridCommand(Array(args.dropFirst()))
        case "record":
            return try runRecordCommand(Array(args.dropFirst()))
        case "rail":
            guard let verb = args.dropFirst().first,
                  ["status", "pin", "unpin", "toggle", "labels"].contains(verb)
            else {
                return usageError()
            }
            let runtimeStore = railRuntimeStore
            switch verb {
            case "status":
                let pinned = runtimeStore.load().isPinned
                out((RailSettings.load().statusLines + ["runtime.pinned=\(pinned)"]).joined(separator: "\n"))
            case "pin":
                guard let state = runtimeStore.setPinned(true) else { return railNotPersisted() }
                out("rail pinned=\(state.isPinned)")
            case "unpin":
                guard let state = runtimeStore.setPinned(false) else { return railNotPersisted() }
                out("rail pinned=\(state.isPinned)")
            case "toggle":
                guard let state = runtimeStore.togglePinned() else { return railNotPersisted() }
                out("rail pinned=\(state.isPinned)")
            case "labels":
                let subcommand = args.dropFirst(2).first ?? "show"
                let settings = RailSettings.load().stageLabel
                switch subcommand {
                case "show":
                    guard let state = runtimeStore.showStageLabels(for: settings.visibilitySeconds) else { return railNotPersisted() }
                    if settings.visibilitySeconds <= 0 {
                        out("rail labels visible=always")
                    } else {
                        out("rail labels visible_until=\(state.stageLabelsVisibleUntil ?? 0)")
                    }
                case "hide":
                    guard let state = runtimeStore.hideStageLabels() else { return railNotPersisted() }
                    out("rail labels visible_until=\(state.stageLabelsVisibleUntil ?? 0)")
                case "status":
                    let state = runtimeStore.load()
                    let until = state.stageLabelsVisibleUntil.map { String($0) } ?? "-"
                    out("rail labels visibility_seconds=\(settings.visibilitySeconds) fade_seconds=\(settings.fadeSeconds) visible_until=\(until)")
                default:
                    return usageError()
                }
            default:
                return usageError()
            }
        case "focus":
            if args.dropFirst().first == "status" {
                out(TextFormatter.focusStatus(service.snapshot()))
                return 0
            } else if args.dropFirst().first == "back-and-forth" {
                let result = WindowCommandService(service: service).focusBackAndForth()
                return finish(result)
            } else {
                return runDirectionalCommand(args.dropFirst().first, verb: "focus") {
                    WindowCommandService(service: service).focus($0)
                }
            }
        case "move":
            return runDirectionalCommand(args.dropFirst().first, verb: "move") {
                WindowCommandService(service: service).move($0)
            }
        case "warp", "wrap":
            return runDirectionalCommand(args.dropFirst().first, verb: "warp") {
                WindowCommandService(service: service).warp($0)
            }
        case "resize":
            return runDirectionalCommand(args.dropFirst().first, verb: "resize") {
                WindowCommandService(service: service).resize($0)
            }
        case "mode":
            return try runModeCommand(args.dropFirst().first)
        case "window":
            return try runWindowCommand(Array(args.dropFirst()))
        case "agent":
            let response = AgentCommandRunner.run(args: Array(args.dropFirst()), service: service)
            if !response.stdout.isEmpty { stdoutBuffer += response.stdout }
            if !response.stderr.isEmpty { stderrBuffer += response.stderr }
            return response.exitCode
        case "bookmark":
            return try runBookmarkCommand(Array(args.dropFirst()))
        case "desktop":
            return try runDesktopCommand(Array(args.dropFirst()))
        case "stage":
            return try runStageCommand(Array(args.dropFirst()))
        case "balance":
            let result = LayoutCommandService(service: service).balance()
            return finish(result)
        case "daemon":
            if args.dropFirst().first == "health" {
                let report = DaemonHealthService(service: service, stageStore: service.effectiveStageStore).run()
                if args.contains("--json") {
                    try printJSON(report, label: "daemon health")
                } else {
                    out(TextFormatter.daemonHealth(report))
                }
                return report.failed ? 1 : 0
            } else if args.dropFirst().first == "heal" {
                let report = DaemonHealthService(service: service, stageStore: service.effectiveStageStore).heal()
                if args.contains("--json") {
                    try printJSON(report, label: "daemon heal")
                } else {
                    out(TextFormatter.daemonHeal(report))
                }
                if let persistenceError = report.state.persistenceError {
                    err("roadie: \(persistenceError)")
                }
                return report.failed ? 1 : 0
            } else if args.dropFirst().first == "restart" {
                return restartDaemon()
            } else {
                return usageError()
            }
        case "toggle":
            let subject = args.dropFirst().first ?? ""
            let windowCommands = WindowCommandService(service: service)
            let result: WindowCommandResult
            switch subject {
            case "maximize":
                result = windowCommands.toggleMaximize()
            case "fullscreen":
                result = windowCommands.toggleFullscreen()
            case "native-fullscreen":
                result = windowCommands.toggleNativeFullscreen()
            case "floating":
                let actions = WindowContextActions(
                    snapshotService: service,
                    stageStore: service.effectiveStageStore,
                    eventLog: service.effectiveEvents
                )
                return finish(actions.toggleFloating(windowID: nil))
            default:
                return usageError()
            }
            return finish(result)
        case "--version", "version":
            out("roadie \(RoadieVersion.current)")
        case "completion":
            guard args.count == 2, args[1] == "zsh" else { return usageError() }
            out(ShellCompletion.zsh(specs: Self.commandTable))
        case "update":
            guard args.count == 2, args[1] == "check" else { return usageError() }
            let outcome = ReleaseCheck.evaluate(current: RoadieVersion.current) { ReleaseCheck.fetchLatestRelease() }
            if let text = outcome.stdout { out(text) }
            if let text = outcome.stderr { err(text) }
            return outcome.exitCode
        case nil:
            out(Self.usage())
        case .some(let unknown):
            err("roadie: unknown command \(unknown)")
            err(Self.usage())
            return 64
        }
        return 0
    }

    /// Gestion autonome des raccourcis globaux `[[shortcuts]]` et préréglages (Spec 166).
    private func runShortcutsCommand(_ rest: [String]) throws -> Int32 {
        guard let verb = rest.first else { return usageError() }
        let tail = Array(rest.dropFirst())
        let json = tail.contains("--json")
        let configPath = value(after: "--config", in: tail)
        let shortcutService = ShortcutConfigService(configReload: configReload)
        switch verb {
        case "presets":
            if json {
                try printCodableJSON(ShortcutPresets.all)
            } else {
                for preset in ShortcutPresets.all {
                    let title = tr(preset.titleFR, preset.titleEN)
                    let summary = tr(preset.summaryFR, preset.summaryEN)
                    out("\(preset.id.rawValue)\t\(preset.shortcuts.count) raccourcis\t\(title) — \(summary)")
                }
            }
            return 0
        case "list":
            do {
                let items = try shortcutService.list(configPath: configPath)
                if json {
                    try printCodableJSON(items)
                } else if items.isEmpty {
                    out(tr("aucun raccourci autonome configuré (lancez `roadie shortcuts apply-preset standard`)", "no autonomous shortcuts configured (run `roadie shortcuts apply-preset standard`)"))
                } else {
                    for item in items {
                        let status = item.enabled ? "on" : "off"
                        out("\(status)\t\(item.keys)\troadie \(item.command)")
                    }
                }
                return 0
            } catch {
                err("roadie: shortcuts list failed: \(error.localizedDescription)")
                return 1
            }
        case "apply-preset":
            guard let rawPreset = tail.first(where: { !$0.hasPrefix("--") }),
                  let presetID = ShortcutPresetID(rawValue: rawPreset) else {
                err("roadie: shortcuts apply-preset requires standard|vim|minimal")
                return 64
            }
            do {
                let report = try shortcutService.applyPreset(
                    presetID,
                    configPath: configPath,
                    replaceExisting: tail.contains("--replace"),
                    dryRun: tail.contains("--dry-run")
                )
                if json {
                    try printCodableJSON(report)
                } else {
                    out("preset=\(report.preset.rawValue) added=\(report.added.count) skipped_commands=\(report.skippedExistingCommands.count) collisions=\(report.skippedKeyCollisions.count) total=\(report.resultingShortcuts.count)")
                }
                return 0
            } catch {
                err("roadie: shortcuts apply-preset failed: \(error.localizedDescription)")
                return 1
            }
        case "add":
            let positional = positionalArguments(in: tail, takingValues: ["--config"])
            guard positional.count >= 2 else {
                err("roadie: shortcuts add requires KEYS COMMAND")
                return 64
            }
            let keys = positional[0]
            let command = positional.dropFirst().joined(separator: " ")
            do {
                let added = try shortcutService.addShortcut(keys: keys, command: command, configPath: configPath)
                if json {
                    try printCodableJSON(added)
                } else {
                    out("added \(added.keys) -> roadie \(added.command)")
                }
                return 0
            } catch {
                err("roadie: shortcuts add failed: \(error.localizedDescription)")
                return 1
            }
        case "remove":
            let positional = positionalArguments(in: tail, takingValues: ["--config"])
            guard let keys = positional.first else {
                err("roadie: shortcuts remove requires KEYS")
                return 64
            }
            do {
                let removed = try shortcutService.removeShortcut(keys: keys, configPath: configPath)
                if json {
                    try printCodableJSON(["removed": removed])
                } else {
                    out("removed=\(removed)")
                }
                return 0
            } catch {
                err("roadie: shortcuts remove failed: \(error.localizedDescription)")
                return 1
            }
        case "check":
            do {
                let layout: [UInt32: String] = Thread.isMainThread
                    ? MainActor.assumeIsolated { TargetSearchHotkey.currentLayoutTable() }
                    : TargetSearchHotkey.standardFallbackLayout
                let report = try shortcutService.check(configPath: configPath, layout: layout)
                if json {
                    try printCodableJSON(report)
                } else {
                    out("total=\(report.total) active=\(report.active) issues=\(report.issues.count)")
                    for issue in report.issues { out("issue: \(issue)") }
                }
                return report.valid ? 0 : 1
            } catch {
                err("roadie: shortcuts check failed: \(error.localizedDescription)")
                return 1
            }
        default:
            return usageError()
        }
    }

    private func positionalArguments(in args: [String], takingValues optionsWithValues: Set<String>) -> [String] {
        var result: [String] = []
        var skipNext = false
        for arg in args {
            if skipNext {
                skipNext = false
                continue
            }
            if optionsWithValues.contains(arg) {
                skipNext = true
                continue
            }
            if arg.hasPrefix("--") { continue }
            result.append(arg)
        }
        return result
    }

    /// Même encodage que `SnapshotEncoding.json` (indenté, clés triées, dates par défaut).
    private func printJSON<T: Encodable>(_ value: T, label: String = "snapshot") throws {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            out(String(decoding: try encoder.encode(value), as: UTF8.self))
        } catch {
            err("roadie: failed to encode \(label): \(error)")
            throw CLIExit(code: 1)
        }
    }

    private func printCodableJSON<T: Encodable>(_ value: T) throws {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            out(String(decoding: try encoder.encode(value), as: UTF8.self))
        } catch {
            err("roadie: failed to encode JSON: \(error)")
            throw CLIExit(code: 1)
        }
    }

    /// Workflows au format d'Alfred (SPEC-088 FR-010) : lus et installés ici, sans le démon.
    /// Ordre donné à Alfred par un script de workflow (SPEC-093 FR-004) : barre et déclencheur par le
    /// démon ; réglages gardés et dossier sur place. Journal sans texte de l'utilisateur (FR-007).
    private func runAlfredOrder(_ args: [String], json: Bool) throws -> Int32 {
        guard let order = args.first else { return usageError() }
        let rest = Array(args.dropFirst())
        func log(_ workflow: String) {
            EventLog().append(RoadieEvent(type: "launcher.alfred_call", details: ["order": order, "workflow": workflow]))
        }
        switch order {
        case "search":
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "workflow.alfred", arguments: ["order": "search", "text": rest.first ?? ""]), json: json)
        case "trigger":
            guard rest.count >= 2 else { return usageError() }
            var payload = ["order": "trigger", "id": rest[0], "trigger": rest[1]]
            if rest.count >= 3 { payload["argument"] = rest[2] }
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "workflow.alfred", arguments: payload), json: json)
        case "set":
            guard rest.count >= 3 else { return usageError() }
            try AlfredKeptSettings.shared.set(rest[1], to: rest[2], workflow: rest[0])
            log(rest[0])
            return 0
        case "remove":
            guard rest.count >= 2 else { return usageError() }
            try AlfredKeptSettings.shared.remove(rest[1], workflow: rest[0])
            log(rest[0])
            return 0
        case "reload":
            // L'index compare les dates à chaque lecture : rien à écrire (research R4).
            log(rest.first ?? "")
            return 0
        case "reveal":
            let config = configReload.currentConfig().experimental.targetMode
            guard let id = rest.first, let workflow = AlfredWorkflowIndex.shared.workflows(alfred: config.alfredWorkflows)
                .first(where: { $0.bundleID == id || $0.id == id }) else { err("workflow: introuvable : \(rest.first ?? "")"); return 2 }
            let reveal = Process()
            reveal.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            reveal.arguments = ["-R", workflow.folder.path]
            try reveal.run()
            log(id)
            return 0
        default:
            return usageError()
        }
    }

    private func runWorkflowCommand(_ args: [String]) throws -> Int32 {
        let json = args.contains("--json")
        func show(_ reports: [AlfredCompatibilityReport], totals: Bool) throws {
            if json {
                let rows: [[String: Any]] = reports.map { report in
                    ["id": report.id, "name": report.name, "bundleID": report.bundleID, "source": report.source.rawValue,
                     "keywords": report.keywords, "state": report.state.rawValue, "missing": report.missing,
                     "mentionsAlfred": report.mentionsAlfred, "alfredOrders": report.orders, "untranslated": report.untranslated]
                }
                out(String(data: try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys, .prettyPrinted]), encoding: .utf8) ?? "[]")
                return
            }
            let state = ["complete": tr("complet", "complete"), "partial": tr("partiel", "partial"), "unusable": tr("inutilisable", "unusable")]
            for report in reports {
                let keywords = report.keywords.isEmpty ? "" : " [\(report.keywords.joined(separator: ", "))]"
                let missing = report.missing.isEmpty ? "" : tr(" · manque : ", " · missing: ") + report.missing.joined(separator: ", ")
                // Ordres à Alfred (SPEC-093 FR-006) : traduits par Roadie, puis ceux qui ne le sont pas.
                let alfred = (report.orders.isEmpty ? "" : tr(" · ordres à Alfred : ", " · orders to Alfred: ") + report.orders.joined(separator: ", "))
                    + (report.untranslated.isEmpty ? "" : tr(" · non traduits : ", " · not translated: ") + report.untranslated.joined(separator: ", "))
                out("\(state[report.state.rawValue] ?? report.state.rawValue)\t\(report.name)\(keywords) (\(report.source.rawValue))\(missing)\(alfred)")
            }
            if totals {
                let total = max(1, reports.count)
                let complete = reports.filter { $0.state == .complete }.count, partial = reports.filter { $0.state == .partial }.count
                let clean = reports.filter { $0.state == .complete && $0.untranslated.isEmpty }.count
                let alfred = reports.filter(\.mentionsAlfred).count
                out(tr("total \(reports.count) · complets \(complete) (\(100 * complete / total) %) · avec une entrée complète \(complete + partial) (\(100 * (complete + partial) / total) %) · complets sans ordre non traduit \(clean) · avec ordres à Alfred \(alfred)",
                       "total \(reports.count) · complete \(complete) (\(100 * complete / total)%) · with a complete entry \(complete + partial) (\(100 * (complete + partial) / total)%) · complete without untranslated orders \(clean) · with orders to Alfred \(alfred)"))
            }
            if reports.isEmpty { out(tr("aucun workflow", "no workflows")) }
        }
        switch args.first ?? "" {
        case "list" where args.contains("--hotkeys"):
            // Raccourcis déclarés (SPEC-089 FR-002) : Roadie ne les capture pas ; la commande se lie dans BetterTouchTool.
            let config = configReload.currentConfig().experimental.targetMode
            let workflows = AlfredWorkflowIndex.shared.workflows(alfred: config.alfredWorkflows)
            let arguments = [0: tr("sélection", "selection"), 1: tr("presse-papiers", "clipboard"), 2: tr("presse-papiers de recherche", "find pasteboard"), 3: tr("texte", "text")]
            let hotkeys = AlfredWorkflowIndex.triggers(workflows).filter { $0.kind == .hotkey }
            for entry in hotkeys {
                let id = workflows.first { $0.id == entry.workflowID }.map { $0.bundleID.isEmpty ? $0.id : $0.bundleID } ?? entry.workflowID
                let argument = entry.hotkeyArgument == 3 ? tr("texte « \(entry.hotkeyText) »", "text “\(entry.hotkeyText)”") : arguments[entry.hotkeyArgument] ?? tr("aucun", "none")
                let keys = entry.keys.isEmpty ? tr("touches non attribuées", "no keys assigned") : entry.keys
                out("\(entry.workflowName)\t\(keys)\t" + tr("argument : ", "argument: ") + "\(argument)\troadie workflow run \(id) \(entry.objectUID)")
            }
            // Boutons d'Alfred Remote (session 120) : la même commande les appelle depuis BetterTouchTool.
            var remotes = 0
            for workflow in workflows {
                let id = workflow.bundleID.isEmpty ? workflow.id : workflow.bundleID
                for object in workflow.objects.values.sorted(by: { $0.uid < $1.uid }) where object.type == "trigger.remote" {
                    let trigger = object.string("triggerid") ?? ""
                    let name = object.string("triggername") ?? trigger
                    out("\(workflow.name)\t" + tr("bouton Remote « \(name) »", "Remote button “\(name)”") + "\troadie workflow trigger \(id) \(trigger)")
                    remotes += 1
                }
            }
            if hotkeys.isEmpty && remotes == 0 { out(tr("aucun raccourci", "no shortcuts")) }
            return 0
        case "run", "trigger":
            guard args.count >= 3 else { return usageError() }
            var payload = ["id": args[1], args[0] == "run" ? "object" : "trigger": args[2]]
            if args.count >= 4, !args[3].hasPrefix("--") { payload["argument"] = args[3] }
            var variables: [String: String] = [:]
            for (index, arg) in args.enumerated() where arg == "--var" && index + 1 < args.count {
                let parts = args[index + 1].split(separator: "=", maxSplits: 1).map(String.init)
                if parts.count == 2 { variables[parts[0]] = parts[1] }
            }
            if !variables.isEmpty {
                payload["variables"] = String(data: try JSONSerialization.data(withJSONObject: variables), encoding: .utf8)
            }
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "workflow.\(args[0])", arguments: payload), json: json)
        case "alfred":
            return try runAlfredOrder(Array(args.dropFirst()), json: json)
        case "osascript":
            // `osascript` de Roadie (SPEC-093 FR-003) : ordres à Alfred traduits, puis le vrai osascript.
            AlfredBridge.execOsascript(Array(args.dropFirst()), cli: BTTShortcutBindingService().executable)
        case "tasks":
            guard args.count >= 2, args[1] == "update" else { return usageError() }
            let count = try AlfredAutomationTasks.update()
            out(tr("tâches d'automatisation : \(count) dans \(AlfredAutomationTasks.root.path) (dépôt public alfredapp/automation-tasks, licence BSD-3 gardée à côté)",
                    "automation tasks: \(count) in \(AlfredAutomationTasks.root.path) (public repository alfredapp/automation-tasks, BSD-3 license kept alongside)"))
            return 0
        case "list":
            let config = configReload.currentConfig().experimental.targetMode
            let workflows = AlfredWorkflowIndex.shared.workflows(alfred: config.alfredWorkflows)
            try show(workflows.map { AlfredCompatibility.report($0) }, totals: false)
            return 0
        case "check":
            guard args.count >= 2 else { return usageError() }
            let folder = URL(fileURLWithPath: NSString(string: args[1]).expandingTildeInPath, isDirectory: true)
            try show(AlfredCompatibility.check(folder: folder), totals: true)
            return 0
        case "install":
            guard args.count >= 2, !args[1].hasPrefix("--") else { return usageError() }
            let file = URL(fileURLWithPath: NSString(string: args[1]).expandingTildeInPath)
            guard FileManager.default.fileExists(atPath: file.path) else { err(tr("workflow: introuvable : \(args[1])", "workflow: not found: \(args[1])")); return 2 }
            return try StagedFileReplacement.withDirectoryLock(workflowInstallationFolder) {
                // Décompression dans un dossier temporaire, puis rangement sous le nom de son identifiant.
                let staging = FileManager.default.temporaryDirectory.appendingPathComponent("roadie-workflow-\(UUID().uuidString)")
                defer { try? FileManager.default.removeItem(at: staging) }
                let unzip = Process()
                unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                unzip.arguments = ["-x", "-k", file.path, staging.path]
                try unzip.run()
                unzip.waitUntilExit()
                let root = FileManager.default.fileExists(atPath: staging.appendingPathComponent("info.plist").path) ? staging
                    : AlfredWorkflowIndex.children(of: staging).first
                guard unzip.terminationStatus == 0, let root, let workflow = AlfredWorkflow.load(folder: root, source: .roadie) else {
                    err(tr("workflow: archive illisible (info.plist absent)", "workflow: unreadable archive (info.plist missing)"))
                    return 1
                }
                let identifier = workflow.bundleID.isEmpty ? file.deletingPathExtension().lastPathComponent : workflow.bundleID
                guard let name = Self.workflowDirectoryName(identifier) else {
                    err(tr("workflow: identifiant de dossier invalide", "workflow: invalid folder identifier"))
                    return 2
                }
                let target = workflowInstallationFolder.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: target.path) {
                    guard args.contains("--replace") else { err(tr("workflow: déjà installé : \(name) (--replace pour remplacer)", "workflow: already installed: \(name) (--replace to replace)")); return 1 }
                }
                try StagedFileReplacement.install(from: root, to: target, replace: args.contains("--replace"))
                let report = AlfredCompatibility.report(AlfredWorkflow.load(folder: target, source: .roadie) ?? workflow)
                out(tr("installé : ", "installed: ") + "\(workflow.name) → \(target.path) (\(report.state.rawValue))")
                return 0
            }
        case "remove":
            guard args.count >= 2 else { return usageError() }
            guard let name = Self.workflowDirectoryName(args[1]) else {
                err(tr("workflow: identifiant de dossier invalide", "workflow: invalid folder identifier"))
                return 2
            }
            return try StagedFileReplacement.withDirectoryLock(workflowInstallationFolder) {
                let target = workflowInstallationFolder.appendingPathComponent(name)
                guard FileManager.default.fileExists(atPath: target.appendingPathComponent("info.plist").path) else {
                    err(tr("workflow: absent du dossier de Roadie : \(args[1]) (les workflows d'Alfred se retirent dans Alfred)", "workflow: not in Roadie's folder: \(args[1]) (remove Alfred workflows in Alfred)"))
                    return 2
                }
                try FileManager.default.removeItem(at: target)
                out(tr("retiré : ", "removed: ") + args[1])
                return 0
            }
        default:
            return usageError()
        }
    }

    /// Un identifiant ne doit jamais désigner le dossier des workflows ou son parent.
    private static func workflowDirectoryName(_ identifier: String) -> String? {
        let name = identifier.replacingOccurrences(of: "/", with: "-")
        guard !name.isEmpty, name != ".", name != "..", !name.contains("\0") else { return nil }
        return name
    }

    private func value(after flag: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: flag) else { return nil }
        let valueIndex = args.index(after: index)
        guard valueIndex < args.endIndex else { return nil }
        return args[valueIndex]
    }

    private func intValue(after flag: String, in args: [String], default defaultValue: Int) -> Int {
        value(after: flag, in: args).flatMap(Int.init) ?? defaultValue
    }

    private func queueTargetModeRuntimeCommand(_ command: TargetModeRuntimeCommand, json: Bool,
                                               notificationName: Notification.Name = TargetModeRuntimeNotification.name) throws -> Int32 {
        guard isTargetModeReceiverRunning() else {
            let result = TargetActionResult(
                changed: false,
                message: "roadied_not_running",
                error: "roadied_not_running"
            )
            if json {
                try printCodableJSON(result)
            } else {
                err("roadie: roadied_not_running; start it with roadie daemon restart")
            }
            return 1
        }
        DistributedNotificationCenter.default().postNotificationName(
            notificationName,
            object: "roadie",
            userInfo: command.userInfo,
            deliverImmediately: true
        )
        let result = TargetActionResult(changed: true, message: "queued_to_roadied: \(command.name)")
        if json {
            try printCodableJSON(result)
        } else {
            out(result.message)
        }
        return 0
    }

    /// Le récepteur du mode cible tourne : `roadied run` (qui le démarre sauf `--no-target-mode`)
    /// ou le composant modulaire `target-mode`. Un tiler modulaire seul ne suffit pas.
    private func isTargetModeReceiverRunning() -> Bool {
        let daemon = DaemonStatusReading.read()
        if daemon.isRunning, daemon.status?.mode == "run" {
            return true
        }
        return ComponentLockFile.registry().contains { $0.component == "target-mode" }
    }

    private func runPerformanceCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first else {
            return usageError()
        }
        let performance = PerformanceLogService()
        let json = args.contains("--json")
        switch verb {
        case "summary":
            let report = performance.summary(limit: intValue(after: "--limit", in: args, default: 500))
            if json { try printCodableJSON(report) } else { out(TextFormatter.performanceSummary(report)) }
            return 0
        case "recent":
            let events = performance.recent(limit: intValue(after: "--limit", in: args, default: 20))
            if json { try printCodableJSON(events) } else { out(TextFormatter.performanceRecent(events)) }
            return 0
        case "thresholds":
            let thresholds = performance.thresholds()
            if json { try printCodableJSON(thresholds) } else { out(TextFormatter.performanceThresholds(thresholds)) }
            return 0
        default:
            return usageError()
        }
    }

    private func runRestoreCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first else {
            return usageError()
        }
        let restore = RestoreSafetyService(service: service)
        let json = args.contains("--json")
        do {
            switch verb {
            case "snapshot":
                let snapshot = try restore.writeSnapshot()
                if json { try printCodableJSON(snapshot) } else { out("restore snapshot written windows=\(snapshot.windows.count)") }
                return 0
            case "status":
                let status = restore.status()
                if json { try printCodableJSON(status) } else { out(TextFormatter.restoreStatus(status)) }
                return status.exists ? 0 : 1
            case "unhide-all":
                let result = restore.unhideAll()
                if json { try printCodableJSON(result) } else { out(TextFormatter.restoreApply(result)) }
                return result.failed == 0 ? 0 : 1
            case "apply":
                guard args.contains("--yes") else {
                    err("roadie: restore apply requires --yes")
                    return 2
                }
                let result = try restore.apply()
                if json { try printCodableJSON(result) } else { out(TextFormatter.restoreApply(result)) }
                return result.failed == 0 ? 0 : 1
            default:
                return usageError()
            }
        } catch {
            err("roadie: restore \(verb) failed: \(error)")
            return 1
        }
    }

    private func runWidthLayoutCommand(_ args: [String]) -> WidthAdjustmentResult {
        guard let verb = args.first else {
            return .failure("layout width: requires next|prev|nudge|ratio")
        }
        let scope: WidthAdjustmentScope = args.contains("--all") ? .allWindows : .activeWindow
        let widthService = WidthAdjustmentService(service: service)
        let result: WidthAdjustmentResult
        switch verb {
        case "next":
            result = widthService.apply(WidthAdjustmentIntent(scope: scope, mode: .presetNext))
        case "prev", "previous":
            result = widthService.apply(WidthAdjustmentIntent(scope: scope, mode: .presetPrevious))
        case "nudge":
            result = widthService.apply(WidthAdjustmentIntent(
                scope: scope,
                mode: .nudge,
                delta: args.dropFirst().first.flatMap(Double.init)
            ))
        case "ratio":
            guard let raw = args.dropFirst().first, let ratio = Double(raw) else {
                return .failure("layout width ratio: requires numeric ratio")
            }
            result = widthService.apply(WidthAdjustmentIntent(scope: scope, mode: .explicitRatio, targetRatio: ratio))
        default:
            return .failure("layout width: requires next|prev|nudge|ratio")
        }
        return result
    }

    private func runDirectionalCommand(
        _ rawDirection: String?,
        verb: String,
        action: (Direction) -> WindowCommandResult
    ) -> Int32 {
        guard let rawDirection, let direction = Direction(rawValue: rawDirection) else {
            err("roadie: \(verb) requires left|right|up|down")
            return 64
        }
        let result = action(direction)
        return finish(result)
    }

    /// `roadie window explain [ID]` (session 125) : ce que l'accessibilité dit d'une fenêtre (la
    /// fenêtre active par défaut) et pourquoi Roadie la tuile ou la laisse flotter. O(n).
    private func explainWindow(_ rawID: String?) -> Int32 {
        let snapshot = service.snapshot()
        let id = rawID.map(Self.windowID) ?? snapshot.focusedWindowID
        guard let id, let window = snapshot.windows.first(where: { $0.window.id == id })?.window else {
            err("roadie: window explain: no such window\(rawID.map { " " + $0 } ?? "")")
            return 1
        }
        func size(_ rect: Rect) -> String {
            tr("\(Int(rect.width)) × \(Int(rect.height)) à \(Int(rect.x)),\(Int(rect.y))", "\(Int(rect.width)) × \(Int(rect.height)) at \(Int(rect.x)),\(Int(rect.y))")
        }
        let decision = service.tilingDecision(for: window)
        let last = service.lastPlacement(for: window)
        let role = window.role ?? "?", subrole = window.subrole ?? "?"
        let first = service.initialFrame(of: window.id).map(size) ?? tr("inconnu", "unknown")
        var lines = [
            tr("Fenêtre", "Window") + " \(window.id.rawValue) · \(window.appName) (\(window.bundleID))",
            tr("Titre : ", "Title: ") + window.title,
            tr("Rôle : \(role) · sous-rôle : \(subrole)", "Role: \(role) · subrole: \(subrole)"),
            tr("Cadre : ", "Frame: ") + size(window.frame),
            tr("Premier cadre : ", "First frame: ") + first,
        ]
        if let f = window.furniture {
            func yes(_ value: Bool) -> String { value ? tr("oui", "yes") : tr("non", "no") }
            let fullscreen = f.hasFullscreenButton ? (f.fullscreenButtonEnabled ? tr("actif", "on") : tr("désactivé", "off")) : tr("absent", "missing")
            lines.append(tr("Boutons : fermer \(yes(f.hasCloseButton)) · réduire \(yes(f.hasMinimizeButton)) · zoom \(yes(f.hasZoomButton)) · plein écran \(fullscreen)",
                            "Buttons: close \(yes(f.hasCloseButton)) · minimize \(yes(f.hasMinimizeButton)) · zoom \(yes(f.hasZoomButton)) · full screen \(fullscreen)"))
            lines.append(tr("Redimensionnable : \(yes(f.isResizable)) · modale : \(yes(f.isModal)) · principale : \(yes(f.isMain))",
                            "Resizable: \(yes(f.isResizable)) · modal: \(yes(f.isModal)) · main: \(yes(f.isMain))"))
        } else {
            lines.append(tr("Boutons : accessibilité illisible", "Buttons: accessibility unreadable"))
        }
        func state(_ tiled: Bool) -> String { tiled ? tr("tuilée", "tiled") : tr("flottante", "floating") }
        lines.append(tr("Décision : ", "Decision: ") + "\(state(decision.tile)) · \(decision.reason)")
        if window.isTileCandidate != decision.tile {
            lines.append(tr("Relevé courant : \(state(window.isTileCandidate)) (dernière lecture lisible gardée)",
                            "Current reading: \(state(window.isTileCandidate)) (last readable reading kept)"))
        }
        if let last {
            let trigger: String = switch last.trigger {
            case .stage: tr("changement de stage", "stage switch")
            case .desktop: tr("changement de bureau", "desktop switch")
            case .display: tr("changement d’écran", "display change")
            case .layout: tr("disposition", "layout")
            case .direct: tr("placement direct", "direct placement")
            case .parking: tr("masquage", "parking")
            case .restore: tr("restauration", "restore")
            case .zoom: tr("agrandissement", "zoom")
            case .pin: tr("épinglage", "pin")
            case .retry: tr("nouvel essai", "retry")
            case .repair: tr("réajustement", "repair")
            }
            lines.append(tr("Dernière tentative", "Last attempt") + " · " + last.date.formatted() + " · " + trigger)
            if let rule = last.ruleID { lines.append(tr("Règle de placement", "Placement rule") + " · " + rule) }
            lines.append(tr("Position demandée", "Requested frame") + " · " + size(Rect(last.requested)))
            if last.attempts > 1 { lines.append(tr("Tentatives", "Attempts") + " · \(last.attempts)") }
            if let actual = last.actual {
                lines.append((actual == last.requested ? tr("Position confirmée", "Confirmed frame")
                                                       : tr("Position différente", "Different frame")) + " · " + size(Rect(actual)))
            } else {
                let reason: String = switch last.failure {
                case .unavailable: tr("Fenêtre introuvable", "Window unavailable")
                case .quarantined: tr("Application temporairement mise à l’écart", "Application temporarily paused")
                case .fullscreen: tr("Plein écran géré par macOS", "macOS fullscreen")
                case .budget: tr("Limite de tentatives atteinte", "Attempt limit reached")
                case .write: tr("Écriture ou relecture impossible", "Write or readback failed")
                default: tr("Cause inconnue", "Unknown cause")
                }
                lines.append(tr("Position non confirmée", "Unconfirmed frame") + " · " + reason)
            }
        } else {
            lines.append(tr("Aucune tentative connue pour cette fenêtre.", "No known attempt for this window."))
        }
        out(lines.joined(separator: "\n"))
        return 0
    }

    private func runWindowCommand(_ args: [String]) throws -> Int32 {
        switch args.first {
        case "bookmark":
            return try runBookmarkCommand(Array(args.dropFirst()))
        case "display":
            let options = try parseWindowDisplayOptions(Array(args.dropFirst()))
            let result = WindowCommandService(service: service).sendToDisplay(
                options.displaySelector,
                windowID: options.windowID,
                follow: options.follow
            )
            return finish(result)
        case "resize":
            let tail = Array(args.dropFirst())
            var targetID: WindowID?
            if let rawWin = value(after: "--window", in: tail) {
                guard let parsed = Self.windowID(rawWin) else {
                    err("roadie: window resize expects a positive numeric --window id")
                    return 64
                }
                targetID = parsed
            }
            let rawSize = value(after: "--size", in: tail) ?? tail.first(where: { !$0.hasPrefix("-") && $0 != value(after: "--window", in: tail) })
            guard let rawSize, let size = AgentVisionGeometry.parseSize(rawSize) else {
                err("roadie: window resize requires --size WxH (e.g. 1280x800)")
                return 64
            }
            let result = WindowCommandService(service: service).resize(windowID: targetID, size: size)
            return finish(result)
        case "reset":
            let result = WindowCommandService(service: service).reset()
            return finish(result)
        case "desktop":
            guard args.indices.contains(1), let id = Int(args[1]), id > 0 else {
                err("roadie: window desktop requires a positive id")
                return 64
            }
            let result = DesktopCommandService(service: service).assignActiveWindow(
                to: DesktopID(rawValue: id),
                follow: args.contains("--follow")
            )
            return finish(result)
        case "swap":
            return runDirectionalCommand(args.dropFirst().first, verb: "window swap") {
                WindowCommandService(service: service).move($0)
            }
        case "explain":
            return explainWindow(args.dropFirst().first)
        case "close":
            let targetID: WindowID?
            if let raw = args.dropFirst().first {
                guard let parsed = UInt32(raw) else {
                    err("roadie: window close expects an optional numeric window id")
                    return 64
                }
                targetID = WindowID(rawValue: parsed)
            } else {
                targetID = nil
            }
            let result = WindowCommandService(service: service).close(windowID: targetID)
            return finish(result)
        case "gather-app":
            let result = WindowCommandService(service: service).gatherApp()
            return finish(result)
        default:
            return usageError()
        }
    }

    private func runBookmarkCommand(_ args: [String]) throws -> Int32 {
        let command = WindowBookmarkCommandService(service: service, store: service.effectiveStageStore)
        switch args.first {
        case "set":
            guard let name = args.dropFirst().first else {
                err("roadie: bookmark set requires a name")
                return 64
            }
            let result = command.set(name)
            return finish(result)
        case "focus", "jump":
            guard let name = args.dropFirst().first else {
                err("roadie: bookmark focus requires a name")
                return 64
            }
            let result = command.focus(name)
            return finish(result)
        case "clear", "remove":
            guard let name = args.dropFirst().first else {
                err("roadie: bookmark clear requires a name")
                return 64
            }
            let result = command.clear(name)
            return finish(result)
        case "list":
            let result = command.list()
            out(result.message)
            return 0
        default:
            return usageError()
        }
    }

    private func runDesktopCommand(_ args: [String]) throws -> Int32 {
        switch args.first {
        case "list":
            let result = DesktopCommandService(service: service).list()
            out(result.message)
            return 0
        case "current":
            let result = DesktopCommandService(service: service).current()
            out(result.message)
            return 0
        case "label":
            guard let rawID = args.dropFirst().first, let id = Int(rawID), id > 0, !args.dropFirst(2).isEmpty else {
                err("roadie: desktop label requires a positive id and label")
                return 64
            }
            let result = DesktopCommandService(service: service).label(
                DesktopID(rawValue: id),
                as: args.dropFirst(2).joined(separator: " ")
            )
            return finish(result)
        case "focus":
            // Forme documentée « desktop focus N|prev|next|last|back|back-and-forth » : les mots-clés
            // reprennent les sous-commandes courtes (desktop next, desktop prev…).
            if let keyword = args.dropFirst().first, ["prev", "previous", "next", "last", "back", "back-and-forth"].contains(keyword) {
                return try runDesktopCommand([keyword == "previous" ? "prev" : keyword])
            }
            guard let rawID = args.dropFirst().first, let id = Int(rawID), id > 0 else {
                err("roadie: desktop focus requires N|prev|next|last|back|back-and-forth")
                return 64
            }
            let result = DesktopCommandService(service: service).focus(DesktopID(rawValue: id))
            return finish(result)
        case "prev", "previous":
            let result = DesktopCommandService(service: service).cycle(.prev)
            return finish(result)
        case "next":
            let result = DesktopCommandService(service: service).cycle(.next)
            return finish(result)
        case "last", "back":
            let result = DesktopCommandService(service: service).last()
            return finish(result)
        case "back-and-forth":
            let result = DesktopCommandService(service: service).backAndForth()
            return finish(result)
        case "summon":
            guard let rawID = args.dropFirst().first, let id = Int(rawID), id > 0 else {
                err("roadie: desktop summon requires a positive id")
                return 64
            }
            let result = DesktopCommandService(service: service).summon(DesktopID(rawValue: id))
            return finish(result)
        case "move":
            guard args.count == 3, let source = Int(args[1]), let target = Int(args[2]), source > 0, target > 0 else {
                err("roadie: desktop move requires N POSITION (positive numbers)")
                return 64
            }
            let result = DesktopCommandService(service: service).move(DesktopID(rawValue: source), to: DesktopID(rawValue: target))
            return finish(result)
        default:
            return usageError()
        }
    }

    private func runStageCommand(_ args: [String]) throws -> Int32 {
        switch args.first {
        case "list":
            let result = StageCommandService(service: service).list()
            out(result.message)
            return 0
        case "create":
            guard let stageID = args.dropFirst().first, !stageID.isEmpty else {
                err("roadie: stage create requires a stage id")
                return 64
            }
            let name = args.dropFirst(2).isEmpty ? nil : args.dropFirst(2).joined(separator: " ")
            let result = StageCommandService(service: service).create(stageID, name: name)
            return finish(result)
        case "rename":
            guard let stageID = args.dropFirst().first, !args.dropFirst(2).isEmpty else {
                err("roadie: stage rename requires a stage id and name")
                return 64
            }
            let result = StageCommandService(service: service).rename(stageID, to: args.dropFirst(2).joined(separator: " "))
            return finish(result)
        case "reorder":
            guard let stageID = args.dropFirst().first,
                  let rawPosition = args.dropFirst(2).first,
                  let position = Int(rawPosition), position > 0
            else {
                err("roadie: stage reorder requires a stage id and a positive numeric position")
                return 64
            }
            let result = StageCommandService(service: service).reorder(stageID, to: position)
            return finish(result)
        case "delete":
            guard let stageID = args.dropFirst().first else {
                err("roadie: stage delete requires a stage id")
                return 64
            }
            let result = StageCommandService(service: service).delete(stageID)
            return finish(result)
        case "prune-empty":
            let result = StageCommandService(service: service).pruneEmpty()
            return finish(result)
        case "mode":
            return try runModeCommand(args.dropFirst().first)
        case "switch":
            guard let stageID = args.dropFirst().first else {
                err("roadie: stage switch requires a stage id")
                return 64
            }
            let result = StageCommandService(service: service).switchTo(stageID)
            return finish(result)
        case "switch-position", "switch-pos":
            guard let rawPosition = args.dropFirst().first, let position = Int(rawPosition), position > 0 else {
                err("roadie: stage switch-position requires a positive position")
                return 64
            }
            let result = StageCommandService(service: service).switchToPosition(position)
            return finish(result)
        case "switch-visible":
            guard let rawDirection = args.dropFirst().first,
                  let direction = StageCycleDirection(rawValue: rawDirection)
            else {
                err("roadie: stage switch-visible requires prev|next")
                return 64
            }
            let result = StageCommandService(service: service).switchVisible(direction)
            return finish(result)
        case "assign":
            let options = try parseStageAssignOptions(Array(args.dropFirst()), positionalIsPosition: false)
            let commandService = StageCommandService(service: service)
            let result: StageCommandResult
            if let position = options.stagePosition {
                result = commandService.assignPosition(
                    position,
                    windowID: options.windowID,
                    displaySelector: options.displaySelector,
                    follow: options.follow,
                    createIfMissing: options.createIfMissing
                )
            } else if let stageID = options.stageID {
                result = commandService.assign(
                    stageID,
                    windowID: options.windowID,
                    displaySelector: options.displaySelector,
                    follow: options.follow
                )
            } else {
                err("roadie: stage assign requires a stage id or --stage-position N")
                return 64
            }
            return finish(result)
        case "assign-position", "assign-pos":
            let options = try parseStageAssignOptions(Array(args.dropFirst()), positionalIsPosition: true)
            guard let position = options.stagePosition, position > 0 else {
                err("roadie: stage assign-position requires a positive position")
                return 64
            }
            let result = StageCommandService(service: service).assignPosition(
                position,
                windowID: options.windowID,
                displaySelector: options.displaySelector,
                follow: options.follow,
                createIfMissing: options.createIfMissing
            )
            return finish(result)
        case "assign-empty":
            let result = StageCommandService(service: service).assignEmpty()
            return finish(result)
        case "summon":
            guard let rawWindowID = args.dropFirst().first, let windowID = Self.windowID(rawWindowID) else {
                err("roadie: stage summon requires a positive window id")
                return 64
            }
            let snapshot = service.snapshot()
            let state = service.effectiveStageStore.state()
            guard let activeDisplayID = state.activeDisplayID ?? snapshot.focusedWindowID.flatMap({ focusedID in
                snapshot.windows.first { $0.window.id == focusedID }?.scope?.displayID
            }) ?? snapshot.displays.first?.id else {
                err("roadie: stage summon: no active display")
                return 1
            }
            let result = StageCommandService(service: service).summon(windowID: windowID, displayID: activeDisplayID)
            return finish(result)
        case "move-to-display":
            guard let rawTarget = args.dropFirst().first else {
                err("roadie: stage move-to-display requires a display index or direction")
                return 64
            }
            let flags = Array(args.dropFirst(2))
            let allowedFlags: Set<String> = ["--follow", "--no-follow"]
            if let unknown = flags.first(where: { !allowedFlags.contains($0) }) {
                err("roadie: unknown stage move-to-display option \(unknown)")
                return 64
            }
            if flags.contains("--follow"), flags.contains("--no-follow") {
                err("roadie: stage move-to-display accepts only one of --follow or --no-follow")
                return 64
            }
            let followFocus: Bool? = flags.contains("--follow") ? true : (flags.contains("--no-follow") ? false : nil)
            let commandService = StageCommandService(service: service)
            let result: StageCommandResult
            if let index = Int(rawTarget), index > 0 {
                result = commandService.moveActiveStageToDisplay(index: index, followFocus: followFocus)
            } else if let direction = Direction(rawValue: rawTarget) {
                result = commandService.moveActiveStageToDisplay(direction: direction, followFocus: followFocus)
            } else {
                err("roadie: stage move-to-display requires a display index or left|right|up|down")
                return 64
            }
            return finish(result)
        case "prev":
            let result = StageCommandService(service: service).cycle(.prev)
            return finish(result)
        case "next":
            let result = StageCommandService(service: service).cycle(.next)
            return finish(result)
        case .some(let rawStageID):
            let result = StageCommandService(service: service).switchTo(rawStageID)
            return finish(result)
        case nil:
            return usageError()
        }
    }

    private func runEventSubscription(_ args: [String]) throws -> Int32 {
        guard streamSink != nil else {
            err("roadie: events subscribe runs only in a local terminal")
            return 64
        }
        let options = try parseEventSubscriptionOptions(args)
        let subscription = EventSubscriptionService()
        var cursor = subscription.start(options: options)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let correlationId = emitCommandEvent(
            type: "command.received",
            command: "events.subscribe",
            result: "received"
        )
        for event in subscription.initialEvents(snapshot: service.snapshot().automationSnapshot(), options: options) {
            if let data = try? encoder.encode(event),
               let line = String(data: data, encoding: .utf8) {
                out(line)
            }
        }
        emitCommandEvent(
            type: "command.applied",
            command: "events.subscribe",
            result: "streaming",
            correlationId: correlationId
        )
        flushStream()
        while true {
            let result = subscription.readAvailable(from: cursor, options: options)
            cursor = result.cursor
            for event in result.events {
                if let data = try? encoder.encode(event),
                   let line = String(data: data, encoding: .utf8) {
                    out(line)
                }
            }
            flushStream()
            Thread.sleep(forTimeInterval: 0.2)
        }
    }

    @discardableResult
    private func emitCommandEvent(type: String, command: String, result: String, correlationId: String = UUID().uuidString) -> String {
        EventLog().append(RoadieEventEnvelope(
            id: "cmd_\(UUID().uuidString)",
            type: type,
            scope: .command,
            subject: AutomationSubject(kind: "command", id: command),
            correlationId: correlationId,
            cause: .command,
            payload: [
                "command": .string(command),
                "result": .string(result)
            ]
        ))
        return correlationId
    }

    private func parseEventSubscriptionOptions(_ args: [String]) throws -> EventSubscriptionOptions {
        var fromNow = false
        var initialState = false
        var types = Set<String>()
        var scopes = Set<AutomationScope>()
        var index = 0
        while index < args.count {
            switch args[index] {
            case "--from-now":
                fromNow = true
                index += 1
            case "--initial-state":
                initialState = true
                index += 1
            case "--type":
                guard args.indices.contains(index + 1) else {
                    err("roadie: events subscribe --type requires a value")
                    throw CLIExit(code: 64)
                }
                types.insert(args[index + 1])
                index += 2
            case "--scope":
                guard args.indices.contains(index + 1) else {
                    err("roadie: events subscribe --scope requires a value")
                    throw CLIExit(code: 64)
                }
                scopes.insert(AutomationScope(rawValue: args[index + 1]))
                index += 2
            case let unknown:
                err("roadie: unknown events subscribe option \(unknown)")
                throw CLIExit(code: 64)
            }
        }
        return EventSubscriptionOptions(fromNow: fromNow, initialState: initialState, types: types, scopes: scopes)
    }

    private func runRulesCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first,
              ["validate", "list", "explain", "add-once", "list-once", "clear-once"].contains(verb)
        else {
            return usageError()
        }
        let options = try parseRulesOptions(Array(args.dropFirst()), allowPositionalRuleID: verb == "clear-once")
        let service = RulesCommandService(configPath: options.configPath)

        switch verb {
        case "validate":
            let report = service.validate()
            if options.json {
                try printCodableJSON(report)
            } else {
                out(TextFormatter.configValidation(report))
            }
            return report.hasErrors ? 1 : 0
        case "list":
            do {
                let rules = try service.list()
                if options.json {
                    try printCodableJSON(rules)
                } else {
                    out(TextFormatter.rules(rules))
                }
                return 0
            } catch {
                err("roadie: rules list failed: \(error)")
                return 1
            }
        case "explain":
            guard let app = options.app else {
                err("roadie: rules explain requires --app APP")
                return 64
            }
            let window = WindowSnapshot(
                id: WindowID(rawValue: 1),
                pid: 0,
                appName: app,
                bundleID: options.bundleID ?? "",
                title: options.title ?? "",
                frame: Rect(x: 0, y: 0, width: 1, height: 1),
                isOnScreen: true,
                isTileCandidate: true
            )
            let context = WindowRuleMatchContext(
                role: options.role,
                subrole: options.subrole,
                display: options.display,
                desktop: options.desktop,
                stage: options.stage,
                isFloating: options.isFloating,
                commandLine: options.commandLine
            )
            do {
                let explanation = try service.explain(window: window, context: context)
                if options.json {
                    try printCodableJSON(explanation)
                } else {
                    out(TextFormatter.ruleExplanation(explanation))
                }
                return explanation.matchedRuleID == nil ? 1 : 0
            } catch {
                err("roadie: rules explain failed: \(error)")
                return 1
            }
        case "add-once":
            let follow = options.follow ?? false
            var returnFocusWindowID: WindowID?
            var returnDisplayID: String?
            if !follow {
                let preSnapshot = self.service.snapshot(followFocus: false)
                let fallbackDisplayID = self.service.effectiveStageStore.state().activeDisplayID?.rawValue
                if let focusedID = preSnapshot.focusedWindowID {
                    returnFocusWindowID = focusedID
                    returnDisplayID = preSnapshot.windows.first(where: { $0.window.id == focusedID })?.scope?.displayID.rawValue
                        ?? fallbackDisplayID
                } else {
                    returnDisplayID = fallbackDisplayID
                }
            }
            let rule = OneShotWindowRule(
                app: options.app,
                bundleID: options.bundleID,
                titlePrefix: options.titlePrefix,
                commandRegex: options.commandRegex,
                pid: options.pid,
                display: options.display,
                desktop: options.desktop,
                stage: options.stage,
                stagePosition: options.stagePosition,
                follow: follow,
                returnFocusWindowID: returnFocusWindowID,
                returnDisplayID: returnDisplayID,
                ttlSeconds: options.ttl ?? 30
            )
            guard rule.isValid else {
                err("roadie: rules add-once requires a valid matcher (--app, --bundle-id, --title-prefix, --command-regex, --pid) and one destination (--display, --desktop, --stage, --stage-position)")
                return 64
            }
            _ = oneShotRules.add(rule)
            if options.json {
                try printCodableJSON(rule)
            } else {
                let ttlSeconds = max(1, Int(rule.expiresAt.timeIntervalSince(rule.createdAt).rounded()))
                out("rules add-once: id=\(rule.id) ttl=\(ttlSeconds)s follow=\(rule.follow)")
            }
            return 0
        case "list-once":
            let rules = oneShotRules.list()
            if options.json {
                try printCodableJSON(rules)
            } else if rules.isEmpty {
                out("rules list-once: no active one-shot rules")
            } else {
                var lines = ["ID\tAPP\tDISPLAY\tSTAGE\tFOLLOW\tEXPIRES_IN"]
                let now = Date()
                for rule in rules {
                    let matcher = rule.app ?? rule.bundleID ?? rule.titlePrefix ?? rule.pid.map { "pid:\($0)" } ?? "-"
                    let stageText = rule.stagePosition.map { "pos:\($0)" } ?? rule.stage ?? "-"
                    let remaining = max(0, Int(rule.expiresAt.timeIntervalSince(now).rounded()))
                    lines.append("\(rule.id)\t\(matcher)\t\(rule.display ?? "-")\t\(stageText)\t\(rule.follow)\t\(remaining)s")
                }
                out(lines.joined(separator: "\n"))
            }
            return 0
        case "clear-once":
            let removed = oneShotRules.clear(id: options.ruleID)
            if options.json {
                struct ClearResponse: Codable { let removed: Int }
                try printCodableJSON(ClearResponse(removed: removed))
            } else {
                out("rules clear-once: removed=\(removed)")
            }
            return 0
        default:
            return usageError()
        }
    }

    private func runGroupCommand(_ args: [String]) throws -> Int32 {
        let service = WindowGroupCommandService(service: self.service, store: self.service.effectiveStageStore)
        switch args.first {
        case "list":
            let result = service.list()
            out(result.message)
            return 0
        case "create":
            guard let id = args.dropFirst().first else {
                err("roadie: group create requires an id")
                return 64
            }
            let ids = args.dropFirst(2).compactMap(Self.windowID)
            let result = service.create(id: id, windowIDs: ids)
            return finish(result)
        case "add":
            guard let id = args.dropFirst().first,
                  let rawWindowID = args.dropFirst(2).first,
                  let windowID = Self.windowID(rawWindowID)
            else {
                err("roadie: group add requires GROUP_ID WINDOW_ID")
                return 64
            }
            let result = service.add(windowID: windowID, to: id)
            return finish(result)
        case "remove":
            guard let id = args.dropFirst().first,
                  let rawWindowID = args.dropFirst(2).first,
                  let windowID = Self.windowID(rawWindowID)
            else {
                err("roadie: group remove requires GROUP_ID WINDOW_ID")
                return 64
            }
            let result = service.remove(windowID: windowID, from: id)
            return finish(result)
        case "focus":
            guard let id = args.dropFirst().first,
                  let rawWindowID = args.dropFirst(2).first,
                  let windowID = Self.windowID(rawWindowID)
            else {
                err("roadie: group focus requires GROUP_ID WINDOW_ID")
                return 64
            }
            let result = service.focus(windowID: windowID, in: id)
            return finish(result)
        case "dissolve":
            guard let id = args.dropFirst().first else {
                err("roadie: group dissolve requires GROUP_ID")
                return 64
            }
            let result = service.dissolve(id: id)
            return finish(result)
        default:
            return usageError()
        }
    }

    private func runTargetsCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first else {
            return usageError()
        }
        let json = args.contains("--json")
        let options = parseTargetOptions(Array(args.dropFirst()))
        let targets = TargetHintService(service: service)

        switch verb {
        case "list":
            let report = targets.list(options)
            if json {
                try printCodableJSON(report)
            } else {
                out(TextFormatter.targets(report))
            }
            return report.error == nil || !report.targets.isEmpty ? 0 : 1
        case "pick":
            guard let query = positionalTargetArgument(Array(args.dropFirst())) else {
                err("roadie: targets pick requires QUERY_OR_LABEL")
                return 64
            }
            let action = value(after: "--action", in: args).flatMap(TargetActionVerb.init(rawValue:))
            let result = targets.pick(query, action: action, options: options)
            if json {
                try printCodableJSON(result)
            } else {
                out(TextFormatter.targetPick(result))
            }
            return result.error == nil ? 0 : 1
        case "inspect":
            guard service.effectiveConfig.experimental.targetMode.enabled else {
                let result = TargetActionResult(changed: false, message: "target_mode_disabled", error: "target_mode_disabled")
                if json {
                    try printCodableJSON(result)
                } else {
                    err("roadie: target_mode_disabled")
                }
                return 1
            }
            guard let targetValue = positionalTargetArgument(Array(args.dropFirst())) else {
                err("roadie: targets inspect requires TARGET_ID_OR_LABEL")
                return 64
            }
            switch TargetInspectionService(service: service).inspect(targetValue) {
            case .success(let inspection):
                if json {
                    try printCodableJSON(inspection)
                } else {
                    out(TextFormatter.targetInspection(inspection))
                }
                return 0
            case .failure(let error):
                let result = TargetActionResult(changed: false, message: error.description, error: error.description)
                if json {
                    try printCodableJSON(result)
                } else {
                    err("roadie: \(error.description)")
                }
                return 1
            }
        case "activate":
            guard let targetValue = positionalTargetArgument(Array(args.dropFirst())) else {
                err("roadie: targets activate requires TARGET_ID_OR_LABEL")
                return 64
            }
            let action = value(after: "--action", in: args).flatMap(TargetActionVerb.init(rawValue:))
            let result = targets.activate(targetValue, action: action)
            if json {
                try printCodableJSON(result)
            } else {
                out(result.message)
            }
            return result.error == nil ? 0 : 1
        case "show":
            let overlay = targets.overlayState(options: options, labelsOnly: args.contains("--labels-only"), visible: true)
            if args.contains("--visual") {
                let config = service.effectiveConfig.experimental.targetMode
                guard config.overlayEnabled else {
                    let result = TargetActionResult(changed: false, message: "target_overlay_disabled", error: "target_overlay_disabled")
                    if json {
                        try printCodableJSON(result)
                    } else {
                        err("roadie: target_overlay_disabled; set experimental.target_mode.overlay_enabled = true")
                    }
                    return 1
                }
                let duration = value(after: "--duration", in: args).flatMap(Double.init) ?? config.overlayDurationSeconds
                TargetOverlayPresenter.present(overlay, duration: duration, style: .labels(config))
                return 0
            }
            if json {
                try printCodableJSON(overlay)
            } else {
                out(TextFormatter.targetOverlay(overlay))
            }
            return 0
        case "interactive":
            var payload: [String: String] = [
                "source": options.source.rawValue,
                "max": String(options.maxResults),
                "includeHidden": String(options.includeHidden),
                "includeAppTargets": String(options.includeAppTargets)
            ]
            if let filter = options.filter {
                payload["filter"] = filter
            }
            if let duration = value(after: "--duration", in: args) {
                payload["duration"] = duration
            }
            if let action = value(after: "--action", in: args) {
                payload["action"] = action
            }
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "targets.interactive", arguments: payload), json: json)
        case "search":
            // SPEC-021 : même session que le raccourci global `search_hotkey`.
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "targets.search"), json: json)
        case "screen":
            // Session 133 : recherche à l'écran, sans la liste du lanceur (`screen_search_hotkey`).
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "targets.screen"), json: json)
        case "actions":
            // SPEC-075 : la barre ouverte aux verbes de la fenêtre active.
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "targets.actions"), json: json)
        case "hide":
            let result = targets.overlayState(options: options, labelsOnly: true, visible: false)
            if json {
                try printCodableJSON(result)
            } else {
                out(TextFormatter.targetOverlay(result))
            }
            return 0
        default:
            return usageError()
        }
    }

    private func parseTargetOptions(_ args: [String]) -> TargetQueryOptions {
        let source = value(after: "--source", in: args).flatMap(TargetSource.init(rawValue:)) ?? .roadie
        return TargetQueryOptions(
            source: source,
            filter: value(after: "--filter", in: args),
            maxResults: intValue(after: "--max", in: args, default: 120),
            includeHidden: args.contains("--include-hidden"),
            includeAppTargets: args.contains("--include-app-targets")
        )
    }

    private func positionalTargetArgument(_ args: [String]) -> String? {
        var index = 0
        while index < args.count {
            let item = args[index]
            if ["--json", "--include-hidden", "--include-app-targets", "--labels-only", "--visual"].contains(item) {
                index += 1
                continue
            }
            if ["--source", "--filter", "--max", "--action", "--duration"].contains(item) {
                index += 2
                continue
            }
            return item
        }
        return nil
    }

    private func runGridCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first else {
            return usageError()
        }
        let json = args.contains("--json")
        let grid = TargetGridService(service: service)
        let displayIndex = intValue(after: "--display", in: args, default: -1)
        let effectiveDisplay = displayIndex >= 0 ? displayIndex : nil
        let scope = value(after: "--scope", in: args).flatMap(TargetGridScope.init(rawValue:))
        let path = positionalGridArgument(Array(args.dropFirst()))

        switch verb {
        case "interactive":
            var payload: [String: String] = [:]
            if let path {
                payload["path"] = path
            }
            if let effectiveDisplay {
                payload["display"] = String(effectiveDisplay)
            }
            if let scope {
                payload["scope"] = scope.rawValue
            }
            if let duration = value(after: "--duration", in: args) {
                payload["duration"] = duration
            }
            return try queueTargetModeRuntimeCommand(TargetModeRuntimeCommand(name: "grid.interactive", arguments: payload), json: json)
        case "show":
            let parentPath = path ?? ""
            let report = grid.report(displayIndex: effectiveDisplay, parentPath: parentPath, scope: scope)
            if args.contains("--visual") {
                guard service.effectiveConfig.experimental.targetGrid.overlayEnabled else {
                    let result = TargetActionResult(changed: false, message: "target_grid_overlay_disabled", error: "target_grid_overlay_disabled")
                    if json { try printCodableJSON(result) } else { err("roadie: target_grid_overlay_disabled") }
                    return 1
                }
                let targetsReport = grid.targets(displayIndex: effectiveDisplay, parentPath: parentPath, scope: scope)
                let overlay = TargetOverlayState(visible: true, labelsOnly: true, report: targetsReport)
                let duration = value(after: "--duration", in: args).flatMap(Double.init) ?? service.effectiveConfig.experimental.targetMode.overlayDurationSeconds
                TargetOverlayPresenter.present(overlay, duration: duration, style: TargetOverlayStyle.grid(service.effectiveConfig.experimental.targetGrid))
                return 0
            }
            if json {
                try printCodableJSON(report)
            } else {
                out(TextFormatter.targetGrid(report))
            }
            return report.error == nil ? 0 : 1
        case "click", "double-click", "right-click", "move", "scroll-up", "scroll-down":
            guard let path else {
                err("roadie: grid \(verb) requires PATH")
                return 64
            }
            let action = TargetGridAction(rawValue: verb)!
            let result = grid.perform(action, path: path, displayIndex: effectiveDisplay, scope: scope)
            if json { try printCodableJSON(result) } else { out(result.message) }
            return result.error == nil ? 0 : 1
        case "drag":
            guard let from = path,
                  let to = value(after: "--to", in: args) ?? secondGridArgument(Array(args.dropFirst())) else {
                err("roadie: grid drag requires FROM TO")
                return 64
            }
            let result = grid.perform(.drag, path: from, to: to, displayIndex: effectiveDisplay, scope: scope)
            if json { try printCodableJSON(result) } else { out(result.message) }
            return result.error == nil ? 0 : 1
        default:
            return usageError()
        }
    }

    private func runRecordCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first else {
            return usageError()
        }
        let json = args.contains("--json")
        let recorder = TargetMacroService(service: service)
        switch verb {
        case "start":
            guard let name = positionalGridArgument(Array(args.dropFirst())) else {
                err("roadie: record start requires NAME")
                return 64
            }
            let duration = value(after: "--duration", in: args).flatMap(Double.init)
            let stopFilePath = value(after: "--stop-file", in: args)
            let result = recorder.record(name: name, duration: duration, stopFilePath: stopFilePath)
            if json { try printCodableJSON(result) } else { out(result.message) }
            return result.error == nil ? 0 : 1
        case "replay":
            guard let name = positionalGridArgument(Array(args.dropFirst())) else {
                err("roadie: record replay requires NAME")
                return 64
            }
            let result = recorder.replay(name)
            if json { try printCodableJSON(result) } else { out(result.message) }
            return result.error == nil ? 0 : 1
        case "list":
            let report = recorder.list()
            if json { try printCodableJSON(report) } else { out(TextFormatter.targetMacroList(report)) }
            return 0
        case "inspect":
            guard let name = positionalGridArgument(Array(args.dropFirst())) else {
                err("roadie: record inspect requires NAME")
                return 64
            }
            do {
                let recording = try recorder.inspect(name)
                if json { try printCodableJSON(recording) } else { out(TextFormatter.targetMacro(recording)) }
                return 0
            } catch {
                if json {
                    try printCodableJSON(TargetActionResult(changed: false, message: error.localizedDescription, error: "record_not_found"))
                } else {
                    err("roadie: record inspect failed: \(error.localizedDescription)")
                }
                return 1
            }
        case "delete":
            guard let name = positionalGridArgument(Array(args.dropFirst())) else {
                err("roadie: record delete requires NAME")
                return 64
            }
            do {
                let result = try recorder.delete(name)
                if json { try printCodableJSON(result) } else { out(result.message) }
                return 0
            } catch {
                if json {
                    try printCodableJSON(TargetActionResult(changed: false, message: error.localizedDescription, error: "record_delete_failed"))
                } else {
                    err("roadie: record delete failed: \(error.localizedDescription)")
                }
                return 1
            }
        default:
            return usageError()
        }
    }

    private func positionalGridArgument(_ args: [String]) -> String? {
        var index = 0
        while index < args.count {
            let item = args[index]
            if ["--json", "--visual"].contains(item) {
                index += 1
                continue
            }
            if ["--display", "--duration", "--to", "--stop-file", "--scope"].contains(item) {
                index += 2
                continue
            }
            return item
        }
        return nil
    }

    private func secondGridArgument(_ args: [String]) -> String? {
        var values: [String] = []
        var index = 0
        while index < args.count {
            let item = args[index]
            if ["--json", "--visual"].contains(item) {
                index += 1
                continue
            }
            if ["--display", "--duration", "--to", "--scope"].contains(item) {
                index += 2
                continue
            }
            values.append(item)
            index += 1
        }
        return values.dropFirst().first
    }

    private func runQueryCommand(_ args: [String]) throws -> Int32 {
        guard let name = args.first else {
            return usageError()
        }
        let result = AutomationQueryService(service: service).query(name)
        if case .object(let object) = result.data,
           object["error"] != nil {
            try printCodableJSON(result)
            return 64
        }
        try printCodableJSON(result)
        return 0
    }

    struct WindowDisplayOptions {
        var displaySelector: String
        var windowID: WindowID?
        var follow: Bool
    }

    private func parseWindowDisplayOptions(_ args: [String]) throws -> WindowDisplayOptions {
        var displaySelector: String?
        var windowID: WindowID?
        var followFlag: Bool?
        var index = 0
        while index < args.count {
            let arg = args[index]
            switch arg {
            case "--window":
                guard args.indices.contains(index + 1), let parsed = Self.windowID(args[index + 1]) else {
                    err("roadie: window display --window requires a positive numeric window id")
                    throw CLIExit(code: 64)
                }
                windowID = parsed
                index += 2
            case "--follow":
                if followFlag == false {
                    err("roadie: window display accepts only one of --follow or --no-follow")
                    throw CLIExit(code: 64)
                }
                followFlag = true
                index += 1
            case "--no-follow":
                if followFlag == true {
                    err("roadie: window display accepts only one of --follow or --no-follow")
                    throw CLIExit(code: 64)
                }
                followFlag = false
                index += 1
            default:
                if arg.hasPrefix("-") {
                    err("roadie: unknown window display option \(arg)")
                    throw CLIExit(code: 64)
                }
                if displaySelector != nil {
                    err("roadie: unexpected window display argument \(arg)")
                    throw CLIExit(code: 64)
                }
                displaySelector = arg
                index += 1
            }
        }
        guard let displaySelector, !displaySelector.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            err("roadie: window display requires an index, display UUID or name")
            throw CLIExit(code: 64)
        }
        return WindowDisplayOptions(
            displaySelector: displaySelector,
            windowID: windowID,
            follow: followFlag ?? true
        )
    }

    struct StageAssignOptions {
        var stageID: String?
        var stagePosition: Int?
        var windowID: WindowID?
        var displaySelector: String?
        var follow: Bool
        var createIfMissing: Bool = false
    }

    private func parseStageAssignOptions(_ args: [String], positionalIsPosition: Bool) throws -> StageAssignOptions {
        var stageID: String?
        var stagePosition: Int?
        var windowID: WindowID?
        var displaySelector: String?
        var followFlag: Bool?
        var createIfMissing = false
        var index = 0
        let verbName = positionalIsPosition ? "stage assign-position" : "stage assign"
        while index < args.count {
            let arg = args[index]
            switch arg {
            case "--window":
                guard args.indices.contains(index + 1), let parsed = Self.windowID(args[index + 1]) else {
                    err("roadie: \(verbName) --window requires a positive numeric window id")
                    throw CLIExit(code: 64)
                }
                windowID = parsed
                index += 2
            case "--display":
                guard args.indices.contains(index + 1), !args[index + 1].isEmpty else {
                    err("roadie: \(verbName) --display requires an index, display UUID or name")
                    throw CLIExit(code: 64)
                }
                displaySelector = args[index + 1]
                index += 2
            case "--stage-position":
                guard args.indices.contains(index + 1), let pos = Int(args[index + 1]), pos > 0 else {
                    err("roadie: \(verbName) --stage-position requires a positive integer")
                    throw CLIExit(code: 64)
                }
                stagePosition = pos
                index += 2
            case "--create":
                createIfMissing = true
                index += 1
            case "--follow":
                if followFlag == false {
                    err("roadie: \(verbName) accepts only one of --follow or --no-follow")
                    throw CLIExit(code: 64)
                }
                followFlag = true
                index += 1
            case "--no-follow":
                if followFlag == true {
                    err("roadie: \(verbName) accepts only one of --follow or --no-follow")
                    throw CLIExit(code: 64)
                }
                followFlag = false
                index += 1
            default:
                if arg.hasPrefix("-") {
                    err("roadie: unknown \(verbName) option \(arg)")
                    throw CLIExit(code: 64)
                }
                if positionalIsPosition {
                    guard stagePosition == nil, let pos = Int(arg), pos > 0 else {
                        err("roadie: \(verbName) requires a positive position")
                        throw CLIExit(code: 64)
                    }
                    stagePosition = pos
                } else {
                    guard stageID == nil else {
                        err("roadie: unexpected \(verbName) argument \(arg)")
                        throw CLIExit(code: 64)
                    }
                    stageID = arg
                }
                index += 1
            }
        }
        return StageAssignOptions(
            stageID: stageID,
            stagePosition: stagePosition,
            windowID: windowID,
            displaySelector: displaySelector,
            follow: followFlag ?? true,
            createIfMissing: createIfMissing
        )
    }

    struct RulesOptions {
        var json = false
        var configPath: String?
        var app: String?
        var bundleID: String?
        var title: String?
        var titlePrefix: String?
        var commandRegex: String?
        var commandLine: String?
        var pid: Int32?
        var role: String?
        var subrole: String?
        var display: String?
        var desktop: String?
        var stage: String?
        var stagePosition: Int?
        var isFloating: Bool?
        var follow: Bool?
        var ttl: TimeInterval?
        var ruleID: String?
    }

    private func parseRulesOptions(_ args: [String], allowPositionalRuleID: Bool = false) throws -> RulesOptions {
        var options = RulesOptions()
        var index = 0
        while index < args.count {
            switch args[index] {
            case "--json":
                options.json = true
                index += 1
            case "--config":
                options.configPath = try requiredRulesOption(args, index: index, name: "--config")
                index += 2
            case "--app":
                options.app = try requiredRulesOption(args, index: index, name: "--app")
                index += 2
            case "--bundle-id":
                options.bundleID = try requiredRulesOption(args, index: index, name: "--bundle-id")
                index += 2
            case "--title":
                options.title = try requiredRulesOption(args, index: index, name: "--title")
                index += 2
            case "--title-prefix":
                options.titlePrefix = try requiredRulesOption(args, index: index, name: "--title-prefix")
                index += 2
            case "--command-regex":
                options.commandRegex = try requiredRulesOption(args, index: index, name: "--command-regex")
                index += 2
            case "--command-line":
                options.commandLine = try requiredRulesOption(args, index: index, name: "--command-line")
                index += 2
            case "--pid":
                let raw = try requiredRulesOption(args, index: index, name: "--pid")
                guard let parsed = Int32(raw), parsed > 0 else {
                    err("roadie: rules --pid requires a positive integer")
                    throw CLIExit(code: 64)
                }
                options.pid = parsed
                index += 2
            case "--role":
                options.role = try requiredRulesOption(args, index: index, name: "--role")
                index += 2
            case "--subrole":
                options.subrole = try requiredRulesOption(args, index: index, name: "--subrole")
                index += 2
            case "--display":
                options.display = try requiredRulesOption(args, index: index, name: "--display")
                index += 2
            case "--desktop":
                options.desktop = try requiredRulesOption(args, index: index, name: "--desktop")
                index += 2
            case "--stage":
                options.stage = try requiredRulesOption(args, index: index, name: "--stage")
                index += 2
            case "--stage-position":
                let raw = try requiredRulesOption(args, index: index, name: "--stage-position")
                guard let parsed = Int(raw), parsed > 0 else {
                    err("roadie: rules --stage-position requires a positive integer")
                    throw CLIExit(code: 64)
                }
                options.stagePosition = parsed
                index += 2
            case "--follow":
                if options.follow == false {
                    err("roadie: rules accepts only one of --follow or --no-follow")
                    throw CLIExit(code: 64)
                }
                options.follow = true
                index += 1
            case "--no-follow":
                if options.follow == true {
                    err("roadie: rules accepts only one of --follow or --no-follow")
                    throw CLIExit(code: 64)
                }
                options.follow = false
                index += 1
            case "--ttl":
                let raw = try requiredRulesOption(args, index: index, name: "--ttl")
                guard let parsed = Double(raw), parsed > 0 else {
                    err("roadie: rules --ttl requires a positive number of seconds")
                    throw CLIExit(code: 64)
                }
                options.ttl = parsed
                index += 2
            case "--id":
                options.ruleID = try requiredRulesOption(args, index: index, name: "--id")
                index += 2
            case "--floating":
                options.isFloating = true
                index += 1
            case "--tiled":
                options.isFloating = false
                index += 1
            case let unknown:
                if allowPositionalRuleID, !unknown.hasPrefix("-"), options.ruleID == nil {
                    options.ruleID = unknown
                    index += 1
                    continue
                }
                err("roadie: unknown rules option \(unknown)")
                throw CLIExit(code: 64)
            }
        }
        return options
    }

    private func requiredRulesOption(_ args: [String], index: Int, name: String) throws -> String {
        guard args.indices.contains(index + 1) else {
            err("roadie: rules \(name) requires a value")
            throw CLIExit(code: 64)
        }
        return args[index + 1]
    }

    private func runModeCommand(_ rawMode: String?) throws -> Int32 {
        guard let rawMode, let parsed = WindowManagementMode(roadieValue: rawMode) else {
            err("roadie: mode requires bsp|spatialBsp|masterStack|tabbed|scrolling|float")
            return 64
        }
        // `mutableBsp` (et `yabai`) reste accepté comme alias de l'arbre (SPEC-017 A8).
        let mode: WindowManagementMode = parsed == .mutableBsp ? .spatialBsp : parsed
        let result = StageCommandService(service: service).setMode(mode)
        return finish(result)
    }

    /// `daemon restart` : relance le service launchd installé (T092, aucun chemin utilisateur).
    private func restartDaemon() -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/\(Self.launchdLabel)"]
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            err("roadie: failed to run launchctl: \(error)")
            return 1
        }
        if process.terminationStatus != 0 {
            err("roadie: launchctl kickstart failed (status \(process.terminationStatus)); is the \(Self.launchdLabel) LaunchAgent installed? see roadie doctor")
        }
        return process.terminationStatus
    }

    private func runTimerCommand(_ args: [String]) -> Int32 {
        guard let verb = args.first?.lowercased() else { return usageError() }
        let service = LauncherTimerService.shared
        switch verb {
        case "start":
            guard args.count >= 2, let seconds = LauncherTimerService.parseDurationSeconds(args[1]) else {
                return usageError()
            }
            let label = args.dropFirst(2).joined(separator: " ")
            let timer = service.start(seconds: seconds, label: label)
            out("timer started id=\(timer.id) duration=\(LauncherTimerService.formatDuration(timer.totalSeconds)) label=\(timer.label)")
            return 0
        case "pomodoro":
            let seconds: Int
            let labelParts: ArraySlice<String>
            if args.count >= 2, let parsed = LauncherTimerService.parseDurationSeconds(args[1]) {
                seconds = parsed
                labelParts = args.dropFirst(2)
            } else {
                seconds = 25 * 60
                labelParts = args.dropFirst(1)
            }
            let extra = labelParts.joined(separator: " ")
            let label = extra.isEmpty ? "Pomodoro" : "Pomodoro · \(extra)"
            let timer = service.start(seconds: seconds, label: label)
            out("timer started id=\(timer.id) duration=\(LauncherTimerService.formatDuration(timer.totalSeconds)) label=\(timer.label)")
            return 0
        case "status":
            let now = Date()
            let active = service.activeTimers()
            if active.isEmpty {
                out("timers: none")
            } else {
                for timer in active {
                    let rem = LauncherTimerService.formatDuration(timer.remainingSeconds(at: now))
                    out("timer id=\(timer.id) remaining=\(rem) label=\(timer.label)")
                }
            }
            return 0
        case "cancel":
            if let rawID = args.dropFirst().first {
                guard let id = Int(rawID) else { return usageError() }
                let cancelled = service.cancel(id: id)
                out("timer cancel id=\(id) cancelled=\(cancelled)")
                return cancelled ? 0 : 1
            }
            let count = service.cancelAll()
            out("timers cancelled=\(count)")
            return 0
        default:
            return usageError()
        }
    }

    private func runScratchpadCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first?.lowercased() else { return usageError() }
        let scratchpads = ScratchpadCommandService(service: service)
        switch verb {
        case "list":
            let entries = scratchpads.list()
            if args.contains("--json") {
                try printCodableJSON(entries)
            } else if entries.isEmpty {
                out(tr("aucun scratchpad", "no scratchpads"))
            } else {
                for entry in entries {
                    let state = entry.isVisible ? "visible" : "hidden"
                    out("\(entry.name)\twindow=\(entry.windowID.rawValue)\t\(state)\t\(entry.bundleID)\t\(entry.title)")
                }
            }
            return 0
        case "assign":
            var name: String?
            var windowID: WindowID?
            var idx = 1
            while idx < args.count {
                let arg = args[idx]
                if arg == "--window" {
                    guard idx + 1 < args.count, let parsed = Self.windowID(args[idx + 1]) else {
                        return usageError()
                    }
                    windowID = parsed
                    idx += 2
                } else if !arg.hasPrefix("--"), name == nil {
                    name = arg
                    idx += 1
                } else {
                    return usageError()
                }
            }
            return finish(scratchpads.assign(name: name, windowID: windowID))
        case "toggle", "show", "hide", "release":
            let rest = Array(args.dropFirst())
            guard rest.count <= 1, rest.first.map({ !$0.hasPrefix("--") }) ?? true else {
                return usageError()
            }
            let name = rest.first
            switch verb {
            case "toggle": return finish(scratchpads.toggle(name: name))
            case "show": return finish(scratchpads.show(name: name))
            case "hide": return finish(scratchpads.hide(name: name))
            default: return finish(scratchpads.release(name: name))
            }
        default:
            return usageError()
        }
    }

    private func runClipboardCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first?.lowercased() else { return usageError() }
        let store = ClipboardHistoryStore()
        let clipboardConfig = configReload.currentConfig().clipboard
        let json = args.contains("--json")
        switch verb {
        case "list":
            let limit = args.dropFirst().first(where: { !$0.hasPrefix("--") }).flatMap(Int.init) ?? 20
            guard limit > 0 else { return usageError() }
            let entries = store
                .pruneIfNeeded(maxItems: clipboardConfig.maxItems, retentionDays: clipboardConfig.retentionDays)
                .search("", limit: limit)
            if json {
                try printCodableJSON(entries)
            } else if entries.isEmpty {
                out(tr("historique presse-papiers vide", "clipboard history empty"))
            } else {
                for entry in entries {
                    let pin = entry.pinned ? "pinned" : "normal"
                    out("\(entry.id.prefix(8))\t\(pin)\t\(entry.preview(maxLength: 80))")
                }
            }
            return 0
        case "search":
            let queryParts = args.dropFirst().filter { $0 != "--json" }
            guard !queryParts.isEmpty else { return usageError() }
            let entries = store
                .pruneIfNeeded(maxItems: clipboardConfig.maxItems, retentionDays: clipboardConfig.retentionDays)
                .search(queryParts.joined(separator: " "), limit: 30)
            if json {
                try printCodableJSON(entries)
            } else if entries.isEmpty {
                out(tr("aucune entrée correspondante", "no matching clipboard entry"))
            } else {
                for entry in entries {
                    let pin = entry.pinned ? "pinned" : "normal"
                    out("\(entry.id.prefix(8))\t\(pin)\t\(entry.preview(maxLength: 80))")
                }
            }
            return 0
        case "copy":
            guard let id = args.dropFirst().first, !id.hasPrefix("--") else { return usageError() }
            guard let entry = store.load().entry(matching: id) else {
                err(tr("clipboard: entrée introuvable : \(id)", "clipboard: entry not found: \(id)"))
                return 1
            }
            guard ClipboardMonitor.copyToPasteboard(entry.text) else {
                err("clipboard: failed to write pasteboard")
                return 1
            }
            out("clipboard copied id=\(entry.id.prefix(8))")
            return 0
        case "pin":
            guard let id = args.dropFirst().first, !id.hasPrefix("--") else { return usageError() }
            guard let updated = try store.mutateChecked({ $0.togglePin(idOrPrefix: id) }) else {
                err(tr("clipboard: entrée introuvable : \(id)", "clipboard: entry not found: \(id)"))
                return 1
            }
            out("clipboard id=\(updated.id.prefix(8)) pinned=\(updated.pinned)")
            return 0
        case "delete":
            guard let id = args.dropFirst().first, !id.hasPrefix("--") else { return usageError() }
            let deleted = try store.mutateChecked { $0.delete(idOrPrefix: id) }
            guard deleted else {
                err(tr("clipboard: entrée introuvable : \(id)", "clipboard: entry not found: \(id)"))
                return 1
            }
            out("clipboard deleted id=\(id)")
            return 0
        case "clear":
            let includePinned = args.contains("--all")
            let removed = try store.mutateChecked { $0.clear(includePinned: includePinned) }
            out("clipboard cleared count=\(removed)")
            return 0
        default:
            return usageError()
        }
    }

    private func runSnippetCommand(_ args: [String]) throws -> Int32 {
        guard let verb = args.first?.lowercased() else { return usageError() }
        let config = configReload.currentConfig()
        let json = args.contains("--json")
        switch verb {
        case "list":
            let items = config.snippets.items
            if json {
                try printCodableJSON(items)
            } else if items.isEmpty {
                out(tr("aucun snippet configuré", "no snippets configured"))
            } else {
                for item in items {
                    let preview = item.body.replacingOccurrences(of: "\n", with: " ").prefix(60)
                    out("\(item.keyword)\t\(item.title)\t\(preview)")
                }
            }
            return 0
        case "expand":
            guard config.snippets.enabled else {
                err("snippet: disabled in configuration")
                return 1
            }
            guard let keyword = args.dropFirst().first, !keyword.hasPrefix("--") else { return usageError() }
            guard let item = SnippetsService.find(keyword: keyword, in: config.snippets.items) else {
                err(tr("snippet introuvable : \(keyword)", "snippet not found: \(keyword)"))
                return 1
            }
            let clipText = ClipboardMonitor.readPlainTextIfSafe()
            let expanded = SnippetsService.expand(item.body, clipboardText: clipText)
            if args.contains("--copy") {
                _ = ClipboardMonitor.copyToPasteboard(expanded.text)
            }
            if json {
                struct ExpandPayload: Encodable {
                    let keyword: String
                    let text: String
                    let cursorOffsetFromEnd: Int?
                }
                try printCodableJSON(ExpandPayload(
                    keyword: item.keyword,
                    text: expanded.text,
                    cursorOffsetFromEnd: expanded.cursorOffsetFromEnd
                ))
            } else {
                out(expanded.text)
            }
            return 0
        default:
            return usageError()
        }
    }
}

/// Lecture du statut daemon : vivant si le pid existe et si le statut a moins de 90 s.
public struct DaemonStatusReading: Equatable, Sendable {
    public var status: DaemonStatus?
    /// `running`, `no_status`, `pid_not_alive` ou `status_stale`.
    public var state: String

    public var isRunning: Bool { state == "running" }

    public init(status: DaemonStatus?, state: String) {
        self.status = status
        self.state = state
    }

    public static func read(
        path: String = DaemonStatus.defaultPath,
        now: Date = Date(),
        isAlive: (Int32) -> Bool = ProcessLiveness.isAlive
    ) -> DaemonStatusReading {
        guard let status = DaemonStatus.load(from: path) else {
            return DaemonStatusReading(status: nil, state: "no_status")
        }
        guard isAlive(status.pid) else {
            return DaemonStatusReading(status: status, state: "pid_not_alive")
        }
        guard now.timeIntervalSince(status.updatedAt) <= DaemonStatus.staleAfter else {
            return DaemonStatusReading(status: status, state: "status_stale")
        }
        return DaemonStatusReading(status: status, state: "running")
    }
}
