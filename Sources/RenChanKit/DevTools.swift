import Foundation

/// Ren'Py's own developer tools, per game (S-022): the console (Shift+O) and fast skipping (>), and the
/// walkthrough some games have built in, kept on.
public struct DevTools: Codable, Hashable, Sendable {
    public var console = false
    public var fastSkip = false
    /// Keeps on the game's own walkthrough switch, such as Desirium's `walkthrough`, which shows hints beside choices.
    public var walkthrough = false
    public var isOn: Bool { console || fastSkip || walkthrough }

    public init(console: Bool = false, fastSkip: Bool = false, walkthrough: Bool = false) {
        self.console = console
        self.fastSkip = fastSkip
        self.walkthrough = walkthrough
    }

    private enum CodingKeys: String, CodingKey { case console, fastSkip, walkthrough }

    /// Libraries saved before a tool was added leave its key out.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        console = try c.decodeIfPresent(Bool.self, forKey: .console) ?? false
        fastSkip = try c.decodeIfPresent(Bool.self, forKey: .fastSkip) ?? false
        walkthrough = try c.decodeIfPresent(Bool.self, forKey: .walkthrough) ?? false
    }
}

/// Writes RenChan's developer-tools file into the copy before a launch, or takes it out.
public enum DevToolsLoader {
    public static let fileName = "zz_renchan_devtools.rpy"

    public static func install(_ tools: DevTools, copy: URL) throws {
        guard tools.isOn else { return CopyScript.remove(named: fileName, from: copy) }
        try CopyScript.place(source(tools), named: fileName, in: copy)
    }

    /// Python 2 and 3. Runs after the game's own init, so the game can't turn them back off.
    public static func source(_ tools: DevTools) -> String {
        var lines = ["# Written by RenChan before each launch, in RenChan's copy of the game only.", "init 999 python:"]
        if tools.console { lines.append("    config.console = True") }
        if tools.fastSkip { lines.append("    config.fast_skipping = True") }
        if tools.walkthrough { lines.append(walkthroughSource) }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The game's own walkthrough switches: on/off values named like walkthrough, show_walkthrough or
    /// walkthrough_enabled, in the store or the persistent data. They're turned on each time the game's
    /// defaults are set (a new game, a load, a rollback), so a save made with them off still shows the hints.
    static let walkthroughSource = #"""
        def _renchan_walkthrough_on():
            import re
            switch = re.compile(r"^(?:[a-z0-9]+_)*(?:walk_?through|walkthru)(?:_(?:on|enabled|mode|active))?$", re.I)
            for name, value in list(vars(store).items()):
                if isinstance(value, bool) and not value and switch.match(name):
                    setattr(store, name, True)
            for name, value in list(persistent.__dict__.items()):
                if isinstance(value, bool) and not value and switch.match(name):
                    setattr(persistent, name, True)
        if hasattr(config, "after_default_callbacks"):
            config.after_default_callbacks.append(_renchan_walkthrough_on)
        else:
            config.start_callbacks.append(_renchan_walkthrough_on)
            config.after_load_callbacks.append(_renchan_walkthrough_on)
    """#
}
