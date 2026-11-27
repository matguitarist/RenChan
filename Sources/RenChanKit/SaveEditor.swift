import Foundation

/// A variable in a save, as RenChan's save tool reports it (S-036).
public struct SaveVariable: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case bool, int, float, string, none, other }
    public var id: String { name }
    public var name: String
    public var kind: Kind
    /// The value: true/false, a number, the text, or a short description for other kinds.
    public var value: String
    /// For a value inside a list or dictionary, the name of the item it belongs to, such as "Hawaiian Dream".
    public var note: String?
    /// A persistent value the game's code sets but hasn't yet, such as the switch for a gallery not reached:
    /// the value shown is off or 0, and changing it sets it for the first time.
    public var unset: Bool?
    /// For a counter such as Echoes of Allure's highest_chapter_completed, the highest number the game's code
    /// compares it with or sets it to (S-045): the chapter count, which opens every chapter.
    public var suggested: Int?

    public init(name: String, kind: Kind, value: String, note: String? = nil, unset: Bool? = nil, suggested: Int? = nil) {
        self.name = name
        self.kind = kind
        self.value = value
        self.note = note
        self.unset = unset
        self.suggested = suggested
    }

    /// The suggested number, when the counter is below it.
    public var suggestion: Int? {
        guard kind == .int, let suggested, let current = Int(value), current < suggested else { return nil }
        return suggested
    }

    public var editable: Bool { [.bool, .int, .float, .string].contains(kind) }

    /// Words in the names of values games use to remember what the player unlocked, saw or finished.
    public static let unlockWords = ["unlock", "gallery", "seen", "ending", "achiev", "replay", "complete", "cleared"]

    /// On/off values a game keeps for its own gallery or unlocks, such as "lucy_img_main8_201_unlocked" or
    /// "gallery_lucy1": games with their own gallery check these, not Ren'Py's list of seen images (S-040).
    public var isUnlockFlag: Bool {
        guard kind == .bool else { return false }
        let name = name.lowercased()
        return Self.unlockWords.contains { name.contains($0) }
    }

    /// What Unlock Everything sets (S-046): every unlock switch that's off turned on, and every counter below its
    /// suggestion set to it, such as Echoes of Allure's last chapter.
    public static func unlockChanges(_ variables: [SaveVariable]) -> [String: Any] {
        var changes: [String: Any] = [:]
        for variable in variables {
            if variable.isUnlockFlag && variable.value == "false" { changes[variable.name] = true }
            if let suggestion = variable.suggestion { changes[variable.name] = suggestion }
        }
        return changes
    }

    /// The JSON value to send back for the text typed, or nil when it doesn't fit the kind.
    public func encode(_ text: String) -> Any? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .bool: return ["true": true, "false": false][trimmed.lowercased()]
        case .int: return Int(trimmed)
        case .float: return Double(trimmed.replacingOccurrences(of: ",", with: "."))
        case .string: return text
        case .none, .other: return nil
        }
    }
}

/// A list or set in the persistent data that the game adds names to as the player unlocks them, such as
/// Desirium's unlocked_girls or Echoes of Allure's scene replays, with how many names its own code would add.
public struct UnlockList: Codable, Hashable, Sendable, Identifiable {
    public var id: String { name }
    public var name: String
    /// Names in the list now.
    public var count: Int
    /// Names the game's code adds to it that aren't in it yet.
    public var missing: Int

    public init(name: String, count: Int, missing: Int) {
        self.name = name
        self.count = count
        self.missing = missing
    }
}

/// RenChan's save tool: a Ren'Py command, renchan_saves, in RenChan's copy of the game (S-036).
/// It runs the game's own Ren'Py without a window, so the save is read with the game's real classes and
/// written back signed with this Mac's keys, like Ren'Py's own saves. Only plain values change.
public enum SaveTool {
    public static let fileName = "zz_renchan_saves.rpy"

    public static func install(copy: URL) throws {
        try CopyScript.place(source, named: fileName, in: copy)
    }

    /// renchan_saves dump SLOT OUT.json, or renchan_saves set SLOT CHANGES.json OUT.json
    public static func dumpArguments(slot: String, output: URL) -> [String] { ["renchan_saves", "dump", slot, output.path] }
    public static func setArguments(slot: String, changes: URL, output: URL) -> [String] { ["renchan_saves", "set", slot, changes.path, output.path] }
    /// The same changes in several saves at once, such as every save of the game.
    public static func setArguments(slots: [String], changes: URL, output: URL) -> [String] { setArguments(slot: slots.joined(separator: ","), changes: changes, output: output) }
    /// Persistent data, shared by every save (S-040): its fields, changes to them, and every image marked as seen.
    public static func persistentDumpArguments(output: URL) -> [String] { ["renchan_saves", "pdump", "-", output.path] }
    public static func persistentSetArguments(changes: URL, output: URL) -> [String] { ["renchan_saves", "pset", "-", changes.path, output.path] }
    public static func unlockImagesArguments(output: URL) -> [String] { ["renchan_saves", "unlock", "-", output.path] }
    /// Lists every picture of the game and where its bytes are, for RenChan's gallery (S-042).
    public static func picturesArguments(output: URL) -> [String] { ["renchan_saves", "pictures", "-", output.path] }
    /// Adds every name the game's own code unlocks to its unlock lists (S-040).
    public static func fillListsArguments(output: URL) -> [String] { ["renchan_saves", "fill", "-", output.path] }
    /// Unlock Everything (S-046): the changes (unlock switches, counters), then the unlock lists, every scene and
    /// every image, written once.
    public static func unlockEverythingArguments(changes: URL, output: URL) -> [String] { ["renchan_saves", "all", "-", changes.path, output.path] }
    /// Marks every label of the game as seen, which unlocks Ren'Py replays (S-040).
    public static func unlockReplaysArguments(output: URL) -> [String] { ["renchan_saves", "replays", "-", output.path] }

    public struct Report: Decodable, Sendable {
        public var variables: [SaveVariable]?
        public var changed: [String]?
        public var refused: [String]?
        /// How many saves a change was written into.
        public var saves: Int?
        /// Images newly marked as seen by unlock, scenes by replays, names added by fill.
        public var unlocked: Int?
        /// Images the game defines, for unlock.
        public var images: Int?
        /// The game's own labels (scenes), and how many were played, for replays.
        public var labels: Int?
        public var seenLabels: Int?
        /// Every picture of the game, for pictures.
        public var pictures: [GamePicture]?
        /// The game's own unlock lists, for pdump.
        public var lists: [UnlockList]?
        /// Scenes marked as seen and names added to unlock lists, for all.
        public var scenes: Int?
        public var names: Int?
        public var error: String?
    }

    public static func readReport(_ url: URL) throws -> Report {
        try JSONDecoder().decode(Report.self, from: Data(contentsOf: url))
    }

    public static func writeChanges(_ changes: [String: Any], to url: URL) throws {
        try JSONSerialization.data(withJSONObject: changes, options: [.sortedKeys]).write(to: url)
    }

    public static let source = #"""
    # RenChan's save tool. It only runs when RenChan starts Ren'Py with the renchan_saves command; play never uses it.
    init -1500 python:
        class _RenChanDone(Exception):
            pass

        def _renchan_saves():
            import io, json, os, sys, zipfile
            import renpy.compat.pickle as _pickle
            # The tool runs in the game's store, where a game's own names hide Python's: Eternum has a
            # character called id. The functions it uses are taken from Python itself.
            try:
                import builtins as _b
            except ImportError:
                import __builtin__ as _b
            (id, len, max, min, isinstance, getattr, setattr, hasattr, callable, dir, sorted, repr, any, all,
             enumerate, range, type) = (_b.id, _b.len, _b.max, _b.min, _b.isinstance, _b.getattr, _b.setattr,
                                        _b.hasattr, _b.callable, _b.dir, _b.sorted, _b.repr, _b.any, _b.all,
                                        _b.enumerate, _b.range, _b.type)

            ap = renpy.arguments.ArgumentParser(description="RenChan save tool")
            ap.add_argument("action")
            ap.add_argument("slot")
            ap.add_argument("files", nargs="+")
            args = ap.parse_args()
            out = args.files[-1]
            report = {}
            PY2 = sys.version_info[0] == 2
            text_types = (str, unicode) if PY2 else (str,)
            int_types = (int, long) if PY2 else (int,)

            def kind(v):
                if v is None:
                    return "none"
                if isinstance(v, bool):
                    return "bool"
                if isinstance(v, int_types):
                    return "int"
                if isinstance(v, float):
                    return "float"
                if isinstance(v, text_types):
                    return "string"
                return "other"

            def describe(v):
                k = kind(v)
                if k == "bool":
                    return "true" if v else "false"
                if k == "string":
                    return v.decode("utf-8", "replace") if PY2 and isinstance(v, str) else v
                if k in ("int", "float", "none"):
                    return repr(v)
                try:
                    return "%s (%d)" % (type(v).__name__, len(v))
                except Exception:
                    return type(v).__name__

            def convert(old, value):
                # The new value when it fits the old one's kind, else None.
                k = kind(old)
                if k == "bool" and isinstance(value, bool):
                    return (value,)
                if k == "int" and isinstance(value, int_types) and not isinstance(value, bool):
                    return (int(value),)
                if k == "float" and isinstance(value, (float,) + int_types) and not isinstance(value, bool):
                    return (float(value),)
                if k == "string" and isinstance(value, text_types):
                    return (value.encode("utf-8") if PY2 and isinstance(old, str) else value,)
                return None

            import re
            ident = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
            budget = [5000]

            def label(item):
                # A list item's own name, such as a gallery entry's, to show beside its values.
                try:
                    if hasattr(item, "keys"):
                        for key in ("name", "title", "label", "id"):
                            if key in item and isinstance(item[key], text_types):
                                return describe(item[key])
                except Exception:
                    pass
                return None

            def walk(path, v, depth, out, note):
                # Lists and dictionaries of plain values are opened, so each value inside can change:
                # renders[3].unlocked. Tuples, sets and objects stay whole and read-only.
                is_list = isinstance(v, list)
                is_dict = hasattr(v, "keys") and hasattr(v, "__setitem__") and not isinstance(v, type)
                if depth < 3 and budget[0] > 0 and (is_list or is_dict) and len(v) > 0:
                    if is_list:
                        for i, item in enumerate(v):
                            walk("%s[%d]" % (path, i), item, depth + 1, out, label(item) or note)
                        return
                    keys = list(v.keys())
                    if all(isinstance(k, text_types) for k in keys):
                        for k in sorted(keys):
                            step = ("." + k) if ident.match(k) else "[%s]" % json.dumps(k)
                            walk(path + step, v[k], depth + 1, out, label(v) or note)
                        return
                budget[0] -= 1
                row = {"name": path, "kind": kind(v), "value": describe(v)}
                if note:
                    row["note"] = note
                out.append(row)

            step_re = re.compile(r'\[(\d+)\]|\.([A-Za-z_][A-Za-z0-9_]*)|\[("(?:[^"\\]|\\.)*")\]')

            def split_path(path):
                # "renders[3].unlocked" -> ("renders", [3, "unlocked"])
                head = re.match(r"^[A-Za-z_][A-Za-z0-9_]*", path)
                if head is None:
                    raise KeyError(path)
                steps, at = [], head.end()
                while at < len(path):
                    m = step_re.match(path, at)
                    if m is None:
                        raise KeyError(path)
                    if m.group(1) is not None:
                        steps.append(int(m.group(1)))
                    elif m.group(2) is not None:
                        steps.append(m.group(2))
                    else:
                        steps.append(json.loads(m.group(3)))
                    at = m.end()
                return head.group(0), steps

            def read_changes():
                with io.open(args.files[0], "r", encoding="utf-8") as f:
                    return json.load(f)

            UNLOCK_WORDS = ("unlock", "gallery", "seen", "ending", "achiev", "replay", "complete", "cleared")

            def unlockish(name):
                low = name.lower()
                return not low.startswith("_seen") and any(w in low for w in UNLOCK_WORDS)

            def script_code():
                # The Python of every statement and screen, as text: blocks, $ lines, conditions and screen
                # expressions, but not dialogue. Also each "default persistent.x = ..." with its code.
                # seen keeps each object, not only its id: a value made on the fly by getattr would be freed and
                # its id reused by a later object, which would then be skipped.
                found, seen, defaults = set(), {}, {}
                # In the store, list and dict are Ren'Py's revertable kinds; compiled statements hold plain ones,
                # such as an if statement's conditions, so the walk checks against the builtin types.
                seqs, maps = (_b.list, _b.tuple, _b.set, _b.frozenset), _b.dict
                stack = list(renpy.game.script.namemap.values())
                try:
                    stack.extend(getattr(s, "ast", None) for s in renpy.display.screen.screens.values())
                except Exception:
                    pass
                skip = ("Say", "TranslateSay", "Translate", "TranslateString", "TranslateBlock", "TranslateEarlyBlock")
                visits = 0
                while stack and visits < 3000000:
                    o = stack.pop()
                    if o is None or isinstance(o, (bool, float) + int_types):
                        continue
                    if isinstance(o, text_types):
                        if "persistent" in o or "(" in o:
                            found.add(o)
                        continue
                    if id(o) in seen:
                        continue
                    seen[id(o)] = o
                    visits += 1
                    if isinstance(o, seqs):
                        stack.extend(o)
                        continue
                    if isinstance(o, maps):
                        stack.extend(o.values())
                        continue
                    cls = type(o)
                    if not (getattr(cls, "__module__", "") or "").startswith("renpy.") or cls.__name__ in skip:
                        continue
                    if cls.__name__ == "PyCode":
                        source = getattr(o, "source", None)
                        if isinstance(source, text_types):
                            found.add(source)
                        continue
                    if cls.__name__ == "Default" and getattr(o, "store", None) == "store.persistent":
                        defaults[o.varname] = getattr(getattr(o, "code", None), "source", "") or ""
                    # Ren'Py 8 keeps a statement's fields in compiled classes, which dir() lists.
                    for n in dir(o):
                        if n.startswith("__"):
                            continue
                        try:
                            v = getattr(o, n)
                        except Exception:
                            continue
                        if not callable(v) or isinstance(v, seqs) or isinstance(v, maps):
                            stack.append(v)
                return found, defaults

            def discover(labels):
                # What the game's own code unlocks in persistent data, found by reading it: on/off values and
                # numbers it sets or checks (persistent.gallery_lillian = True), and lists or sets of names it adds
                # to (persistent.unlocked_galleries.add("ch05_quickie")) with every name it would add.
                import ast, textwrap
                code, defaults = script_code()
                Constant = getattr(ast, "Constant", ())

                def const(n):
                    if isinstance(n, Constant):
                        return n.value
                    if PY2:
                        if isinstance(n, ast.Str):
                            # Ren'Py 7's store calls unicode str, so the byte strings ast gives are decoded.
                            return n.s.decode("utf-8", "replace") if isinstance(n.s, type(b"")) else n.s
                        if isinstance(n, ast.Num):
                            return n.n
                        if isinstance(n, ast.Name) and n.id in ("True", "False"):
                            return n.id == "True"
                    return None

                def field(n, aliases):
                    if isinstance(n, ast.Attribute) and isinstance(n.value, ast.Name) and n.value.id == "persistent":
                        return n.attr
                    if isinstance(n, ast.Name) and n.id in aliases:
                        return aliases[n.id]
                    return None

                def callee(n):
                    f = n.func
                    return f.id if isinstance(f, ast.Name) else (f.attr if isinstance(f, ast.Attribute) else None)

                trees = []
                # In order, so a value both set and compared gets the same kind on every run.
                for text in sorted(code):
                    src = textwrap.dedent(text)
                    for mode in ("exec", "eval"):
                        try:
                            trees.append(ast.parse(src, "<renchan>", mode))
                            break
                        except Exception:
                            pass

                kinds, lists, names = {}, {}, {}
                # Numbers a counter reaches (S-045): literals it's compared with or set to, and through a store
                # variable or a function's argument: highest = max(chapter_num, ...), init_chapter(10) sets chapter_num.
                nums, feeds, svals, numsinks = {}, {}, {}, {}

                def number(n):
                    v = const(n)
                    return v if isinstance(v, int_types) and not isinstance(v, bool) and 0 < v <= 100000 else None

                def pfield(n):
                    # persistent.x, also inside (persistent.x or 0)
                    if isinstance(n, ast.BoolOp) and n.values:
                        n = n.values[0]
                    return field(n, {})

                def storevar(t, top):
                    if isinstance(t, ast.Attribute) and isinstance(t.value, ast.Name) and t.value.id == "store":
                        return t.attr
                    return t.id if top and isinstance(t, ast.Name) else None

                def mark(x, shape):
                    # Adding with .add means a set; "in" alone says nothing about the shape.
                    if shape == "set" or lists.get(x) is None:
                        lists[x] = shape
                sinks, functions = {}, []

                def note_kind(name, value):
                    if isinstance(value, bool):
                        kinds.setdefault(name, "bool")
                    elif isinstance(value, int_types + (float,)):
                        kinds.setdefault(name, "int")

                def visit(node, aliases, params):
                    fname, pnames = params
                    for n in ast.walk(node):
                        if isinstance(n, ast.Assign):
                            for t in n.targets:
                                x = field(t, {})
                                if x is None:
                                    s = storevar(t, fname is None and id(n) not in infunc)
                                    if s is not None:
                                        if number(n.value) is not None:
                                            svals.setdefault(s, set()).add(number(n.value))
                                        elif isinstance(n.value, ast.Name) and n.value.id in pnames:
                                            numsinks[(fname, pnames.index(n.value.id))] = ("s", s)
                                    if isinstance(t, ast.Name) and field(n.value, {}) is not None:
                                        aliases[t.id] = field(n.value, {})
                                    continue
                                note_kind(x, const(n.value))
                                if number(n.value) is not None:
                                    nums.setdefault(x, set()).add(number(n.value))
                                if isinstance(n.value, ast.Call) and callee(n.value) in ("max", "min"):
                                    kinds.setdefault(x, "int")
                                    for a in n.value.args:
                                        if isinstance(a, ast.BinOp):
                                            a = a.left
                                        if isinstance(a, ast.Name) and a.id in pnames:
                                            numsinks[(fname, pnames.index(a.id))] = ("p", x)
                                        elif isinstance(a, ast.Name):
                                            feeds.setdefault(a.id, set()).add(x)
                                        elif number(a) is not None:
                                            nums.setdefault(x, set()).add(number(a))
                                if isinstance(n.value, ast.Call) and callee(n.value) == "set" or isinstance(n.value, ast.Set):
                                    mark(x, "set")
                                elif isinstance(n.value, ast.List):
                                    mark(x, "list")
                        elif isinstance(n, ast.AugAssign):
                            x = field(n.target, {})
                            if x is not None:
                                note_kind(x, const(n.value))
                        elif isinstance(n, ast.Compare) and len(n.comparators) == 1:
                            left, right, op = n.left, n.comparators[0], n.ops[0]
                            if isinstance(op, (ast.In, ast.NotIn)):
                                x = field(right, aliases)
                                if x is not None:
                                    mark(x, None)
                                    v = const(left)
                                    if isinstance(v, text_types):
                                        names.setdefault(x, set()).add(v)
                                    elif isinstance(left, ast.Name) and left.id in pnames:
                                        sinks[(fname, pnames.index(left.id))] = x
                            else:
                                x = field(left, {})
                                if x is not None:
                                    note_kind(x, const(right))
                                for a, b in ((left, right), (right, left)):
                                    x = pfield(a)
                                    if x is None:
                                        continue
                                    if number(b) is not None:
                                        nums.setdefault(x, set()).add(number(b))
                                    elif isinstance(b, ast.Name) and b.id in pnames:
                                        numsinks[(fname, pnames.index(b.id))] = ("p", x)
                        elif isinstance(n, ast.Call):
                            f = n.func
                            if isinstance(f, ast.Attribute) and f.attr in ("add", "append") and len(n.args) == 1:
                                x = field(f.value, aliases)
                                if x is not None:
                                    mark(x, "set" if f.attr == "add" else "list")
                                    v = const(n.args[0])
                                    if isinstance(v, text_types):
                                        names.setdefault(x, set()).add(v)
                                    elif isinstance(n.args[0], ast.Name) and n.args[0].id in pnames:
                                        sinks[(fname, pnames.index(n.args[0].id))] = x
                            if callee(n) in ("SetField", "ToggleField") and len(n.args) >= 2 and isinstance(n.args[0], ast.Name) and n.args[0].id == "persistent":
                                x = const(n.args[1])
                                if isinstance(x, text_types):
                                    note_kind(x, const(n.args[2]) if len(n.args) > 2 else True)

                for tree in trees:
                    for n in ast.walk(tree):
                        if isinstance(n, (ast.FunctionDef, getattr(ast, "AsyncFunctionDef", ast.FunctionDef))):
                            params = [getattr(a, "arg", None) or getattr(a, "id", None) for a in n.args.args]
                            if params and params[0] in ("self", "cls"):
                                params = params[1:]
                            functions.append((n, (n.name, params)))
                infunc = set(id(m) for fn, _ in functions for m in ast.walk(fn))
                for tree in trees:
                    visit(tree, {}, (None, []))
                for n, params in functions:
                    visit(n, {}, params)

                calls = []
                for tree in trees:
                    for n in ast.walk(tree):
                        if isinstance(n, ast.Call):
                            name, args = callee(n), list(n.args)
                            # Function(meet_girl, "Emma") in a screen calls meet_girl("Emma").
                            if name == "Function" and args and isinstance(args[0], ast.Name):
                                name, args = args[0].id, args[1:]
                            calls.append((name, args))
                # A function that passes its own argument on to one that unlocks, unlocks too:
                # scene_replay_end(replay_id) calls _mark_scene_replay_unlocked(replay_id).
                for _ in range(4):
                    for fn, (fname, params) in functions:
                        for n in ast.walk(fn):
                            if isinstance(n, ast.Call):
                                for i, a in enumerate(n.args):
                                    if isinstance(a, ast.Name) and a.id in params and (callee(n), i) in sinks:
                                        sinks.setdefault((fname, params.index(a.id)), sinks[(callee(n), i)])
                for _ in range(4):
                    for fn, (fname, params) in functions:
                        for n in ast.walk(fn):
                            if isinstance(n, ast.Call):
                                for i, a in enumerate(n.args):
                                    if isinstance(a, ast.Name) and a.id in params and (callee(n), i) in numsinks:
                                        numsinks.setdefault((fname, params.index(a.id)), numsinks[(callee(n), i)])
                for name, args in calls:
                    for i, a in enumerate(args):
                        to = numsinks.get((name, i))
                        if to is not None and number(a) is not None:
                            (nums if to[0] == "p" else svals).setdefault(to[1], set()).add(number(a))
                for s, xs in feeds.items():
                    for x in xs:
                        nums.setdefault(x, set()).update(svals.get(s, ()))
                for name, args in calls:
                    for i, a in enumerate(args):
                        x = sinks.get((name, i))
                        v = const(a)
                        if x is not None and isinstance(v, text_types):
                            names.setdefault(x, set()).add(v)
                for x, source in defaults.items():
                    s = source.strip()
                    if s.startswith("set(") or s.startswith("{"):
                        mark(x, "set")
                    elif s.startswith("["):
                        mark(x, "list")

                p = renpy.game.persistent
                flags = dict((x, k) for x, k in kinds.items() if unlockish(x) and not x.startswith("_") and x not in lists)
                found = {}
                for x, shape in lists.items():
                    if not unlockish(x):
                        continue
                    current = getattr(p, x, None)
                    want = set(names.get(x, ()))
                    # A replay list that holds scene names, such as Desirium's replay_gallery_unlocked, takes every scene.
                    if "replay" in x.lower() and current and all(isinstance(i, text_types) for i in current) and 2 * len([i for i in current if i in labels]) >= len(current):
                        want.update(labels)
                    if want:
                        found[x] = (shape or "list", want)
                # Only counters of progress or unlocks: a text size or volume the code compares isn't one.
                progress = set(("ch", "chap", "chapter", "chapters", "ep", "episode", "episodes", "day", "days", "act", "part", "stage", "season", "progress"))
                def counter(x):
                    words = [w for w in re.split(r"[^a-z]+", x.lower()) if w]
                    return unlockish(x) or any(w in progress for w in words)
                suggest = dict((x, max(v)) for x, v in nums.items() if v and kinds.get(x) == "int" and not x.startswith("_") and counter(x))
                return flags, found, suggest

            try:
                def story_labels():
                    # The game's labels; Ren'Py's own start with _.
                    return [l for l in renpy.get_all_labels() if isinstance(l, text_types) and not l.startswith("_")]

                if args.action == "pictures":
                    # Every picture of the game for RenChan's gallery: loose files by path (Ren'Py prefers them),
                    # then archived ones by where their bytes sit, so RenChan reads them without Ren'Py.
                    import base64
                    exts = (".png", ".jpg", ".jpeg", ".webp", ".avif", ".bmp", ".gif")

                    def b64(data):
                        return base64.b64encode(data).decode("ascii")

                    pictures, seen = [], set()
                    archived = set()
                    for _afn, index in renpy.loader.archives:
                        archived.update(index.keys())
                    for name in renpy.list_files():
                        if name in seen or not name.lower().endswith(exts):
                            continue
                        try:
                            fn = renpy.loader.transfn(name)
                        except Exception:
                            continue
                        if fn and os.path.isfile(fn):
                            seen.add(name)
                            pictures.append({"path": name, "file": fn})
                    for afn, index in renpy.loader.archives:
                        try:
                            path = afn if os.path.isabs(afn) else renpy.loader.transfn(afn)
                        except Exception:
                            continue
                        for name, entries in index.items():
                            if name in seen or not name.lower().endswith(exts):
                                continue
                            parts = []
                            for t in entries:
                                if len(t) == 1:
                                    parts.append({"bytes": b64(t[0])})
                                    continue
                                # 7.x keeps a few leading bytes beside the offset (RPA-3.0 "start").
                                if len(t) == 3 and t[2]:
                                    parts.append({"bytes": b64(t[2])})
                                parts.append({"offset": int(t[0]), "length": int(t[1])})
                            seen.add(name)
                            pictures.append({"path": name, "archive": path, "parts": parts})
                    report["pictures"] = sorted(pictures, key=lambda p: p["path"])
                    raise _RenChanDone()

                elif args.action in ("pdump", "pset", "unlock", "replays", "fill", "all"):
                    # Persistent data: Ren'Py loaded it before running this command, and saving it the
                    # usual way signs it with this Mac's key, so the game reads it without asking.
                    p = renpy.game.persistent
                    fields = p.__dict__

                    def set_values(changes):
                        changed, refused = [], []
                        flags = None
                        for name, value in changes.items():
                            try:
                                root, steps = split_path(name)
                                if root.startswith("_"):
                                    raise KeyError(name)
                                if not steps and fields.get(root) is None:
                                    # A value the game hasn't set yet, when its code sets it to this kind.
                                    if flags is None:
                                        flags = discover(story_labels())[0]
                                    # Not "kind": that name is the helper above, which convert() calls.
                                    flag = flags.get(root)
                                    fits = isinstance(value, bool) if flag == "bool" else (flag == "int" and isinstance(value, int_types) and not isinstance(value, bool))
                                    if not fits:
                                        raise TypeError(name)
                                    setattr(p, root, value)
                                    changed.append(name)
                                    continue
                                if root not in fields:
                                    raise KeyError(name)
                                if not steps:
                                    new = convert(fields[root], value)
                                    if new is None:
                                        raise TypeError(name)
                                    setattr(p, root, new[0])
                                else:
                                    target = fields[root]
                                    for step in steps[:-1]:
                                        target = target[step]
                                    new = convert(target[steps[-1]], value)
                                    if new is None or isinstance(target, tuple):
                                        raise TypeError(name)
                                    target[steps[-1]] = new[0]
                                changed.append(name)
                            except Exception:
                                refused.append(name)
                        return changed, refused

                    def fill_lists():
                        # Every name the game's own code adds to its unlock lists, such as each scene replay.
                        count = 0
                        for name, (shape, want) in discover(story_labels())[1].items():
                            current = getattr(p, name, None)
                            if current is None:
                                current = set() if shape == "set" else []
                                setattr(p, name, current)
                            add = getattr(current, "add", None) or getattr(current, "append", None)
                            if add is None:
                                continue
                            for w in sorted(want):
                                if w not in current:
                                    add(w)
                                    count += 1
                        return count

                    def mark_scenes(labels):
                        # Seen labels are kept apart from seen lines of dialogue, so Skip still stops at unread text.
                        mark = getattr(renpy, "mark_label_seen", None)
                        count = 0
                        for l in labels:
                            if renpy.seen_label(l):
                                continue
                            if mark is not None:
                                mark(l)
                            else:
                                p._seen_ever[l] = True
                            count += 1
                        return count

                    def unlock_images():
                        seen = getattr(p, "_seen_images", None)
                        if seen is None:
                            seen = p._seen_images = {}
                        count = 0
                        for image in renpy.list_images():
                            key = tuple(str(i) for i in image.split())
                            if key not in seen:
                                seen[key] = True
                                count += 1
                        return count

                    if args.action == "pdump":
                        labels = story_labels()
                        flags, lists, suggest = discover(labels)
                        found = []
                        for name in sorted(fields):
                            v = fields[name]
                            if name.startswith("_") or callable(v) or isinstance(v, type(os)) or (v is None and name in flags):
                                continue
                            walk(name, v, 0, found, None)
                        # Values the game sets as it goes but hasn't yet, such as a gallery the player hasn't reached.
                        for name in sorted(flags):
                            if fields.get(name) is None:
                                found.append({"name": name, "kind": flags[name], "value": "false" if flags[name] == "bool" else "0", "unset": True})
                        for row in found:
                            if row["kind"] == "int" and row["name"] in suggest:
                                row["suggested"] = suggest[row["name"]]
                        report["variables"] = found
                        report["lists"] = [{"name": name, "count": len(getattr(p, name, None) or ()),
                                            "missing": len([w for w in want if w not in (getattr(p, name, None) or ())])}
                                           for name, (shape, want) in sorted(lists.items())]
                        report["images"] = len(renpy.list_images())
                        report["labels"] = len(labels)
                        report["seenLabels"] = len([l for l in labels if renpy.seen_label(l)])
                    elif args.action == "pset":
                        changed, refused = set_values(read_changes())
                        if changed:
                            renpy.save_persistent()
                        report["changed"] = sorted(changed)
                        report["refused"] = sorted(refused)
                    elif args.action == "fill":
                        count = fill_lists()
                        if count:
                            renpy.save_persistent()
                        report["unlocked"] = count
                    elif args.action == "replays":
                        labels = story_labels()
                        count = mark_scenes(labels)
                        if count:
                            renpy.save_persistent()
                        report["unlocked"] = count
                        report["labels"] = len(labels)
                    elif args.action == "all":
                        # Unlock Everything (S-046): the values RenChan sends (unlock switches on, counters at
                        # their suggestion), then the lists, scenes and images, saved once.
                        changed, refused = set_values(read_changes())
                        report["changed"] = sorted(changed)
                        report["refused"] = sorted(refused)
                        report["names"] = fill_lists()
                        report["scenes"] = mark_scenes(story_labels())
                        report["unlocked"] = unlock_images()
                        report["images"] = len(renpy.list_images())
                        renpy.save_persistent()
                    else:
                        count = unlock_images()
                        if count:
                            renpy.save_persistent()
                        report["unlocked"] = count
                        report["images"] = len(renpy.list_images())
                    raise _RenChanDone()

                def one(slot):
                    location = renpy.loadsave.location.newest(slot)
                    if location is None:
                        raise Exception("No save in slot %s" % slot)
                    path = location.filename(slot)
                    zf = zipfile.ZipFile(path, "r")
                    entries = [(info, zf.read(info.filename)) for info in zf.infolist()]
                    zf.close()
                    log_data = dict((i.filename, d) for i, d in entries)["log"]
                    roots, log = _pickle.loads(log_data)
                    deleted = getattr(renpy.rollback, "deleted", object())
                    # Loading rolls back to the start of the statement the save was made in, from these records.
                    records = [(getattr(rb, "stores", None) or {}).get("store") for rb in list(getattr(log, "log", [])) + [getattr(log, "current", None)] if rb is not None]
                    # In the store, dict means Ren'Py's RevertableDict, so check for a mapping by its methods.
                    records = [r for r in records if hasattr(r, "keys") and hasattr(r, "__setitem__")]

                    def effective(name, value):
                        for r in reversed(records):
                            if name in r and r[name] is not deleted:
                                return r[name]
                        return value

                    if args.action == "dump":
                        found = []
                        for key in sorted(roots):
                            if not key.startswith("store.") or key.startswith("store._") or "." in key[6:]:
                                continue
                            v = effective(key[6:], roots[key])
                            if callable(v) or isinstance(v, type(os)):
                                continue
                            found.append({"name": key[6:], "kind": kind(v), "value": describe(v)})
                        return found

                    elif args.action == "set":
                        changed, refused = [], []
                        for name, value in read_changes().items():
                            key = "store." + name
                            new = convert(effective(name, roots[key]), value) if key in roots else None
                            if new is None:
                                refused.append(name)
                                continue
                            new = new[0]
                            roots[key] = new
                            for r in records:
                                if name in r and r[name] is not deleted:
                                    r[name] = new
                            changed.append(name)
                        if changed:
                            new_log = _pickle.dumps((roots, log))
                            signatures = renpy.savetoken.sign_data(new_log)
                            tmp = path + ".renchan"
                            zout = zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED)
                            for info, data in entries:
                                if info.filename == "log":
                                    data = new_log
                                elif info.filename == "signatures":
                                    continue
                                zout.writestr(info, data)
                            if signatures:
                                zout.writestr("signatures", signatures)
                            zout.close()
                            os.rename(tmp, path)
                        return changed, refused

                slots = [s for s in args.slot.split(",") if s]
                if args.action == "dump":
                    report["variables"] = one(slots[0])
                elif args.action == "set":
                    # One or several saves, such as every save of the game; each keeps its own values otherwise.
                    changed, refused, written = set(), set(), 0
                    for slot in slots:
                        c, r = one(slot)
                        changed.update(c)
                        refused.update(r)
                        written += 1 if c else 0
                    report["changed"] = sorted(changed)
                    report["refused"] = sorted(refused - changed)
                    report["saves"] = written
                else:
                    raise Exception("Unknown action %s" % args.action)
            except _RenChanDone:
                pass
            except Exception as e:
                report["error"] = "%s: %s" % (type(e).__name__, e)

            data = json.dumps(report, ensure_ascii=True)
            with open(out, "wb") as f:
                f.write(data.encode("ascii"))
            return False

        renpy.arguments.register_command("renchan_saves", _renchan_saves)

    """#
}
