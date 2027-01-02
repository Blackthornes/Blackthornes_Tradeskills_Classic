"""Every known bug shape in check_bug_patterns.py is caught, and its fixed
form is not. Quiet when all pass."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_bug_patterns as cbp  # noqa: E402


def main():
    failures = []
    ids = set()
    for p in cbp.PATTERNS:
        if p["id"] in ids:
            failures.append(f"{p['id']}: the id is used twice")
        ids.add(p["id"])
        for key in ("why", "found", "bad", "good"):
            if not p.get(key):
                failures.append(f"{p['id']}: no '{key}'")
        bad, _ = cbp.strip(p["bad"], False)
        good, _ = cbp.strip(p["good"], False)
        if not cbp.hits(bad, p):
            failures.append(f"{p['id']}: misses its bad line: {p['bad']}")
        if cbp.hits(good, p):
            failures.append(f"{p['id']}: flags its good line: {p['good']}")
        # In a comment, or waived on the line, it is not flagged.
        commented, _ = cbp.strip("-- " + p["bad"], False)
        if cbp.hits(commented, p):
            failures.append(f"{p['id']}: flags a comment")
    # A long comment hides what is inside it.
    code, inside = cbp.strip("x = 1 --[[ TargetUnit(\"target\")", False)
    if not inside or "TargetUnit" in code:
        failures.append("a long comment's first line was read as code")
    code, inside = cbp.strip("TargetUnit(\"target\") ]] y = 2", "]]")
    if inside or "TargetUnit" in code or "y = 2" not in code:
        failures.append("a long comment's last line was read wrong")
    # "--" inside a string is not a comment.
    code, _ = cbp.strip("pcall(send, \"a -- b\", \"EMOTE\")", False)
    if "EMOTE" not in code:
        failures.append("a string with -- in it cut the line short")
    # A shape wrong only in the shared files is looked for there alone.
    shared = {"files": cbp.SHARED_FILES}
    if (not cbp.applies(shared, "UI/GlassLook.lua") or not cbp.applies(shared, "./UI/GlassLook.lua")
            or not cbp.applies(shared, os.path.join(cbp.ROOT, "UI", "GlassLook.lua"))
            or cbp.applies(shared, "UI/Widgets.lua")):
        failures.append("a pattern for the shared files reads the wrong files")
    # A pattern for secure buttons is looked for only where one is made.
    secure = {"with": cbp.SECURE_FILES}
    if (not cbp.applies(secure, "UI/A.lua", 'CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")')
            or cbp.applies(secure, "UI/A.lua", 'CreateFrame("Button", nil, frame)')):
        failures.append("a pattern for secure buttons reads the wrong files")
    for line in failures:
        print("FAIL", line)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
