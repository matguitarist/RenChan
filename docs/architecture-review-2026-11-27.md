# Architecture review 2026-11-27 (end of M10)

## Save tool's Python hidden in a Swift string  [Strong, done]

Files: Sources/RenChanKit/SaveEditor.swift (867 lines, 720 of them Python)
Signal: a file over 600 lines; the same kind of bug twice (two Python slips in M10: merged lines, shadowed builtins).
Problem: no tool read the Python, so a syntax slip only showed up when a game ran it.
Proposal: SaveTool.source in its own file, SaveToolSource.swift; RenPyScriptTests compiles every python block of RenChan's .rpy scripts with Python 3.
Proof of same behavior: a pure move (build, unit tests, self-test); the new test fails on a slip (aSlipInAScriptIsCaught).
Plan: 9d8ca8f moves the source; the next commit adds the test.

## Library saves on every keystroke  [Worth exploring]

Unchanged from the 2026-11-22 review.

## AppModel keeps every feature's state  [Speculative]

AppModel has grown by two extensions in M10 (Models+Scripts, Models+ThreadMods); each is small and self-contained, so no change yet.

## Top recommendation

The save tool's Python, done. Considered, not recommended: splitting SelfTest.swift (453 lines; it grows one check per story and reads in order).
