import Foundation

/// What the person added to the library.
public enum SourceKind: String, Codable, Sendable {
    /// A folder with game/ in it, or one level down.
    case folder
    /// A Mac build: Game.app with Contents/Resources/autorun/game.
    case app
    /// A zip RenChan unpacked into its own folder.
    case zip
}

/// One game in the library. Paths are plain strings so library.json reads well.
public struct Game: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    /// The folder, .app or zip the person added. Never written to.
    public var sourcePath: String
    public var kind: SourceKind
    /// The folder that holds game/: inside the source, or the unpacked zip.
    public var basePath: String
    public var version: RenPyVersion?
    public var pythonLine: PythonLine?
    public var versionSource: VersionSource?
    /// config.save_directory, the folder under ~/Library/RenPy.
    public var saveDirectory: String?
    public var added: Date
    public var lastPlayed: Date?
    /// A runtime picked by hand after a failure ("7.4.11"); nil uses RuntimeCatalog's choice.
    public var runtimeOverride: String?
    /// Seconds the game has run from RenChan, summed over every session (S-009).
    public var playtime: TimeInterval = 0
    /// The VNDB entry this game is linked to (S-010).
    public var vndb: VNDBInfo?
    /// The person chose the cover; refreshing from VNDB keeps it.
    public var customCover = false
    /// The person's own: status, 1 to 5 stars, labels, notes (S-011).
    public var status: PlayStatus = .notStarted
    public var rating: Int?
    public var labels: [String] = []
    public var notes = ""
    /// The screen filter it plays with (S-014).
    public var filter: FilterSetting?
    /// Its mods, in load order (S-017, S-018).
    public var mods: [ModUse] = []
    /// Saves were backed up before the first modded launch (S-020).
    public var backedUpBeforeMods = false
    /// PDF or text walkthroughs kept with the game (S-032).
    public var walkthroughs: [Walkthrough] = []
    /// Ren'Py's console and fast skip (S-022).
    public var devTools = DevTools()
    /// What happened the last times it was played, newest first (S-027).
    public var runs: [RunRecord] = []
    /// The game's own version, such as "0.9" (S-033).
    public var gameVersion: String?
    /// The itch.io page or F95zone thread watched for new versions (S-033).
    public var watch: UpdateWatch?
    /// The translation it starts in, a folder under game/tl such as "french"; nil keeps the game's own choice (S-039).
    public var language: String?
    /// Variables pinned to the top of the Saves window, such as money or affection (save and persistent names).
    public var pinnedVariables: [String] = []
    /// Details from itch.io, Steam or a linked F95zone thread, for games VNDB doesn't know (S-043).
    public var info: GameInfo?
    /// When RenChan last looked the game up and tidied its title and cover; nil for one it never did (S-043).
    public var infoChecked: Date?
    /// The game's own walkthrough switch, such as Desirium's `walkthrough`; nil when its scripts have none (S-044).
    public var walkthroughSwitch: String?
    /// The walkthrough mods the game's F95zone thread links to, from the last time RenChan read it (S-047).
    public var threadMods: ThreadModsCheck?
    /// The files the scripts were last read from (base folder and version), so an update reads them again.
    public var scriptsChecked: String?
    /// What scriptsChecked holds once the current files were read.
    public var scriptsStamp: String { "\(basePath)|\(gameVersion ?? "")" }
    /// The F95zone thread RenChan may read for mods: the watched one, else the one its details came from.
    public var f95Thread: URL? {
        if let watch, watch.site == .f95zone { return watch.url }
        return info?.source == .f95zone ? info?.pageURL : nil
    }
    /// A newer version on the watched page, if any.
    public var newVersion: String? { watch?.news(installed: gameVersion) }
    /// Who made it, from VNDB or the other page.
    public var developer: String? { vndb?.developer ?? info?.developer }
    /// The page's tags and genres.
    public var tags: [String] { info?.tags ?? [] }
    public var hasModsOn: Bool { mods.contains(where: \.enabled) }

    public init(id: UUID = UUID(), title: String, sourcePath: String, kind: SourceKind, basePath: String,
                version: RenPyVersion? = nil, pythonLine: PythonLine? = nil, versionSource: VersionSource? = nil,
                saveDirectory: String? = nil, added: Date = .now, lastPlayed: Date? = nil, runtimeOverride: String? = nil) {
        self.id = id
        self.title = title
        self.sourcePath = sourcePath
        self.kind = kind
        self.basePath = basePath
        self.version = version
        self.pythonLine = pythonLine
        self.versionSource = versionSource
        self.saveDirectory = saveDirectory
        self.added = added
        self.lastPlayed = lastPlayed
        self.runtimeOverride = runtimeOverride
    }

    public init(from decoder: any Decoder) throws {
        // Fields added after 0.1.0 have defaults, so an older library.json still opens.
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        sourcePath = try c.decode(String.self, forKey: .sourcePath)
        kind = try c.decode(SourceKind.self, forKey: .kind)
        basePath = try c.decode(String.self, forKey: .basePath)
        version = try c.decodeIfPresent(RenPyVersion.self, forKey: .version)
        pythonLine = try c.decodeIfPresent(PythonLine.self, forKey: .pythonLine)
        versionSource = try c.decodeIfPresent(VersionSource.self, forKey: .versionSource)
        saveDirectory = try c.decodeIfPresent(String.self, forKey: .saveDirectory)
        added = try c.decode(Date.self, forKey: .added)
        lastPlayed = try c.decodeIfPresent(Date.self, forKey: .lastPlayed)
        runtimeOverride = try c.decodeIfPresent(String.self, forKey: .runtimeOverride)
        playtime = try c.decodeIfPresent(TimeInterval.self, forKey: .playtime) ?? 0
        vndb = try c.decodeIfPresent(VNDBInfo.self, forKey: .vndb)
        customCover = try c.decodeIfPresent(Bool.self, forKey: .customCover) ?? false
        // A game played before statuses existed is being played.
        status = try c.decodeIfPresent(PlayStatus.self, forKey: .status) ?? (lastPlayed == nil ? .notStarted : .playing)
        rating = try c.decodeIfPresent(Int.self, forKey: .rating)
        labels = try c.decodeIfPresent([String].self, forKey: .labels) ?? []
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        filter = try c.decodeIfPresent(FilterSetting.self, forKey: .filter)
        mods = try c.decodeIfPresent([ModUse].self, forKey: .mods) ?? []
        backedUpBeforeMods = try c.decodeIfPresent(Bool.self, forKey: .backedUpBeforeMods) ?? false
        walkthroughs = try c.decodeIfPresent([Walkthrough].self, forKey: .walkthroughs) ?? []
        devTools = try c.decodeIfPresent(DevTools.self, forKey: .devTools) ?? DevTools()
        runs = try c.decodeIfPresent([RunRecord].self, forKey: .runs) ?? []
        gameVersion = try c.decodeIfPresent(String.self, forKey: .gameVersion)
        watch = try c.decodeIfPresent(UpdateWatch.self, forKey: .watch)
        language = try c.decodeIfPresent(String.self, forKey: .language)
        pinnedVariables = try c.decodeIfPresent([String].self, forKey: .pinnedVariables) ?? []
        info = try c.decodeIfPresent(GameInfo.self, forKey: .info)
        infoChecked = try c.decodeIfPresent(Date.self, forKey: .infoChecked)
        walkthroughSwitch = try c.decodeIfPresent(String.self, forKey: .walkthroughSwitch)
        scriptsChecked = try c.decodeIfPresent(String.self, forKey: .scriptsChecked)
        threadMods = try c.decodeIfPresent(ThreadModsCheck.self, forKey: .threadMods)
    }

    public var baseURL: URL { URL(fileURLWithPath: basePath, isDirectory: true) }
    public var sourceURL: URL { URL(fileURLWithPath: sourcePath) }
}
