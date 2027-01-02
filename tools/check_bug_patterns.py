"""Stop bugs we already fixed from coming back.

Each entry in PATTERNS is a shape of code that once broke the game for
players. The check reads every .lua file the addon ships and fails when one
of those shapes is back. It is the same file in all five Classic addons; keep it the
same. The Era copy leaves out Forever's shapes that are fine on Era (the
glass look, bare item info calls, ReloadUI from a click).

When a fix's cause is a shape that could be written again, add it here in
the fix's PR: an id, what goes wrong in plain words, the fix that found it,
a line that must be flagged (bad) and a line that must not (good).
tools/test_check_bug_patterns.py runs every entry's two lines.

It reads one line at a time: a call split over lines is not checked, and
it sees a shape only where it is written out, not through a local name.

A line the check gets wrong can carry `-- bug-pattern-ok: <id>` with the
reason, so the next reader sees why it is safe.

    python tools/check_bug_patterns.py          checks the addon, quiet when clean
    python tools/check_bug_patterns.py FILE...  checks only these files
"""

import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Folders that are not shipped code. Data/ is read too: in some addons it
# holds hand-written code beside the generated tables.
SKIP_DIRS = ("tools/", "Locale/", "Libs/", "libs/", ".github/", "Docs/", "docs/")

WAIVER = re.compile(r"--\s*bug-pattern-ok:\s*([\w-]+)")


def split_args(text, start):
    """Top-level arguments of the call whose "(" is at text[start].

    Returns None when the call does not close on this line.
    """
    depth, args, current, i, quote = 0, [], [], start, None
    while i < len(text):
        ch = text[i]
        if quote:
            current.append(ch)
            if ch == "\\":
                current.append(text[i + 1:i + 2])
                i += 2
                continue
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
            current.append(ch)
        elif ch in "([{":
            depth += 1
            if depth > 1:
                current.append(ch)
        elif ch in ")]}":
            depth -= 1
            if depth == 0:
                args.append("".join(current).strip())
                return args
            current.append(ch)
        elif ch == "," and depth == 1:
            args.append("".join(current).strip())
            current = []
        else:
            current.append(ch)
        i += 1
    return None


def calls(code, name_regex):
    """Yield the argument lists of every call to a name matching name_regex."""
    for m in re.finditer(name_regex + r"\s*\(", code):
        args = split_args(code, m.end() - 1)
        if args is not None:
            yield args


MANY_VALUES = re.compile(r"^(select|strsplit|(string\.)?(gsub|find)|[\w.\]\[\"']+\s*:\s*(gsub|find))\s*\(")


def one_call(arg, head):
    """True when arg is that one call and nothing after it."""
    m = head.match(arg)
    if not m:
        return False
    depth, quote = 0, None
    for i in range(m.end() - 1, len(arg)):
        ch = arg[i]
        if quote:
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return arg[i + 1:].strip() == ""
    return False


def tonumber_many(code):
    # tonumber(x, base): every value after the first becomes the base.
    for args in calls(code, r"(?<![\w.:])tonumber"):
        if len(args) == 1 and one_call(args[0], MANY_VALUES):
            return True
    return False


GSUB = re.compile(r"^((string\.)?gsub|[\w.\]\[\"']+\s*:\s*gsub)\s*\(")


def insert_gsub(code):
    # table.insert(t, s:gsub(...)) passes the count too, so it becomes
    # insert(t, position, count) or raises.
    for args in calls(code, r"(?<![\w.:])(table\.insert|tinsert)"):
        if len(args) == 2 and one_call(args[1], GSUB):
            return True
    return False


def tooltip_settext(code):
    # GameTooltip:SetText(text, r, g, b, alpha, wrap): a true in the fifth
    # place is read as alpha and the line does not wrap.
    for args in calls(code, r":\s*SetText"):
        if len(args) == 5 and args[4] in ("true", "false"):
            return True
    return False


GAME_FRAME = (r"(_G\.(?!Blackthornes)[A-Z]\w*|_G\[\s*[\"'](?!Blackthornes)[^\"']+[\"']\s*\]"
              r"|(?<![\w.:])(?!Blackthornes|GameTooltip|ItemRefTooltip)[A-Z]\w*(Frame|Tracker|Cluster)\d*)")

# The files that are the same in every addon. A shape that is wrong only
# because one addon's call differs is looked for in these alone.
SHARED_FILES = (r"^(UI/(GlassLook|SharedWindow|OneSettings|WhatsNew|SharedChoices|TravelCard|TooltipBlock"
                r"|SharedMinimap|About|HouseKit|TooltipShift|FoldWindow|BlizzardLook|Veil|ItemLook|Notice"
                r"|RowMenu|TravelMap|TravelTrail|Plaque|SpotMarker)"
                r"|Logic/(Polestar|Travel|ClassTraining)|Core/SisterNote)\.lua$")

# A file that makes a secure button. A shape that is wrong only for one of
# those is looked for in these files alone.
SECURE_FILES = r"[\"']Secure\w+Template[\"']"

PATTERNS = [
    {
        "id": "tonumber-many-values",
        "why": "tonumber took a call that hands back more than one value; the second one became the number base and raised an error.",
        "found": "Equipment PR 644 (error at a quest giver's greeting list)",
        "test": tonumber_many,
        "bad": "local id = tonumber(select(5, Read(_G.GetAvailableQuestInfo, i)))",
        "good": "local id = tonumber((select(5, Read(_G.GetAvailableQuestInfo, i))))",
    },
    {
        "id": "insert-gsub",
        "why": "table.insert took a gsub, which also hands back its count, so the count went in as the position or the value.",
        "found": "same shape as Equipment PR 644",
        "test": insert_gsub,
        "bad": "table.insert(lines, text:gsub(\"|\", \"\"))",
        "good": "table.insert(lines, (text:gsub(\"|\", \"\")))",
    },
    {
        "id": "tooltip-settext-wrap",
        "why": "GameTooltip:SetText takes alpha before wrap; a true in fifth place errors on hover in this client.",
        "found": "Tradeskills Profit tab yield hover and Goblin Gold size grip hover (fixed twice)",
        "test": tooltip_settext,
        "bad": "GameTooltip:SetText(L[\"Drag to change the size.\"], 1, 1, 1, true)",
        "good": "GameTooltip:SetText(L[\"Drag to change the size.\"], 1, 1, 1, 1, true)",
    },
    {
        "id": "rawget-theme-font",
        "why": "Theme works FONT out when asked, so rawget never finds it and the window ignores the player's Font pick.",
        "found": "the What's New window kept the game's font (2026-12-25)",
        "regex": r"\brawget\(\s*(?:ns\.)?Theme\s*,\s*[\"']FONT[\"']",
        "bad": 'local path = Theme and rawget(Theme, "FONT")',
        "good": "local path = Theme and Theme.FONT",
    },
    {
        "id": "gear-set-locations",
        "why": "Asking where gear set pieces are closed the whole game on a Mac, and a pcall can't catch that.",
        "found": "Butler and Tradeskills Mac crash fix (gear set pieces)",
        "regex": r"\b(GetItemLocations|EquipmentManager_GetLocationData|EquipmentManager_UnpackLocation)\b",
        "bad": "local spots = C_EquipmentSet.GetItemLocations(setID)",
        "good": "local ids = C_EquipmentSet.GetItemIDs(setID)",
    },
    {
        "id": "emote-from-addon",
        "why": "An emote sent from addon code got the addon blocked.",
        "found": "Farmer milestone emote (ADDON BLOCKED)",
        "regex": r"[\"']EMOTE[\"']|\bDoEmote\b",
        "bad": "pcall(send, text, \"EMOTE\")",
        "good": "pcall(send, text, \"SAY\")",
    },
    {
        "id": "protected-target",
        "why": "Targeting is for the game's own buttons; calling it from addon code gets the addon blocked.",
        "found": "Farmer Zone Board click to target",
        "regex": r"(?<![\w.:])(TargetUnit|TargetByName|TargetNearest\w*|FocusUnit|AssistUnit)\s*\(",
        "bad": "TargetUnit(\"mouseover\")",
        "good": "button:SetAttribute(\"type\", \"macro\")",
    },
    {
        "id": "game-frame-call",
        "why": "Hiding, showing or moving the game's own frames from addon code taints them (Edit Mode broke). Fade one with ns.Veil instead.",
        "found": "Equipment quest tracker and bag button hide (Edit Mode taint); catches named frames ending in Frame, Tracker or Cluster, or read from _G",
        "regex": GAME_FRAME + r"\s*:\s*(Hide|Show|SetShown|SetPoint|ClearAllPoints|SetParent)\s*\(",
        "bad": "ObjectiveTrackerFrame:Hide()",
        "good": "BlackthornesFarmerFrame:Hide()",
    },
    {
        "id": "game-frame-write",
        "why": "Writing a field on the game's own frames taints them (chat frames broke in battlegrounds).",
        "found": "Tradeskills Hide Sale Messages chat swap (PvP taint)",
        "regex": r"(_G\.(?!Blackthornes|SlashCmdList|StaticPopupDialogs)[A-Z]\w*|_G\[\s*[\"'](?!Blackthornes)[^\"']+[\"']\s*\])\.\w+\s*=(?!=)|\.AddMessage\s*=(?!=)",
        "bad": "frame.AddMessage = function(self, text, ...) end",
        "good": "hooksecurefunc(frame, \"AddMessage\", Note)",
    },
    {
        "id": "name-compare",
        "why": "A character is its GUID, never a name; names are the same across realms and accounts.",
        "found": "one key per character rule",
        "regex": r"UnitName\(\s*[\"']player[\"']\s*\)\s*[=~]=|[=~]=\s*UnitName\(\s*[\"']player[\"']\s*\)",
        "bad": "if UnitName(\"player\") == owner then",
        "good": "if Characters:IsPlaying(owner) then",
    },
    {
        "id": "shared-measure-args",
        "why": "A file shared by the addons measured words with Theme.TextWidth(size, words); Tradeskills' Theme.TextWidth takes a label, so there they measured as nothing.",
        "found": "glass check box names (shared UI/GlassLook.lua 16)",
        "files": SHARED_FILES,
        "regex": r"Theme\.TextWidth\s*[(,]\s*[\"']",
        "bad": "local ok, width = pcall(Theme.TextWidth, \"small\", words)",
        "good": "local width = SharedWidth(\"small\", words)",
    },
    {
        "id": "buyout-over-count",
        "why": "A listing's buyout was divided by the count beside it. For gear that count is no stack, so an 84s belt passed for under 1s. Ask Tradeskills' Util.UnitPriceFromStack.",
        "found": "quick buy and percent of value on gear (2026-12-22)",
        "regex": r"[bB]uyout\w*\s*/",
        "bad": "if buyout / qty <= cur.most then",
        "good": "if Util.UnitPriceFromStack(cur.itemID, buyout, qty) <= cur.most then",
    },
    {
        "id": "secure-anchor-region",
        "why": "A secure button was placed against a label or a texture. The game refuses that with an error, and whatever was drawing stops there. Place it against a frame. Looked for in files that make a secure button, whichever button the line places.",
        "found": "Butler Bags' Disenchant button (error on every draw since it shipped)",
        "with": SECURE_FILES,
        "regex": (r"\b\w*([bB]utton|[oO]verlay|[sS]ecure|[cC]over)\s*:\s*(SetPoint\(\s*[\"']\w+[\"']\s*,|SetAllPoints\()"
                  r"\s*[\w.]*([lL]abel|[tT]ext|[tT]exture|[iI]con|[sS]tripe|[gG]low|[fF]ontString)\s*[,)]"),
        "bad": "button:SetPoint(\"RIGHT\", heading.rightLabel, \"LEFT\", -8, 0)",
        "good": "button:SetPoint(\"RIGHT\", heading, \"RIGHT\", -(6 + wide + 8), 0)",
    },
]


LONG_OPEN = re.compile(r"\[(=*)\[")


def strip(line, in_long):
    """Drop comments and long [[ ]] strings from a line.

    in_long is False, or the "]]" (or "]==]") that ends the long comment or
    string the line starts in. Returns (code, in_long after the line).
    """
    out, i, quote = [], 0, None
    while i < len(line):
        if in_long:
            end = line.find(in_long, i)
            if end < 0:
                return "".join(out), in_long
            i, in_long = end + len(in_long), False
            continue
        ch = line[i]
        if quote:
            out.append(ch)
            if ch == "\\" and i + 1 < len(line):
                out.append(line[i + 1])
                i += 2
                continue
            if ch == quote:
                quote = None
            i += 1
            continue
        if ch in "\"'":
            quote = ch
            out.append(ch)
            i += 1
            continue
        if line.startswith("--", i):
            m = LONG_OPEN.match(line, i + 2)
            if not m:
                break
            in_long, i = "]" + m.group(1) + "]", m.end()
            continue
        m = LONG_OPEN.match(line, i) if ch == "[" else None
        if m:
            out.append('""')
            in_long, i = "]" + m.group(1) + "]", m.end()
            continue
        out.append(ch)
        i += 1
    return "".join(out), in_long


def hits(code, pattern):
    test = pattern.get("test")
    if test:
        return test(code)
    return re.search(pattern["regex"], code) is not None


def applies(pattern, rel, text=""):
    """Whether a pattern is looked for in the file at `rel`, holding `text`."""
    beside = pattern.get("with")
    if beside and not re.search(beside, text):
        return False
    files = pattern.get("files")
    if not files:
        return True
    if os.path.isabs(rel):
        rel = os.path.relpath(rel, ROOT)
    rel = os.path.normpath(rel).replace(os.sep, "/")
    return re.search(files, rel) is not None


def check_file(path, rel):
    found = []
    in_long = False
    with open(path, encoding="utf-8", errors="replace") as fh:
        text = fh.read()
    patterns = [p for p in PATTERNS if applies(p, rel, text)]
    for n, line in enumerate(text.split("\n"), 1):
        code, in_long = strip(line, in_long)
        if not code.strip():
            continue
        waived = set(WAIVER.findall(line))
        for p in patterns:
            if p["id"] not in waived and hits(code, p):
                found.append((rel, n, p, line.strip()))
    return found


def shipped_files():
    out = subprocess.run(["git", "ls-files", "*.lua"], cwd=ROOT, capture_output=True,
                         text=True, check=True).stdout.split()
    return [f for f in out if not f.startswith(SKIP_DIRS)]


def main(argv):
    files = argv or shipped_files()
    found = []
    for rel in files:
        path = rel if os.path.isabs(rel) else os.path.join(ROOT, rel)
        found.extend(check_file(path, rel))
    for rel, n, p, line in found:
        print(f"{rel}:{n}: [{p['id']}] {p['why']}")
        print(f"    {line[:160]}")
        print(f"    First found: {p['found']}.")
    if found:
        print(f"{len(found)} line(s) bring back a bug we fixed before. Fix them, or add "
              "'-- bug-pattern-ok: <id>' with the reason if the line is safe.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
