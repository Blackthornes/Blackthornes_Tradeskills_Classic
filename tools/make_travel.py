"""Writes Data/Travel.lua: the flight masters, flights, docks and rides the
arrow plans a trip with (Logic/Travel.lua).

Run from the repository root with the Forever client's game tables exported
as CSV, one file per table, in one folder:

    python tools/make_travel.py <tables> <build>

It reads TaxiNodes (each flight master: its name, continent, spot and side),
TaxiPath (the flights between them), TaxiPathNode (the points each flight
goes through, for how long it is; looked for beside the tables or in their
extra/ folder) and GameObjects (the signs on the docks and zeppelin towers,
for where a boat or zeppelin leaves from). What it writes:

- flights[id] = { name, side, continent, north, west, zone }: every flight
  master of the Alliance ("A"), the Horde ("H") or both ("AH"). Rows the
  client keeps for transports, quest flights, tests and cut content are
  left out, and so are nodes neither side can use or
  no flight reaches.
- paths = { from, to, ... }: one flight a pair, between kept flight masters.
- lengths = { yards, ... }: how far each flight in paths really goes, along
  its points, one a pair in the same order; 0 when the tables have no points
  for it (the arrow then guesses from the straight line).
- docks[key] = { name, continent, north, west, zone }: where each boat and
  zeppelin leaves from, read from the sign or flight master that stands
  there (DOCKS below names which), or the boarding spot seen in game on a
  zone's map, which beats the tables' row. Never a made up spot.
- rides = { { a, b, kind, side }, ... }: the boats and zeppelins between
  docks, both ways.
- tram = { map, ends }: the Deeprun Tram, its own map in the tables (Map),
  and each end { key, name, zone, continent, north, west }. The Stormwind
  end is where the tables put a ghost who died on the tram (Map's corpse
  spot), which is the door you go in by. An end the tables don't place has
  no spot here; the addon learns it the first time you come out there.
- teleports[spell] = { name, side, continent, north, west, zone }: the Mage
  and Druid "Teleport:" spells a class learns (SpellName and
  SkillLineAbility on the Arcane and Balance lines), side from the races
  that learn it, spot the flight master in that town (TaxiNodes) until the
  addon sees where the spell really lands. A town with no flight master
  has no spot here and waits for that landing.

The client's world coordinates are kept as they are: north and west, in
yards, on continent 0 (Eastern Kingdoms) or 1 (Kalimdor), as
C_Map.GetWorldPosFromMapPos gives them.

Tables needed besides: Map, SpellName, SkillLineAbility.

Never edit the output by hand; rerun this when the client's tables change.
"""

import csv
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from check_package import PRIVATE  # noqa: E402

OUT = Path("Data/Travel.lua")

CONTINENTS = (0, 1)
ALLIANCE, HORDE = 1, 2
LEFT_OUT = ("Transport,", "Generic,", "Quest Path", "zzOLD", "Programmer Isle")

# Where each ride leaves from: the table row that stands there. "go" is a
# GameObjects ID (a dock's sign), "taxi" a TaxiNodes ID (the flight master
# or transport point at that dock, where the table has no sign). "seen" is
# the boarding spot read off the game's map in play, (UiMap ID, x, y) in
# percent; a spot seen in game beats the tables' row, which can be a road
# sign some way off.
DOCKS = [
    ("auberdine", "Auberdine", "Darkshore", ("go", 176364)),
    ("menethil", "Menethil Harbor", "Wetlands", ("go", 176369)),
    ("theramore", "Theramore", "Dustwallow Marsh", ("go", 21065)),
    ("ratchet", "Ratchet", "The Barrens", ("sign", "Maiden's Fancy")),
    ("bootybay", "Booty Bay", "Stranglethorn Vale", ("taxi", 18)),
    ("ruttheran", "Rut'theran Village", "Teldrassil", ("taxi", 27)),
    # The Orgrimmar tower has a platform for each zeppelin (2026-10-23).
    ("orgrimmar", "Orgrimmar", "Durotar", ("seen", (1411, 50.8, 13.7))),
    ("orgrimmargromgol", "Orgrimmar", "Durotar", ("seen", (1411, 50.6, 12.8))),
    # The Undercity tower's Orgrimmar platform; its Grom'gol one is on the
    # same tower and waits for a spot seen in game.
    ("undercity", "Undercity", "Tirisfal Glades", ("seen", (1420, 60.7, 58.8))),
    ("gromgol", "Grom'gol", "Stranglethorn Vale", ("taxi", 47)),
]

RIDES = [
    ("menethil", "theramore", "boat", "A"),
    ("menethil", "auberdine", "boat", "A"),
    ("auberdine", "ruttheran", "boat", "A"),
    ("bootybay", "ratchet", "boat", "AH"),
    ("orgrimmar", "undercity", "zeppelin", "H"),
    ("orgrimmargromgol", "gromgol", "zeppelin", "H"),
    ("undercity", "gromgol", "zeppelin", "H"),
]


# The Deeprun Tram: its map and its two ends, by the zone each opens into.
TRAM_MAP = 369
TRAM_ENDS = [
    ("stormwind", "Stormwind", "Stormwind City"),
    ("ironforge", "Ironforge", "Ironforge"),
]
# The end the tables place: the corpse spot of the tram's map.
TRAM_CORPSE_END = "stormwind"

# The class lines whose "Teleport:" spells take the caster to a town.
TELEPORT_LINES = {237: "Arcane", 574: "Balance"}
TELEPORT_PREFIX = "Teleport: "
ALLIANCE_RACES = (1 << 0) | (1 << 2) | (1 << 3) | (1 << 6)
HORDE_RACES = (1 << 1) | (1 << 4) | (1 << 5) | (1 << 7)


def rows(folder, name):
    with open(Path(folder) / f"{name}.csv", newline="", encoding="utf-8") as handle:
        return list(csv.DictReader(handle))


def private(text):
    return any(pattern.search(text) for _, pattern in PRIVATE)


def side_of(row):
    flags = int(row["Flags"] or 0)
    side = ""
    if flags & ALLIANCE or int(row["MountCreatureID_1"] or 0):
        side += "A"
    if flags & HORDE or int(row["MountCreatureID_0"] or 0):
        side += "H"
    return side


def zone_of(name):
    return name.split(", ", 1)[1] if ", " in name else name


def read_flights(folder):
    flights = {}
    for row in rows(folder, "TaxiNodes"):
        name = row["Name_lang"].strip()
        continent = int(row["ContinentID"] or -1)
        if not name or name.startswith(LEFT_OUT) or continent not in CONTINENTS:
            continue
        if private(name):
            continue
        side = side_of(row)
        north, west = float(row["Pos_0"]), float(row["Pos_1"])
        if not side or (north == 0 and west == 0):
            continue
        flights[int(row["ID"])] = (name, side, continent, round(north, 1), round(west, 1), zone_of(name))
    return flights


def read_paths(folder, flights):
    """Each flight between kept flight masters: { (from, to): path ID }."""
    paths = {}
    for row in rows(folder, "TaxiPath"):
        a, b = int(row["FromTaxiNode"]), int(row["ToTaxiNode"])
        if a in flights and b in flights and a != b:
            paths.setdefault((a, b), int(row["ID"]))
    return paths


def path_nodes(folder):
    for place in (Path(folder), Path(folder) / "extra"):
        if (place / "TaxiPathNode.csv").exists():
            return rows(place, "TaxiPathNode")
    raise SystemExit("make_travel: no TaxiPathNode.csv beside the tables or in extra/")


def read_lengths(folder, wanted):
    """How far each path goes, in yards, along its points: { path ID: yards }.
    A step to another continent is a jump, not flown, so it adds nothing."""
    points = {}
    for row in path_nodes(folder):
        path = int(row["PathID"])
        if path in wanted:
            points.setdefault(path, []).append((
                int(row["NodeIndex"]), int(row["ContinentID"]),
                float(row["Loc_0"]), float(row["Loc_1"]), float(row["Loc_2"]),
            ))
    lengths = {}
    for path, nodes in points.items():
        nodes.sort()
        yards = 0.0
        for before, after in zip(nodes, nodes[1:]):
            if before[1] == after[1]:
                yards += sum((after[i] - before[i]) ** 2 for i in (2, 3, 4)) ** 0.5
        lengths[path] = round(yards)
    return lengths


def seen_spot(maps, ui_map, x, y):
    """A spot on a zone's map (percent, as the game shows it) in world
    north and west, by the map's corners in UiMapAssignment."""
    row = maps.get(ui_map)
    if not row:
        return None
    north_lo, west_lo = float(row["Region_0"]), float(row["Region_1"])
    north_hi, west_hi = float(row["Region_3"]), float(row["Region_4"])
    north = north_hi - (y / 100) * (north_hi - north_lo)
    west = west_hi - (x / 100) * (west_hi - west_lo)
    return int(row["MapID"]), round(north, 1), round(west, 1)


def read_docks(folder):
    signs = {int(row["ID"]): row for row in rows(folder, "GameObjects")}
    by_name = {}
    for row in signs.values():
        by_name.setdefault(row["Name_lang"].split(" - ")[0].strip(), row)
    nodes = {int(row["ID"]): row for row in rows(folder, "TaxiNodes")}
    maps = {
        int(row["UiMapID"]): row
        for row in rows(folder, "UiMapAssignment")
        if int(row["OrderIndex"] or 0) == 0
    }

    docks = {}
    for key, name, zone, (kind, ref) in DOCKS:
        if kind == "seen":
            spot = seen_spot(maps, *ref)
            if not spot:
                raise SystemExit(f"make_travel: no map for the {name} dock ({kind} {ref})")
            docks[key] = (name,) + spot + (zone,)
            continue
        if kind == "go":
            row = signs.get(ref)
            continent = row and int(row["OwnerID"])
        elif kind == "sign":
            row = by_name.get(ref)
            continent = row and int(row["OwnerID"])
        else:
            row = nodes.get(ref)
            continent = row and int(row["ContinentID"])
        if not row:
            raise SystemExit(f"make_travel: no row for the {name} dock ({kind} {ref})")
        docks[key] = (name, continent, round(float(row["Pos_0"]), 1), round(float(row["Pos_1"]), 1), zone)
    return docks


def read_tram(folder):
    """The tram's ends: { key: (name, zone, continent, north, west) }, the
    spot 0, 0, 0 where the tables don't place it."""
    row = next((r for r in rows(folder, "Map") if int(r["ID"]) == TRAM_MAP), None)
    if not row:
        raise SystemExit(f"make_travel: no Map row {TRAM_MAP} for the tram")
    ends = {}
    for key, name, zone in TRAM_ENDS:
        spot = (0, 0.0, 0.0)
        if key == TRAM_CORPSE_END:
            spot = (int(row["CorpseMapID"]), round(float(row["Corpse_0"]), 1), round(float(row["Corpse_1"]), 1))
            if spot[0] not in CONTINENTS or (spot[1] == 0 and spot[2] == 0):
                raise SystemExit("make_travel: the tram's corpse spot is not on a continent")
        ends[key] = (name, zone) + spot
    return ends


def side_of_races(mask):
    mask = int(mask or 0) & 0xFFFFFFFF
    if mask == 0 or mask == 0xFFFFFFFF:
        return "AH"
    side = ("A" if mask & ALLIANCE_RACES else "") + ("H" if mask & HORDE_RACES else "")
    return side or "AH"


def read_teleports(folder):
    """{ spell: (name, side, continent, north, west, zone) }."""
    names = {int(r["ID"]): r["Name_lang"] for r in rows(folder, "SpellName")}
    nodes = sorted(rows(folder, "TaxiNodes"), key=lambda r: int(r["ID"]))
    teleports = {}
    for row in rows(folder, "SkillLineAbility"):
        spell = int(row["Spell"])
        name = names.get(spell, "")
        if int(row["SkillLine"]) not in TELEPORT_LINES or not name.startswith(TELEPORT_PREFIX):
            continue
        town = name[len(TELEPORT_PREFIX):].strip()
        spot = (0, 0.0, 0.0, town)
        for node in nodes:
            node_name = node["Name_lang"].strip()
            if node_name.split(",")[0].strip() != town or int(node["ContinentID"] or -1) not in CONTINENTS:
                continue
            if not side_of(node):
                continue
            spot = (int(node["ContinentID"]), round(float(node["Pos_0"]), 1), round(float(node["Pos_1"]), 1),
                    zone_of(node_name))
            break
        teleports[spell] = (town, side_of_races(row["RaceMasks_0"])) + spot
    return teleports


def lua_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def write(build, flights, paths, lengths, docks, tram, teleports):
    out = [
        "-- Blackthornes Farmer -- Data/Travel.lua",
        "-- Generated by tools/make_travel.py from the Forever client's game tables",
        f"-- (build {build}); never edit by hand. Flight masters, flights, docks,",
        "-- rides, the tram and class teleports only, for the arrow's trips",
        "-- (Logic/Travel.lua).",
        "",
        "local _, ns = ...",
        "",
        "ns.TRAVEL_DATA = {",
        f"    build = {lua_string(build)},",
        "",
        "    -- [node] = { name, side, continent, north, west, zone }",
        "    flights = {",
    ]
    for node in sorted(flights):
        name, side, continent, north, west, zone = flights[node]
        out.append(f"        [{node}] = {{ {lua_string(name)}, \"{side}\", {continent}, {north}, {west}, {lua_string(zone)} }},")
    out += ["    },", "", "    -- from, to: one flight a pair.", "    paths = {"]
    for index in range(0, len(paths), 8):
        chunk = paths[index:index + 8]
        out.append("        " + " ".join(f"{a}, {b}," for a, b in chunk))
    out += ["    },", "", "    -- How far each flight above goes, yards, in the same order (0: not known).", "    lengths = {"]
    for index in range(0, len(paths), 12):
        chunk = paths[index:index + 12]
        out.append("        " + " ".join(f"{lengths.get(pair, 0)}," for pair in chunk))
    out += ["    },", "", "    -- [key] = { name, continent, north, west, zone }", "    docks = {"]
    for key in sorted(docks):
        name, continent, north, west, zone = docks[key]
        out.append(f"        {key} = {{ {lua_string(name)}, {continent}, {north}, {west}, {lua_string(zone)} }},")
    out += ["    },", "", "    -- { a, b, kind, side }: both ways.", "    rides = {"]
    for a, b, kind, side in RIDES:
        out.append(f"        {{ \"{a}\", \"{b}\", \"{kind}\", \"{side}\" }},")
    out += ["    },", "",
            "    -- The Deeprun Tram: its map, and each end { key, name, zone, continent, north, west }",
            "    -- An end with no spot is learned in play.",
            "    tram = {", f"        map = {TRAM_MAP},", "        ends = {"]
    for key, _, _ in TRAM_ENDS:
        name, zone, continent, north, west = tram[key]
        if north == 0 and west == 0:
            out.append(f"            {{ \"{key}\", {lua_string(name)}, {lua_string(zone)} }},")
        else:
            out.append(f"            {{ \"{key}\", {lua_string(name)}, {lua_string(zone)}, {continent}, {north}, {west} }},")
    out += ["        },", "    },", "",
            "    -- [spell] = { town, side, continent, north, west, zone }: Mage and Druid teleports;",
            "    -- the spot is the town's flight master until the landing is seen (none: learned).",
            "    teleports = {"]
    for spell in sorted(teleports):
        town, side, continent, north, west, zone = teleports[spell]
        if north == 0 and west == 0:
            out.append(f"        [{spell}] = {{ {lua_string(town)}, \"{side}\" }},")
        else:
            out.append(f"        [{spell}] = {{ {lua_string(town)}, \"{side}\", {continent}, {north}, {west}, {lua_string(zone)} }},")
    out += ["    },", "}", ""]
    OUT.write_text("\n".join(out), encoding="utf-8", newline="\n")


def main(argv):
    if len(argv) != 3:
        raise SystemExit("usage: python tools/make_travel.py <tables> <build>")
    folder, build = argv[1], argv[2]
    flights = read_flights(folder)
    ids = read_paths(folder, flights)
    paths = sorted(ids)
    # A flight master no flight reaches is no use on a trip.
    used = {node for pair in paths for node in pair}
    flights = {node: row for node, row in flights.items() if node in used}
    by_path = read_lengths(folder, set(ids.values()))
    lengths = {pair: by_path[ids[pair]] for pair in paths if ids[pair] in by_path}
    docks = read_docks(folder)
    tram = read_tram(folder)
    teleports = read_teleports(folder)
    write(build, flights, paths, lengths, docks, tram, teleports)
    print(f"make_travel: {len(flights)} flight masters, {len(paths)} flights "
          f"({len(lengths)} with their real length), {len(docks)} docks, "
          f"{len(teleports)} teleports -> {OUT}")


if __name__ == "__main__":
    main(sys.argv)
