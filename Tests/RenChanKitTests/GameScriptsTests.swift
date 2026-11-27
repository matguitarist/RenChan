import Foundation
@testable import RenChanKit
import Testing

@Test func aWalkthroughSwitchIsFoundInSource() {
    #expect(GameScripts.walkthroughSwitch(inScript: Data("default walkthrough = False\ndefine flash = Fade(0.5)\n".utf8)) == "walkthrough")
    #expect(GameScripts.walkthroughSwitch(inScript: Data("init python:\n    show_walkthrough_enabled = True\n".utf8)) == "show_walkthrough_enabled")
    #expect(GameScripts.walkthroughSwitch(inScript: Data("default persistent.walkthrough_on = False\n".utf8)) == "walkthrough_on")
}

@Test func otherWalkthroughWordsAreNotASwitch() {
    // A screen action, dialogue and a picture folder are not on/off values.
    let text = """
    define ToggleWalkthrough = ToggleVariable("walkthrough")
    textbutton _("Walkthrough") action ToggleWalkthrough
    "UI/introPrefs/walkthrough/wkth_enable_idle.png"
    default walkthrough_page = 3
    """
    #expect(GameScripts.walkthroughSwitch(inScript: Data(text.utf8)) == nil)
}

@Test func aWalkthroughSwitchIsFoundInACompiledDefault() {
    // Desirium's prologue1.rpyc: a Default statement's varname, then its PyExpr "False" (pickle protocol 4 and 2).
    let protocol4 = Data([0x8C, 0x07] + Array("varname".utf8) + [0x94, 0x8C, 0x0B] + Array("walkthrough".utf8) + [0x8C, 0x04] + Array("code".utf8)
        + [0x94, 0x68, 0x00, 0x8C, 0x06] + Array("PyCode".utf8) + [0x93, 0x94, 0x29, 0x81, 0x28, 0x4B, 0x01, 0x8C, 0x10] + Array("renpy.astsupport".utf8)
        + [0x8C, 0x06] + Array("PyExpr".utf8) + [0x93, 0x94, 0x28, 0x8C, 0x05] + Array("False".utf8) + [0x68, 0x05])
    #expect(GameScripts.walkthroughSwitch(inScript: protocol4) == "walkthrough")
    let protocol2 = Data([0x55, 0x07] + Array("varname".utf8) + [0x71, 0x05, 0x58, 0x0E, 0, 0, 0] + Array("walkthrough_on".utf8) + [0x55, 0x04] + Array("code".utf8)
        + [0x63] + Array("renpy.ast\nPyExpr\n".utf8) + [0x71, 0x06, 0x28, 0x58, 0x04, 0, 0, 0] + Array("True".utf8) + [0x71, 0x07])
    #expect(GameScripts.walkthroughSwitch(inScript: protocol2) == "walkthrough_on")
}

@Test func aGameIsReadFromItsScriptsButNotItsTranslations() throws {
    let base = FileManager.default.temporaryDirectory.appending(path: "renchan-scripts-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: base) }
    let tl = base.appending(path: "game/tl/french")
    try FileManager.default.createDirectory(at: tl, withIntermediateDirectories: true)
    try "translate french strings:\n    old \"x\"\n    new \"y\"\ndefault walkthrough = False\n".write(to: tl.appending(path: "a.rpy"), atomically: true, encoding: .utf8)
    try "label start:\n    return\n".write(to: base.appending(path: "game/script.rpy"), atomically: true, encoding: .utf8)
    #expect(GameScripts.walkthroughSwitch(base: base) == nil)
    try "default wt_walkthrough = False\n".write(to: base.appending(path: "game/options.rpy"), atomically: true, encoding: .utf8)
    #expect(GameScripts.walkthroughSwitch(base: base) == "wt_walkthrough")
}
