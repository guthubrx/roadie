import Foundation

/// Mode recherche du mode lettres (SPEC-021), à la manière de Homerow : logique pure, sans écran.
/// La session interactive transmet les touches et dessine `matches`, `highlighted` et `properties`.
public struct TargetSearchModel: Equatable, Sendable {
    /// Délai pour reconnaître deux Retour comme un double-clic : le premier est différé d'autant.
    public static let doubleReturnInterval: TimeInterval = 0.35
    /// Cibles gardées au plus ; les étiquettes de cette réserve sont données dans l'ordre d'arrivée.
    /// Dimensionné pour couvrir plusieurs fenêtres denses en AX + OCR Vision multi-écrans sans tronquer
    /// les fenêtres arrivant en 2e ou 3e position (Spec 169).
    public static let maxTargets = 2500

    /// Triées par rang ; à rang égal, par ordre d'arrivée.
    public private(set) var targets: [RoadieTarget] = []
    private var ranks: [Int] = []
    // Même ordre que targets ; cache borné à maxTargets, sans ambiguïté d'identifiants répétés.
    private var searchTexts: [SearchText] = []
    private struct SearchText: Equatable, Sendable {
        let match: String
        let title: String
        let children: String
        /// Session 134 : lettres et empreinte du texte, pour les fautes de frappe.
        let characters: [Character]
        let letters: UInt64
        init(_ target: RoadieTarget) {
            match = TargetSearchModel.compact(target.matchText + " " + (target.searchText ?? ""))
            title = TargetSearchModel.compact(target.title)
            children = TargetSearchModel.compact(target.searchText ?? "")
            characters = Array(match)
            letters = LauncherMatch.letters(characters)
        }
    }
    private let labelPool: [String]
    /// Étiquettes d'une lettre (A, S, D…) : données aux résultats quand il y en a au plus autant.
    private let shortLabels: [String]
    private var labelsUsed = 0
    public private(set) var query = ""
    public private(set) var matches: [RoadieTarget]
    /// Fautes de frappe rattrapées au plus (session 134, `typo_max_errors`) ; 0 : correspondance exacte seule.
    public var typoMaxErrors = 0
    /// Vrai quand `matches` vient des fautes rattrapées : aucune correspondance exacte.
    public private(set) var corrected = false
    public private(set) var highlightedIndex: Int?
    /// Propriétés de la cible mise en avant, affichées après `?` jusqu'à la frappe suivante.
    public private(set) var properties: String?
    private var labelBuffer = ""
    private var pendingReturnAt: Date?

    public init(targets: [RoadieTarget], alphabet: String = "asdfghjkl", rank: (RoadieTarget) -> Int = { _ in 0 }) {
        labelPool = TargetHintService.labels(count: Self.maxTargets, alphabet: alphabet)
        shortLabels = labelPool.filter { $0.count == 1 }
        matches = []
        append(targets, rank: rank)
    }

    /// Cibles d'une fenêtre lue pendant la saisie (SPEC-021, barre immédiate). Chaque cible reçoit
    /// une étiquette à son arrivée et la garde : rien ne bouge sous les yeux. Rang plus petit d'abord,
    /// ordre d'arrivée à rang égal. La cible mise en avant le reste si elle correspond encore.
    /// Complexité : O(n + b log b), n cibles présentes, b cibles reçues.
    public mutating func append(_ batch: [RoadieTarget], rank: (RoadieTarget) -> Int) {
        let room = Self.maxTargets - targets.count
        guard room > 0, !batch.isEmpty else { return }
        let incoming = batch.prefix(room).enumerated()
            .map { offset, target -> (rank: Int, offset: Int, target: RoadieTarget) in
                var labeled = target
                labeled.label = labelPool[labelsUsed + offset]
                return (rank(target), offset, labeled)
            }
            .sorted { ($0.rank, $0.offset) < ($1.rank, $1.offset) }
        labelsUsed += incoming.count
        // Fusion de deux suites triées ; à rang égal, la cible déjà présente reste devant.
        var mergedTargets: [RoadieTarget] = []
        var mergedRanks: [Int] = []
        var mergedTexts: [SearchText] = []
        mergedTargets.reserveCapacity(targets.count + incoming.count)
        var old = 0
        for item in incoming {
            while old < targets.count, ranks[old] <= item.rank {
                mergedTargets.append(targets[old])
                mergedRanks.append(ranks[old])
                mergedTexts.append(searchTexts[old])
                old += 1
            }
            mergedTargets.append(item.target)
            mergedRanks.append(item.rank)
            mergedTexts.append(SearchText(item.target))
        }
        mergedTargets.append(contentsOf: targets[old...])
        mergedRanks.append(contentsOf: ranks[old...])
        mergedTexts.append(contentsOf: searchTexts[old...])
        searchTexts = mergedTexts
        targets = mergedTargets
        ranks = mergedRanks

        let highlightedID = highlighted?.id
        (matches, corrected) = found()
        matches = shortened(matches)
        highlightedIndex = matches.firstIndex { $0.id == highlightedID } ?? (query.isEmpty || matches.isEmpty ? nil : 0)
    }

    /// Retour seul en attente d'un éventuel second Retour : les autres touches sont ignorées.
    public var isAwaitingSecondReturn: Bool { pendingReturnAt != nil }

    /// Saisie commençant par `/` : les touches vont à la boîte de commandes (SPEC-023). Seul le `/`
    /// d'une requête vide y mène : après du texte, `type` l'ignore, comme avant (FR-010).
    public var isCommandMode: Bool { query.hasPrefix("/") }

    /// Échap ou fermeture : l'action différée est abandonnée.
    public mutating func cancelPendingReturn() { pendingReturnAt = nil }

    public var highlighted: RoadieTarget? {
        highlightedIndex.map { matches[$0] }
    }

    public mutating func type(_ text: String) {
        // Le tap ne transmet `/` que sur une requête vide ; une frappe rapide peut le devancer.
        if text == "/" && !query.isEmpty { return }
        properties = nil
        if text == "?" {
            properties = highlighted.map(Self.describe)
            return
        }
        query += text
        refresh()
    }

    public mutating func deleteBackward() {
        properties = nil
        guard !query.isEmpty else { return }
        query.removeLast()
        refresh()
    }

    /// Édition native de la requête complète, sans transformer les majuscules en labels. O(n + l).
    public mutating func replaceQuery(_ text: String) {
        guard query != text else { return }
        properties = nil
        query = text
        refresh()
    }

    public mutating func next() {
        guard let index = highlightedIndex else { return }
        highlightedIndex = (index + 1) % matches.count
    }

    public mutating func previous() {
        guard let index = highlightedIndex else { return }
        highlightedIndex = (index - 1 + matches.count) % matches.count
    }

    /// Tab complète le titre sélectionné sans effectuer son action. Un titre de commande ne doit
    /// pas faire changer de mode. O(n), comme une frappe ; conserve la cible après le filtrage.
    public mutating func completeHighlighted() {
        guard let target = highlighted else { return }
        let title = target.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        let completed = title.hasPrefix("/") ? " " + title : title
        // Certaines cibles ont un texte de recherche personnalisé : ne pas perdre la sélection.
        guard !Self.matches([target], query: completed).isEmpty else { return }
        properties = nil
        // Comme la saisie manuelle : l'espace initial cherche un titre « /… » sans lancer de commande.
        query = completed
        refresh()
        highlightedIndex = matches.firstIndex { $0.id == target.id }
    }

    /// Ligne choisie dans la liste du lanceur (SPEC-073) : met en avant cette cible, ou aucune cible
    /// quand la ligne est une application (rien à l'écran ne doit sembler sélectionné). O(n).
    public mutating func highlight(targetID: String?) {
        pendingReturnAt = nil
        highlightedIndex = targetID.flatMap { id in matches.firstIndex { $0.id == id } }
    }

    /// Tab complète ; les autres touches de navigation gardent leur rôle. Sans action ni clic.
    mutating func handleNavigation(_ input: SearchKeyInput) {
        switch input.kind {
        case .next:
            if input.navigationSource == .tab { completeHighlighted() }
            else { next() }
        case .previous:
            previous()
        default:
            break
        }
    }

    /// Maj + label : met en avant la correspondance dont le label vaut les caractères tapés.
    /// Faux si aucun label ne commence ainsi (la saisie du label repart de zéro).
    public mutating func typeLabel(_ character: String) -> Bool {
        // Barre vide : aucune étiquette n'est affichée.
        guard !query.isEmpty else { return false }
        let candidate = labelBuffer + character.uppercased()
        let labels = matches.map { $0.label.uppercased() }
        guard labels.contains(where: { $0.hasPrefix(candidate) }) else {
            labelBuffer = ""
            return false
        }
        labelBuffer = candidate
        if let index = labels.firstIndex(of: candidate) {
            highlightedIndex = index
        }
        return true
    }

    /// Recherche à l'écran (session 134) : Maj + étiquette complète vaut un clic simple sur sa cible (l'action
    /// par défaut pour une cible Roadie). nil tant que l'étiquette n'est pas complète ou ne mène à rien. O(m).
    public mutating func chooseLabel(_ character: String) -> TargetActionVerb? {
        guard typeLabel(character), let target = highlighted, target.label.uppercased() == labelBuffer else { return nil }
        pendingReturnAt = nil
        return Self.verb(.click, for: target)
    }

    /// Retour : Maj = clic droit, Cmd = Cmd-clic, immédiats. Retour seul est différé de
    /// `doubleReturnInterval` : un second Retour dans ce délai donne un double-clic (nil sinon,
    /// la session appelle `pendingReturn` à l'échéance). Cible Roadie : son action par défaut.
    public mutating func pressReturn(shift: Bool, command: Bool, at now: Date) -> TargetActionVerb? {
        guard let target = highlighted else { return nil }
        if shift || command {
            pendingReturnAt = nil
            return Self.verb(shift ? .rightClick : .commandClick, for: target)
        }
        if let first = pendingReturnAt, now.timeIntervalSince(first) < Self.doubleReturnInterval {
            pendingReturnAt = nil
            return Self.verb(.doubleClick, for: target)
        }
        pendingReturnAt = now
        return nil
    }

    /// Retour seul arrivé à échéance sans second Retour : clic simple.
    public mutating func pendingReturn(at now: Date) -> TargetActionVerb? {
        guard let first = pendingReturnAt, now.timeIntervalSince(first) >= Self.doubleReturnInterval,
              let target = highlighted
        else { return nil }
        pendingReturnAt = nil
        return Self.verb(.click, for: target)
    }

    /// Complexité : O(n) par frappe, n cibles de la session (≤ max_targets + cibles Roadie).
    public static func matches(_ targets: [RoadieTarget], query: String) -> [RoadieTarget] {
        matches(targets, texts: targets.map(SearchText.init), query: query)
    }

    private static func matches(_ targets: [RoadieTarget], texts: [SearchText], query: String) -> [RoadieTarget] {
        let needle = compact(query)
        guard !needle.isEmpty, needle != "*", needle != ";" else { return targets }
        var leading: [RoadieTarget] = []
        var other: [RoadieTarget] = []
        for (target, text) in zip(targets, texts) where text.match.contains(needle) {
            if text.title.hasPrefix(needle) || text.children.hasPrefix(needle) { leading.append(target) }
            else { other.append(target) }
        }
        return leading + other
    }

    /// Correspondances exactes ; sans aucune, celles à peu de fautes de frappe près (session 134), les moins
    /// fautives d'abord, puis dans l'ordre des cibles. O(n) exact, O(n × q × t) approché.
    private func found() -> (matches: [RoadieTarget], corrected: Bool) {
        let exact = Self.matches(targets, texts: searchTexts, query: query)
        let needle = Array(Self.compact(query))
        let allowed = TypoMatch.allowedErrors(forLength: needle.count, max: typoMaxErrors)
        guard exact.isEmpty, allowed > 0 else { return (exact, false) }
        let wanted = LauncherMatch.letters(needle)
        let close = zip(targets, searchTexts).enumerated().compactMap { index, pair -> (errors: Int, index: Int, target: RoadieTarget)? in
            TypoMatch.distance(needle, in: pair.1.characters, maxErrors: allowed, queryLetters: wanted, textLetters: pair.1.letters)
                .map { ($0, index, pair.0) }
        }
        return (close.sorted { ($0.errors, $0.index) < ($1.errors, $1.index) }.map(\.target), !close.isEmpty)
    }

    /// Casse, accents et espaces ignorés (« watchlater » trouve « Watch Later »).
    static func compact(_ value: String) -> String {
        TargetHintService.normalized(value).replacingOccurrences(of: " ", with: "")
    }

    private mutating func refresh() {
        labelBuffer = ""
        pendingReturnAt = nil
        (matches, corrected) = found()
        matches = shortened(matches)
        // Barre vide : aucune étiquette affichée, donc rien à valider.
        highlightedIndex = query.isEmpty || matches.isEmpty ? nil : 0
    }

    /// Les résultats portent les étiquettes d'une lettre : assez peu nombreux pour être tous encadrés.
    public var hasShortLabels: Bool { !query.isEmpty && matches.count <= shortLabels.count }

    /// Peu de résultats (au plus un par lettre de l'alphabet) : étiquettes A, S, D… dans l'ordre
    /// affiché, pour choisir par Maj + une seule lettre. Les cibles gardent leur étiquette d'origine.
    private func shortened(_ found: [RoadieTarget]) -> [RoadieTarget] {
        guard !query.isEmpty, found.count <= shortLabels.count else { return found }
        return found.enumerated().map { index, target in
            var short = target
            short.label = shortLabels[index]
            return short
        }
    }

    private static func verb(_ wanted: TargetActionVerb, for target: RoadieTarget) -> TargetActionVerb? {
        if target.source == .app { return wanted }
        return target.actions.first
    }

    private static func describe(_ target: RoadieTarget) -> String {
        [target.label, target.kind.rawValue, target.title, target.subtitle, target.searchText ?? "", target.id]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}
