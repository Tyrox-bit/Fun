"""
LOCKDOWN - Python reference implementation of the layout generator + layout validator.

This file mirrors src/server/MapGenerator/LayoutGenerator.luau, LayoutGraph.luau,
LayoutValidator.luau and src/shared/RNG.luau / SeedUtilities.luau / MapConfiguration.luau
statement by statement (same RNG, same iteration order). It exists because the Luau code
cannot be executed outside Roblox Studio in this repository's tooling; it lets the
*algorithm* be tested over thousands of seeds. Keep both in sync when changing either.

Usage: python3 tools/sim/run_tests.py
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DATA = os.path.join(ROOT, "src", "shared", "Data")

U32 = 4294967296

# ---------------------------------------------------------------- RNG / seeds (RNG.luau)

def mul32(a, b):
    ah, al = a // 65536, a % 65536
    bh, bl = b // 65536, b % 65536
    hi = (ah * bl + al * bh) % 65536
    return (hi * 65536 + al * bl) % U32


def fmix32(h):
    h = h % U32
    h ^= h >> 16
    h = mul32(h, 0x85EBCA6B)
    h ^= h >> 13
    h = mul32(h, 0xC2B2AE35)
    h ^= h >> 16
    return h


def hash_string(s):
    h = 2166136261
    for ch in s.encode("utf-8"):
        h ^= ch
        h = mul32(h, 16777619)
    return h


def derive_seed(seed, stream, index=0):
    h = fmix32((seed % U32) ^ hash_string(stream))
    h = fmix32((h + mul32((index + 1) % U32, 0x9E3779B9)) % U32)
    return h


class RNG:
    def __init__(self, seed):
        s = fmix32(seed % U32)
        if s == 0:
            s = 0x9E3779B9
        self.state = s

    def next_u32(self):
        x = self.state
        x ^= (x << 13) % U32
        x ^= x >> 17
        x ^= (x << 5) % U32
        self.state = x
        return x

    def float(self):
        return self.next_u32() / U32

    def int(self, a, b):
        if b <= a:
            return a
        return a + math.floor(self.float() * (b - a + 1))

    def chance(self, p):
        return self.float() < p

    def shuffle(self, t):
        n = len(t)
        for i in range(n, 1, -1):
            j = self.int(1, i)
            t[i - 1], t[j - 1] = t[j - 1], t[i - 1]
        return t

    def weighted_index(self, weights):
        total = 0.0
        for w in weights:
            total += w
        if total <= 0:
            return 1
        r = self.float() * total
        acc = 0.0
        for i, w in enumerate(weights):
            acc += w
            if r < acc:
                return i + 1
        return len(weights)


# ---------------------------------------------------------------- data / config

def load_json(name):
    with open(os.path.join(DATA, name), "r", encoding="utf-8") as f:
        return json.load(f)


CATALOG = load_json("ModuleCatalog.json")
LEVELS = load_json("LevelDefinitions.json")
DEFAULTS = load_json("GenerationDefaults.json")

DIRS = [(1, 0), (0, 1), (-1, 0), (0, -1)]  # E S W N
SIDES = {"E": 0, "S": 1, "W": 2, "N": 3}
SPECIAL_KINDS = {"secret": True, "security": True, "cell": True, "blast": True}
KIND_PRIORITY = {"security": 9, "cell": 8, "blast": 7, "secret": 6, "door": 5, "double": 4, "arch": 3, "stair": 2, "open": 1}


def opp(d):
    return (d + 2) % 4


def cell_key(x, y, z):
    return ((y + 8) * 2048 + (z + 1024)) * 2048 + (x + 1024)


def rot_xz(x, z, r):
    for _ in range(r):
        x, z = -z, x
    return x, z


def prepare_module(m):
    sx, sy, sz = m["size"]
    cells = []
    for y in range(sy):
        for z in range(sz):
            for x in range(sx):
                cells.append((x, y, z))
    sockets = []
    for i, s in enumerate(m["s"]):
        side = SIDES[s[0]]
        idx = s[1]
        kind = s[2]
        storey = s[3] if len(s) > 3 else 0
        width = s[4] if len(s) > 4 else CATALOG["socketDefaults"][kind]
        if side == 0:
            c = (sx - 1, storey, idx)
        elif side == 1:
            c = (idx, storey, sz - 1)
        elif side == 2:
            c = (0, storey, idx)
        else:
            c = (idx, storey, 0)
        sockets.append({"x": c[0], "y": c[1], "z": c[2], "d": side, "kind": kind, "w": width, "index": i + 1})
    rots = []
    for r in range(4):
        rc = []
        minx, minz = 10 ** 9, 10 ** 9
        for (x, y, z) in cells:
            rx, rz = rot_xz(x, z, r)
            rc.append((rx, y, rz))
            minx = min(minx, rx)
            minz = min(minz, rz)
        rc = [(x - minx, y, z - minz) for (x, y, z) in rc]
        rs = []
        for s in sockets:
            rx, rz = rot_xz(s["x"], s["z"], r)
            rs.append({"x": rx - minx, "y": s["y"], "z": rz - minz, "d": (s["d"] + r) % 4,
                       "kind": s["kind"], "w": s["w"], "index": s["index"]})
        rots.append({"cells": rc, "sockets": rs})
    tags = {}
    for t in m.get("tags", []):
        tags[t] = True
    return {
        "id": m["id"], "type": m["type"], "cat": m["cat"], "tags": tags, "levels": m["levels"],
        "size": m["size"], "ceil": m.get("ceil"), "weight": m.get("weight", 1.0),
        "max": m.get("max", 999), "requiredOnly": m.get("req") == "only",
        "loot": m.get("loot", 0), "hide": m.get("hide", 0), "craft": m.get("craft", 0),
        "sockets": sockets, "rots": rots, "cellCount": len(cells),
    }


MODULES = [prepare_module(m) for m in CATALOG["modules"]]
MODULE_BY_ID = {m["id"]: m for m in MODULES}


def get_level(level_id):
    for lv in LEVELS["levels"]:
        if lv["id"] == level_id:
            return lv
    raise KeyError(level_id)


def resolve_config(level_id, seed, size="Medium", difficulty="Normal", players=1):
    """Mirror of MapConfiguration.resolve"""
    lv = get_level(level_id)
    sf = DEFAULTS["sizes"][size]
    diff = DEFAULTS["difficulties"][difficulty]
    req = DEFAULTS["requirements"]
    root = math.sqrt(sf)
    players = max(1, min(4, players))
    counts = {}
    counts["Containment"] = req["containmentCells"]
    counts["SafeRoom"] = max(req["minSafeRooms"], round_half(diff["safeRooms"] * root) + lv["safeRoomMod"])
    counts["Workshop"] = max(req["minWorkshops"], round_half(diff["workshops"] * root) + lv["workshopMod"])
    counts["Storage"] = max(req["minStorage"], round_half((diff["storageBase"] + req["storagePerPlayer"] * players) * diff["supplyMult"] * root))
    counts["Security"] = req["securityRooms"] + (1 if sf >= req["securityRoomsLargeBonusAt"] else 0)
    counts["Technical"] = max(3, round_half(req["technicalRooms"] * root))
    counts["SupplyLift"] = req["supplyLifts"]
    counts["Secret"] = diff["secretRooms"]
    counts["VerticalLink"] = req["stairsPerStoreyLink"] * (lv["storeys"] - 1)
    target = round_half(lv["baseTargetCells"] * sf)
    grid_half = round_half(lv["gridHalf"] * math.sqrt(max(1.0, sf)))
    return {
        "level": lv, "levelId": level_id, "seed": seed % U32, "size": size, "sizeFactor": sf,
        "difficulty": difficulty, "players": players, "targetCells": target, "gridHalf": grid_half,
        "counts": counts,
        "craftingSlots": counts["Workshop"] * 2 + req["craftingStationsExtra"],
        "lootSlots": round_half((req["lootBase"] + req["lootPerPlayer"] * players) * diff["supplyMult"] * sf),
        "loopTarget": max(4, round_half(lv["loopsPer100"] * target / 100 * diff["loopMult"])),
        "spacing": DEFAULTS["spacing"],
        "retry": DEFAULTS["retry"],
        "validation": DEFAULTS["validation"],
        "transportMinWidth": req["transportMinWidth"],
        "hideSlots": round_half(req["hideSpotsPer100Cells"] * target / 100),
    }


def round_half(v):
    return math.floor(v + 0.5)


# ---------------------------------------------------------------- layout generator

class Layout:
    def __init__(self, cfg, attempt):
        self.cfg = cfg
        self.lv = cfg["level"]
        self.rng = RNG(derive_seed(cfg["seed"], "layout", attempt))
        self.attempt = attempt
        self.placements = []      # list of placement dicts (id = index+1)
        self.connections = []     # list of connection dicts
        self.occ = {}             # cell_key -> placement id
        self.frontier = []
        self.cells_total = 0
        self.room_cells = 0
        self.storey_cells = [0] * self.lv["storeys"]
        self.next_run = 0
        self.tag_counts = {}
        self.module_counts = {}
        self.log = []
        self.modules = [m for m in MODULES if self.lv["id"] in m["levels"]]
        self.class_by_id = {c["id"]: c for c in self.lv["corridorClasses"]}

    # ---- helpers
    def in_bounds(self, x, y, z):
        h = self.cfg["gridHalf"]
        return -h <= x < h and -h <= z < h and 0 <= y < self.lv["storeys"]

    def free(self, x, y, z):
        return self.in_bounds(x, y, z) and cell_key(x, y, z) not in self.occ

    def new_placement(self, kind, cells, **kw):
        p = {"id": len(self.placements) + 1, "kind": kind, "cells": cells, "conns": [], "removed": False}
        p.update(kw)
        self.placements.append(p)
        for (x, y, z) in cells:
            self.occ[cell_key(x, y, z)] = p["id"]
            self.storey_cells[y] += 1
        self.cells_total += len(cells)
        if kind == "module":
            m = MODULE_BY_ID[p["moduleId"]]
            if m["cat"] not in ("corridorPiece", "stairs", "ladder"):
                self.room_cells += len(cells)
            for t in sorted(m["tags"].keys()):
                self.tag_counts[t] = self.tag_counts.get(t, 0) + 1
            self.module_counts[m["id"]] = self.module_counts.get(m["id"], 0) + 1
        return p

    def remove_placement(self, p):
        p["removed"] = True
        for (x, y, z) in p["cells"]:
            del self.occ[cell_key(x, y, z)]
            self.storey_cells[y] -= 1
        self.cells_total -= len(p["cells"])
        if p["kind"] == "module":
            m = MODULE_BY_ID[p["moduleId"]]
            if m["cat"] not in ("corridorPiece", "stairs", "ladder"):
                self.room_cells -= len(p["cells"])
            for t in sorted(m["tags"].keys()):
                self.tag_counts[t] = self.tag_counts.get(t, 0) - 1
            self.module_counts[m["id"]] = self.module_counts.get(m["id"], 0) - 1
        for cid in list(p["conns"]):
            c = self.connections[cid - 1]
            c["removed"] = True
            other = self.placements[(c["b"] if c["a"] == p["id"] else c["a"]) - 1]
            other["conns"].remove(cid)
            if other["kind"] == "module":
                sidx = c["sb"] if c["a"] == p["id"] else c["sa"]
                other["sockUsed"][sidx] = False
        p["conns"] = []

    def socket_info(self, p, sock_index):
        """world socket info for module placement"""
        m = MODULE_BY_ID[p["moduleId"]]
        for s in m["rots"][p["rot"]]["sockets"]:
            if s["index"] == sock_index:
                return {"x": p["origin"][0] + s["x"], "y": p["origin"][1] + s["y"], "z": p["origin"][2] + s["z"],
                        "d": s["d"], "kind": s["kind"], "w": s["w"]}
        return None

    def placement_ceil(self, p):
        if p["kind"] == "corridor":
            return self.class_by_id[p["cls"]]["ceil"]
        m = MODULE_BY_ID[p["moduleId"]]
        return m["ceil"] or self.lv["roomCeil"]

    def connect(self, pa, sa, pb, sb, kind_a, w_a, kind_b, w_b, cell_a, d_a):
        ka = KIND_PRIORITY.get(kind_a, 1)
        kb = KIND_PRIORITY.get(kind_b, 1)
        kind = kind_a if ka >= kb else kind_b
        width = min(w_a, w_b)
        if kind in ("door", "security", "cell", "secret"):
            height = 8.5
        elif kind in ("double", "blast"):
            height = 9.5
        else:
            height = min(self.placement_ceil(pa), self.placement_ceil(pb))
        if kind == "stair":
            height = min(self.placement_ceil(pa), self.placement_ceil(pb), 10)
        c = {"id": len(self.connections) + 1, "a": pa["id"], "b": pb["id"], "sa": sa, "sb": sb,
             "kind": kind, "width": width, "height": height, "cell": cell_a, "d": d_a, "removed": False}
        self.connections.append(c)
        pa["conns"].append(c["id"])
        pb["conns"].append(c["id"])
        if pa["kind"] == "module" and sa > 0:
            pa["sockUsed"][sa] = True
        if pb["kind"] == "module" and sb > 0:
            pb["sockUsed"][sb] = True
        return c

    def connected_to(self, pa, pb):
        for cid in pa["conns"]:
            c = self.connections[cid - 1]
            if (c["a"] == pb["id"]) or (c["b"] == pb["id"]):
                return True
        return False

    def add_frontier(self, owner, x, y, z, d, kind, w, fwd, sock):
        self.frontier.append({"owner": owner["id"], "x": x, "y": y, "z": z, "d": d, "kind": kind, "w": w,
                              "fwd": fwd, "sock": sock, "tries": 0})

    def frontier_valid(self, f):
        p = self.placements[f["owner"] - 1]
        if p["removed"]:
            return False
        if p["kind"] == "module" and p["sockUsed"][f["sock"]]:
            return False
        dx, dz = DIRS[f["d"]]
        return self.free(f["x"] + dx, f["y"], f["z"] + dz)

    def remove_frontier_at(self, i):
        last = len(self.frontier) - 1
        self.frontier[i] = self.frontier[last]
        self.frontier.pop()

    def frontier_weight(self, f):
        p = self.placements[f["owner"] - 1]
        if p["kind"] == "corridor":
            w = self.lv["forwardWeight"] if f["fwd"] else self.lv["sideWeight"]
        else:
            w = self.lv["roomSocketWeight"]
        share = self.cells_total / len(self.storey_cells)
        if self.storey_cells[f["y"]] < share * 0.7:
            w = w * 1.6
        return w

    def pick_frontier(self):
        n = len(self.frontier)
        if n == 0:
            return 0
        if self.rng.chance(self.lv["recentBias"]):
            lo = max(1, n - 11)
        else:
            lo = 1
        weights = []
        for i in range(lo, n + 1):
            weights.append(self.frontier_weight(self.frontier[i - 1]))
        k = self.rng.weighted_index(weights)
        return lo + k - 1  # 1-based index

    # ---- module fitting
    def kinds_compatible(self, owner, f_kind, s_kind):
        if owner["kind"] == "corridor":
            return True
        if f_kind in SPECIAL_KINDS or s_kind in SPECIAL_KINDS:
            return False
        return True

    def find_fit(self, m, owner, cx, cy, cz, d, f_kind, extra, want_y=None):
        """Socket at owner cell (cx,cy,cz) facing d. Returns fit or None."""
        dx, dz = DIRS[d]
        tx, ty, tz = cx + dx, cy, cz + dz
        need = opp(d)
        rots = self.rng.shuffle([0, 1, 2, 3])
        for r in rots:
            rd = m["rots"][r]
            for s in rd["sockets"]:
                if s["d"] == need and self.kinds_compatible(owner, f_kind, s["kind"]):
                    ox, oy, oz = tx - s["x"], ty - s["y"], tz - s["z"]
                    ok = want_y is None or oy == want_y
                    for (x, y, z) in rd["cells"]:
                        wx, wy, wz = ox + x, oy + y, oz + z
                        if (not self.free(wx, wy, wz)) or (extra is not None and cell_key(wx, wy, wz) in extra):
                            ok = False
                            break
                    if ok:
                        return {"rot": r, "origin": (ox, oy, oz), "sock": s["index"], "sockKind": s["kind"], "sockW": s["w"]}
        return None

    def commit_module(self, m, fit, owner, f, label=None):
        rd = m["rots"][fit["rot"]]
        ox, oy, oz = fit["origin"]
        cells = [(ox + x, oy + y, oz + z) for (x, y, z) in rd["cells"]]
        p = self.new_placement("module", cells, moduleId=m["id"], rot=fit["rot"], origin=fit["origin"],
                               sockUsed={s["index"]: False for s in rd["sockets"]}, label=label)
        owner_sock = f["sock"] if owner["kind"] == "module" else 0
        self.connect(owner, owner_sock, p, fit["sock"], f["kind"], f["w"], fit["sockKind"], fit["sockW"],
                     (f["x"], f["y"], f["z"]), f["d"])
        for s in rd["sockets"]:
            if s["index"] != fit["sock"]:
                self.add_frontier(p, ox + s["x"], oy + s["y"], oz + s["z"], s["d"], s["kind"], s["w"], False, s["index"])
        return p

    def choose_class(self, owner, allow_duct=False):
        if owner["kind"] == "corridor" and self.rng.chance(self.lv["keepClassChance"]):
            if allow_duct or self.class_by_id[owner["cls"]]["style"] != "duct":
                return owner["cls"]
        classes = self.lv["corridorClasses"]
        weights = []
        for c in classes:
            if c["style"] == "duct" and not allow_duct:
                weights.append(0.0)
            else:
                weights.append(c["weight"])
        idx = self.rng.weighted_index(weights)
        return classes[idx - 1]["id"]

    def lay_corridor(self, owner, f, cells, cls):
        self.next_run += 1
        run = self.next_run
        cw = self.class_by_id[cls]["w"]
        prev = None
        made = []
        for i, (x, y, z) in enumerate(cells):
            p = self.new_placement("corridor", [(x, y, z)], cls=cls, run=run, runIndex=i + 1)
            if prev is None:
                owner_sock = f["sock"] if owner["kind"] == "module" else 0
                self.connect(owner, owner_sock, p, 0, f["kind"], f["w"], "open", cw, (f["x"], f["y"], f["z"]), f["d"])
            else:
                pw = self.class_by_id[prev["cls"]]["w"]
                self.connect(prev, 0, p, 0, "open", pw, "open", cw, prev["cells"][0], f["d"])
            made.append(p)
            prev = p
        d = f["d"]
        for p in made:
            (x, y, z) = p["cells"][0]
            self.add_frontier(p, x, y, z, (d + 1) % 4, "open", cw, False, 0)
            self.add_frontier(p, x, y, z, (d + 3) % 4, "open", cw, False, 0)
        (x, y, z) = made[-1]["cells"][0]
        self.add_frontier(made[-1], x, y, z, d, "open", cw, True, 0)
        return made

    def extend_corridor(self, owner, f, length=None):
        if length is None:
            length = self.rng.int(self.lv["runLength"][0], self.lv["runLength"][1])
        dx, dz = DIRS[f["d"]]
        cells = []
        for i in range(1, length + 1):
            x, y, z = f["x"] + dx * i, f["y"], f["z"] + dz * i
            if not self.free(x, y, z):
                break
            cells.append((x, y, z))
        if len(cells) == 0:
            return None
        cls = self.choose_class(owner)
        return self.lay_corridor(owner, f, cells, cls)

    def general_candidates(self):
        res = []
        for m in self.modules:
            if (not m["requiredOnly"]) and self.module_counts.get(m["id"], 0) < m["max"]:
                res.append(m)
        return res

    def place_general(self, owner, f):
        cands = self.general_candidates()
        for _ in range(4):
            if len(cands) == 0:
                return None
            idx = self.rng.weighted_index([m["weight"] for m in cands])
            m = cands[idx - 1]
            fit = self.find_fit(m, owner, f["x"], f["y"], f["z"], f["d"], f["kind"], None)
            if fit is not None:
                return self.commit_module(m, fit, owner, f)
        return None

    # ---- required scheduling
    def required_modules(self, tag):
        res = []
        for m in self.modules:
            if m["tags"].get(tag) and m["cat"] in ("room", "stairs", "hall", "ladder"):
                if tag == "VerticalLink" and m["cat"] != "stairs":
                    continue
                res.append(m)
        return res

    def spacing_ok(self, tag, fit, m, factor):
        sp = self.cfg["spacing"].get(tag, 0) * factor
        if sp <= 0:
            return True
        rd = m["rots"][fit["rot"]]
        ox, oy, oz = fit["origin"]
        cx = ox + (m["size"][0] if fit["rot"] % 2 == 0 else m["size"][2]) / 2
        cz = oz + (m["size"][2] if fit["rot"] % 2 == 0 else m["size"][0]) / 2
        for p in self.placements:
            if p["removed"] or p["kind"] != "module":
                continue
            pm = MODULE_BY_ID[p["moduleId"]]
            if not pm["tags"].get(tag):
                continue
            px = p["origin"][0] + (pm["size"][0] if p["rot"] % 2 == 0 else pm["size"][2]) / 2
            pz = p["origin"][2] + (pm["size"][2] if p["rot"] % 2 == 0 else pm["size"][0]) / 2
            dist = abs(px - cx) + abs(pz - cz) + abs(p["origin"][1] - oy) * 4
            if dist < sp:
                return False
        return True

    def try_required_at(self, item, fidx, spacing_factor, allow_stub):
        f = self.frontier[fidx - 1]
        if not self.frontier_valid(f):
            return None
        owner = self.placements[f["owner"] - 1]
        if item["tag"] == "Secret" and owner["kind"] != "corridor":
            return None
        cands = item["modules"]
        idx = self.rng.weighted_index([m["weight"] for m in cands])
        m = cands[idx - 1]
        fit = self.find_fit(m, owner, f["x"], f["y"], f["z"], f["d"], f["kind"], None)
        if fit is not None and self.spacing_ok(item["tag"], fit, m, spacing_factor):
            return self.commit_module(m, fit, owner, f, self.next_label(item["tag"]))
        if allow_stub and owner["kind"] == "corridor" and item["tag"] != "Secret":
            return self.try_with_stub(m, owner, f, item, spacing_factor)
        return None

    def try_with_stub(self, m, owner, f, item, spacing_factor):
        dx, dz = DIRS[f["d"]]
        stub = []
        extra = {}
        for i in range(1, 5):
            x, y, z = f["x"] + dx * i, f["y"], f["z"] + dz * i
            if not self.free(x, y, z):
                return None
            stub.append((x, y, z))
            extra[cell_key(x, y, z)] = True
            if i >= 2:
                fit = self.find_fit(m, owner, x, y, z, f["d"], "open", extra)
                if fit is not None and (item is None or self.spacing_ok(item["tag"], fit, m, spacing_factor)):
                    made = self.lay_corridor(owner, f, stub, self.choose_class(owner))
                    last = made[-1]
                    nf = {"x": x, "y": y, "z": z, "d": f["d"], "kind": "open", "w": self.class_by_id[last["cls"]]["w"], "sock": 0}
                    return self.commit_module(m, fit, last, nf, self.next_label(item["tag"]) if item else None)
        return None

    def build_required_items(self):
        items = []
        counts = self.cfg["counts"]
        order = ["VerticalLink", "Containment", "SafeRoom", "Workshop", "Storage", "Security", "Technical", "SupplyLift", "Secret"]
        for tag in order:
            mods = self.required_modules(tag)
            n = counts.get(tag, 0)
            if n > 0 and len(mods) == 0:
                self.log.append("no modules for required tag " + tag)
            if len(mods) > 0:
                for k in range(1, n + 1):
                    items.append({"tag": tag, "k": k, "modules": mods, "fails": 0, "threshold": 0})
        vertical = [it for it in items if it["tag"] == "VerticalLink"]
        rest = [it for it in items if it["tag"] != "VerticalLink"]
        self.rng.shuffle(rest)
        target = self.cfg["targetCells"]
        for i, it in enumerate(vertical):
            it["threshold"] = math.floor(target * (0.05 + 0.4 * (i + 0.5) / max(1, len(vertical))))
        for i, it in enumerate(rest):
            it["threshold"] = math.floor(target * (0.04 + 0.86 * (i + 0.5) / max(1, len(rest))))
        return vertical + rest

    def item_satisfied(self, item):
        return self.tag_counts.get(item["tag"], 0) >= item["k"]

    def next_label(self, tag):
        if tag == "Containment":
            return "ABCDEFGH"[self.tag_counts.get("Containment", 0)]
        return None

    # ---- phases
    def place_start(self):
        starts = [m for m in self.modules if m["cat"] == "start"]
        m = starts[self.rng.int(1, len(starts)) - 1]
        r = self.rng.int(0, 3)
        rd = m["rots"][r]
        sy = self.lv["startStorey"]
        w = max(c[0] for c in rd["cells"]) + 1
        d = max(c[2] for c in rd["cells"]) + 1
        ox, oz = -(w // 2), -(d // 2)
        cells = [(ox + x, sy + y, oz + z) for (x, y, z) in rd["cells"]]
        p = self.new_placement("module", cells, moduleId=m["id"], rot=r, origin=(ox, sy, oz),
                               sockUsed={s["index"]: False for s in rd["sockets"]}, label=None)
        for s in rd["sockets"]:
            self.add_frontier(p, ox + s["x"], sy + s["y"], oz + s["z"], s["d"], s["kind"], s["w"], False, s["index"])
        self.start = p
        return p

    def grow(self, items):
        target = self.cfg["targetCells"]
        max_iter = target * self.cfg["retry"]["growthIterationsPerCell"]
        it = 0
        while self.cells_total < target and it < max_iter and len(self.frontier) > 0:
            it += 1
            fidx = self.pick_frontier()
            f = self.frontier[fidx - 1]
            if not self.frontier_valid(f):
                self.remove_frontier_at(fidx - 1)
                continue
            # required items that are due
            placed = False
            for item in items:
                if (not self.item_satisfied(item)) and item["threshold"] <= self.cells_total:
                    factor = 0.85 ** (item["fails"] // 15)
                    tries = [fidx]
                    for _ in range(3):
                        tries.append(self.rng.int(1, len(self.frontier)))
                    for ti in tries:
                        p = self.try_required_at(item, ti, factor, False)
                        if p is not None:
                            placed = True
                            break
                    if not placed:
                        item["fails"] += 1
                    break
            if placed:
                continue
            f = self.frontier[fidx - 1] if fidx <= len(self.frontier) else None
            if f is None or not self.frontier_valid(f):
                continue
            owner = self.placements[f["owner"] - 1]
            result = None
            if owner["kind"] == "corridor":
                if f["fwd"]:
                    p_extend = 0.82
                else:
                    ratio = self.room_cells / max(1, self.cells_total)
                    p_room = min(0.85, max(0.15, 0.45 + (self.lv["roomCellRatio"] - ratio) * 2.5))
                    p_extend = 1 - p_room
                if self.rng.chance(p_extend):
                    result = self.extend_corridor(owner, f)
                else:
                    result = self.place_general(owner, f)
            else:
                m = MODULE_BY_ID[owner["moduleId"]]
                corridor_like = m["cat"] in ("corridorPiece", "stairs", "ladder")
                p_corr = 0.92 if corridor_like else self.lv["corridorFromRoomChance"]
                if self.rng.chance(p_corr):
                    result = self.extend_corridor(owner, f)
                else:
                    result = self.place_general(owner, f)
            if result is None:
                f["tries"] += 1
                if f["tries"] >= 3:
                    for j in range(len(self.frontier)):
                        if self.frontier[j] is f:
                            self.remove_frontier_at(j)
                            break
        return it

    def purge_frontier(self):
        i = 0
        while i < len(self.frontier):
            if not self.frontier_valid(self.frontier[i]):
                self.remove_frontier_at(i)
            else:
                i += 1

    def graph_distances(self, src_id):
        dist = {src_id: 0}
        queue = [src_id]
        qi = 0
        while qi < len(queue):
            pid = queue[qi]
            qi += 1
            p = self.placements[pid - 1]
            for cid in p["conns"]:
                c = self.connections[cid - 1]
                if c["kind"] == "secret":
                    continue
                o = c["b"] if c["a"] == pid else c["a"]
                if o not in dist:
                    dist[o] = dist[pid] + 1
                    queue.append(o)
        return dist

    def place_exit(self):
        exits = [m for m in self.modules if m["cat"] == "exit"]
        m = exits[0]
        self.purge_frontier()
        dist = self.graph_distances(self.start["id"])
        cands = []
        for i, f in enumerate(self.frontier):
            owner = self.placements[f["owner"] - 1]
            if owner["kind"] == "corridor":
                cands.append((dist.get(owner["id"], 0), i))
        cands.sort(key=lambda t: (-t[0], t[1]))
        for (dd, i) in cands[:80]:
            f = self.frontier[i]
            owner = self.placements[f["owner"] - 1]
            fit = self.find_fit(m, owner, f["x"], f["y"], f["z"], f["d"], f["kind"], None)
            if fit is not None:
                self.exit = self.commit_module(m, fit, owner, f)
                return True
        for (dd, i) in cands[:80]:
            if i >= len(self.frontier):
                continue
            f = self.frontier[i]
            if not self.frontier_valid(f):
                continue
            owner = self.placements[f["owner"] - 1]
            p = self.try_with_stub(m, owner, f, None, 0)
            if p is not None:
                self.exit = p
                return True
        return False

    def repair_required(self, items):
        missing = []
        for item in items:
            if self.item_satisfied(item):
                continue
            ok = False
            for factor, stub in ((0.7, False), (0.4, True), (0.0, True)):
                self.purge_frontier()
                order = list(range(1, len(self.frontier) + 1))
                self.rng.shuffle(order)
                tries = 0
                for fi in order:
                    if fi > len(self.frontier):
                        continue
                    tries += 1
                    if tries > self.cfg["retry"]["repairTriesPerItem"]:
                        break
                    p = self.try_required_at(item, fi, factor, stub)
                    if p is not None:
                        ok = True
                        break
                if ok:
                    break
            if not ok:
                missing.append(item["tag"])
        return missing

    def connect_vertical_ends(self):
        """make sure every vertical link has corridors on all its sockets"""
        for p in list(self.placements):
            if p["removed"] or p["kind"] != "module":
                continue
            m = MODULE_BY_ID[p["moduleId"]]
            if not (m["tags"].get("VerticalLink") or m["tags"].get("VerticalLinkLadder")):
                continue
            for s in m["rots"][p["rot"]]["sockets"]:
                if p["sockUsed"][s["index"]]:
                    continue
                f = {"owner": p["id"], "x": p["origin"][0] + s["x"], "y": p["origin"][1] + s["y"],
                     "z": p["origin"][2] + s["z"], "d": s["d"], "kind": s["kind"], "w": s["w"], "sock": s["index"], "fwd": False, "tries": 0}
                if self.frontier_valid(f):
                    self.extend_corridor(p, f, self.rng.int(2, 5))

    def potential_socket(self, p, x, y, z, d):
        """Can placement p open a connection at its cell (x,y,z) towards d? returns (sockIndex, kind, w) or None"""
        if p["kind"] == "corridor":
            return (0, "open", self.class_by_id[p["cls"]]["w"])
        m = MODULE_BY_ID[p["moduleId"]]
        for s in m["rots"][p["rot"]]["sockets"]:
            if p["sockUsed"][s["index"]]:
                continue
            if s["d"] == d and p["origin"][0] + s["x"] == x and p["origin"][1] + s["y"] == y and p["origin"][2] + s["z"] == z:
                return (s["index"], s["kind"], s["w"])
        return None

    def degree(self, p):
        return len(p["conns"])

    def adjacency_loops(self):
        made = 0
        cands = []
        for p in self.placements:
            if p["removed"]:
                continue
            for (x, y, z) in p["cells"]:
                for d in range(4):
                    dx, dz = DIRS[d]
                    nk = cell_key(x + dx, y, z + dz)
                    qid = self.occ.get(nk)
                    if qid is None or qid == p["id"] or qid < p["id"]:
                        continue
                    cands.append((p["id"], x, y, z, d, qid))
        self.rng.shuffle(cands)
        for (pid, x, y, z, d, qid) in cands:
            p = self.placements[pid - 1]
            q = self.placements[qid - 1]
            if p["removed"] or q["removed"] or self.connected_to(p, q):
                continue
            sp = self.potential_socket(p, x, y, z, d)
            dx, dz = DIRS[d]
            sq = self.potential_socket(q, x + dx, y, z + dz, opp(d))
            if sp is None or sq is None:
                continue
            if p["kind"] != "corridor" and q["kind"] != "corridor":
                if sp[1] in SPECIAL_KINDS or sq[1] in SPECIAL_KINDS:
                    continue
                prob = self.lv["adjacencyLoop"]["rr"]
            elif p["kind"] == "corridor" and q["kind"] == "corridor":
                if self.degree(p) <= 1 or self.degree(q) <= 1:
                    prob = 0.9
                else:
                    prob = self.lv["adjacencyLoop"]["cc"]
            else:
                cor = p if p["kind"] == "corridor" else q
                if self.degree(cor) <= 1:
                    prob = 0.9
                else:
                    prob = self.lv["adjacencyLoop"]["cr"]
                mod_sock = sq if p["kind"] == "corridor" else sp
                if mod_sock[1] == "secret":
                    continue
            if self.rng.chance(prob):
                self.connect(p, sp[0], q, sq[0], sp[1], sp[2], sq[1], sq[2], (x, y, z), d)
                made += 1
        return made

    def bridge_from(self, f, min_dist, max_len, dist_cache=None):
        owner = self.placements[f["owner"] - 1]
        dist = self.graph_distances(owner["id"])
        dx, dz = DIRS[f["d"]]
        sx, sy, sz = f["x"] + dx, f["y"], f["z"] + dz
        if not self.free(sx, sy, sz):
            return None
        start_k = cell_key(sx, sy, sz)
        prev = {start_k: None}
        pos = {start_k: (sx, sy, sz)}
        depth = {start_k: 1}
        queue = [start_k]
        qi = 0
        while qi < len(queue):
            k = queue[qi]
            qi += 1
            (x, y, z) = pos[k]
            dirs = [0, 1, 2, 3]
            self.rng.shuffle(dirs)
            for d in dirs:
                ddx, ddz = DIRS[d]
                nx, nz = x + ddx, z + ddz
                nk = cell_key(nx, y, nz)
                qid = self.occ.get(nk)
                if qid is not None:
                    if qid == owner["id"] or (k == start_k and d == opp(f["d"])):
                        continue
                    q = self.placements[qid - 1]
                    if dist.get(qid, 10 ** 6) < min_dist:
                        continue
                    sq = self.potential_socket(q, nx, y, nz, opp(d))
                    if sq is None or sq[1] in SPECIAL_KINDS:
                        continue
                    # path found
                    path = []
                    kk = k
                    while kk is not None:
                        path.append(pos[kk])
                        kk = prev[kk]
                    path.reverse()
                    return (path, q, sq, d)
                if depth[k] >= max_len:
                    continue
                if not self.free(nx, y, nz) or nk in prev:
                    continue
                prev[nk] = k
                pos[nk] = (nx, y, nz)
                depth[nk] = depth[k] + 1
                queue.append(nk)
        return None

    def lay_path(self, owner, f, path, q, sq, d_last):
        cls = self.choose_class(owner, True)
        self.next_run += 1
        run = self.next_run
        cw = self.class_by_id[cls]["w"]
        prev = None
        made = []
        for i, (x, y, z) in enumerate(path):
            p = self.new_placement("corridor", [(x, y, z)], cls=cls, run=run, runIndex=i + 1)
            if prev is None:
                owner_sock = f["sock"] if owner["kind"] == "module" else 0
                self.connect(owner, owner_sock, p, 0, f["kind"], f["w"], "open", cw, (f["x"], f["y"], f["z"]), f["d"])
            else:
                (px, py, pz) = prev["cells"][0]
                dd = 0
                for k in range(4):
                    if px + DIRS[k][0] == x and pz + DIRS[k][1] == z:
                        dd = k
                self.connect(prev, 0, p, 0, "open", cw, "open", cw, (px, py, pz), dd)
            made.append(p)
            prev = p
        (x, y, z) = path[-1]
        self.connect(prev, 0, q, sq[0], "open", cw, sq[1], sq[2], (x, y, z), d_last)
        return made

    def bridge_loops(self, needed):
        made = 0
        tries = 0
        max_tries = max(needed, 1) * self.cfg["retry"]["bridgeTriesPerLoop"]
        while made < needed and tries < max_tries:
            tries += 1
            self.purge_frontier()
            if len(self.frontier) == 0:
                break
            fi = self.rng.int(1, len(self.frontier))
            f = self.frontier[fi - 1]
            res = self.bridge_from(f, self.lv["minLoopGraphDist"], self.lv["bridgeMaxLen"])
            if res is None:
                continue
            path, q, sq, d_last = res
            owner = self.placements[f["owner"] - 1]
            self.lay_path(owner, f, path, q, sq, d_last)
            made += 1
        return made

    def fix_deep_branches(self):
        """Add bridges out of branches deeper than maxDeadEndDepth (fairness: escape routes)."""
        made = 0
        for _round in range(30):
            depth = leaf_depths(self)
            limit = self.lv["maxDeadEndDepth"]
            deep = [pid for pid in sorted(depth.keys()) if depth[pid] > limit]
            if len(deep) == 0:
                break
            deep_set = {pid: True for pid in deep}
            self.purge_frontier()
            fis = [i + 1 for i, f in enumerate(self.frontier) if deep_set.get(f["owner"])]
            if len(fis) == 0:
                break
            self.rng.shuffle(fis)
            ok = False
            for fi in fis[:12]:
                if fi > len(self.frontier):
                    continue
                f = self.frontier[fi - 1]
                if not self.frontier_valid(f):
                    continue
                res = self.bridge_from(f, 4, self.lv["bridgeMaxLen"] + 3)
                if res is not None:
                    path, q, sq, d_last = res
                    owner = self.placements[f["owner"] - 1]
                    self.lay_path(owner, f, path, q, sq, d_last)
                    made += 1
                    ok = True
                    break
            if not ok:
                break
        return made

    def vertical_links(self, y):
        """number of VerticalLink placements whose sockets are connected on storey y and y+1"""
        links = 0
        for p in self.placements:
            if p["removed"] or p["kind"] != "module":
                continue
            m = MODULE_BY_ID[p["moduleId"]]
            if not m["tags"].get("VerticalLink"):
                continue
            lo = False
            hi = False
            for cid in p["conns"]:
                c = self.connections[cid - 1]
                if c["cell"][1] == y:
                    lo = True
                if c["cell"][1] == y + 1:
                    hi = True
            if lo and hi:
                links += 1
        return links

    def finish_vertical(self, p):
        """extend corridors from all free sockets of a vertical module; True if every socket got connected"""
        m = MODULE_BY_ID[p["moduleId"]]
        for s in m["rots"][p["rot"]]["sockets"]:
            if p["sockUsed"][s["index"]]:
                continue
            f = {"owner": p["id"], "x": p["origin"][0] + s["x"], "y": p["origin"][1] + s["y"],
                 "z": p["origin"][2] + s["z"], "d": s["d"], "kind": s["kind"], "w": s["w"], "sock": s["index"], "fwd": False, "tries": 0}
            if self.frontier_valid(f):
                self.extend_corridor(p, f, self.rng.int(2, 5))
        for s in m["rots"][p["rot"]]["sockets"]:
            if not p["sockUsed"][s["index"]]:
                return False
        return True

    def repair_vertical(self):
        stairs = [m for m in self.modules if m["cat"] == "stairs"]
        if len(stairs) == 0:
            return 0
        added = 0
        need_cfg = self.cfg["validation"]["minVerticalLinksPerStorey"]
        for y in range(self.lv["storeys"] - 1):
            tries = 0
            while self.vertical_links(y) < need_cfg and tries < 300:
                tries += 1
                self.purge_frontier()
                cands = [i + 1 for i, f in enumerate(self.frontier) if (f["y"] == y or f["y"] == y + 1)
                         and self.placements[f["owner"] - 1]["kind"] == "corridor"]
                if len(cands) == 0:
                    break
                fi = cands[self.rng.int(1, len(cands)) - 1]
                f = self.frontier[fi - 1]
                owner = self.placements[f["owner"] - 1]
                m = stairs[0]
                fit = self.find_fit(m, owner, f["x"], f["y"], f["z"], f["d"], f["kind"], None, y)
                if fit is None:
                    continue
                p = self.commit_module(m, fit, owner, f)
                if self.finish_vertical(p):
                    added += 1
                else:
                    self.remove_placement(p)
        return added

    def ladder_links(self, count):
        """Ladder shafts are only placed where both ends join the existing network (pure shortcuts)."""
        ladders = [m for m in self.modules if m["cat"] == "ladder"]
        if len(ladders) == 0 or count <= 0:
            return 0
        m = ladders[0]
        made = 0
        tries = 0
        while made < count and tries < 200:
            tries += 1
            self.purge_frontier()
            if len(self.frontier) == 0:
                break
            f = self.frontier[self.rng.int(1, len(self.frontier)) - 1]
            owner = self.placements[f["owner"] - 1]
            if owner["kind"] != "corridor":
                continue
            fit = self.find_fit(m, owner, f["x"], f["y"], f["z"], f["d"], f["kind"], None)
            if fit is None:
                continue
            rd = m["rots"][fit["rot"]]
            other = None
            for s in rd["sockets"]:
                if s["index"] != fit["sock"]:
                    other = s
            ox, oy, oz = fit["origin"]
            wx, wy, wz = ox + other["x"], oy + other["y"], oz + other["z"]
            dx, dz = DIRS[other["d"]]
            qid = self.occ.get(cell_key(wx + dx, wy, wz + dz))
            if qid is None:
                continue
            q = self.placements[qid - 1]
            if q["kind"] != "corridor" or q["id"] == owner["id"]:
                continue
            p = self.commit_module(m, fit, owner, f)
            self.connect(p, other["index"], q, 0, other["kind"], other["w"], "open", self.class_by_id[q["cls"]]["w"],
                         (wx, wy, wz), other["d"])
            made += 1
        return made

    def trim_dead_ends(self):
        kept = 0
        capped = 0
        removed = 0
        first = True
        closet = MODULE_BY_ID["closet_cap"]
        for _round in range(10000):
            dead = [p for p in self.placements if (not p["removed"]) and p["kind"] == "corridor"
                    and self.degree(p) <= 1 and not p.get("keep")]
            if len(dead) == 0:
                break
            if first:
                self.rng.shuffle(dead)
                first = False
                for p in dead:
                    if kept >= self.lv["maxDeadEnds"]:
                        break
                    (x, y, z) = p["cells"][0]
                    dirs = [0, 1, 2, 3]
                    self.rng.shuffle(dirs)
                    done = False
                    for d in dirs:
                        f = {"owner": p["id"], "x": x, "y": y, "z": z, "d": d, "kind": "open",
                             "w": self.class_by_id[p["cls"]]["w"], "sock": 0}
                        dx, dz = DIRS[d]
                        if not self.free(x + dx, y, z + dz):
                            continue
                        fit = self.find_fit(closet, p, x, y, z, d, "open", None)
                        if fit is not None:
                            self.commit_module(closet, fit, p, f)
                            capped += 1
                            done = True
                            break
                    if not done:
                        p["keep"] = True
                        p["deadEndCap"] = True
                    kept += 1
                continue
            for p in dead:
                if not p["removed"] and self.degree(p) <= 1:
                    self.remove_placement(p)
                    removed += 1
        return kept, capped, removed

    def run(self):
        items = self.build_required_items()
        self.place_start()
        iters = self.grow(items)
        self.connect_vertical_ends()
        exit_ok = self.place_exit()
        missing = self.repair_required(items)
        self.connect_vertical_ends()
        vfix = self.repair_vertical()
        adj = self.adjacency_loops()
        loops_now = cyclomatic(self)
        need = max(0, self.cfg["loopTarget"] - loops_now)
        bridged = self.bridge_loops(need)
        ladders = self.ladder_links(self.lv["storeys"] - 1 + self.rng.int(0, 2))
        deep_fixed = self.fix_deep_branches()
        kept, capped, removed = self.trim_dead_ends()
        self.frontier = []
        self.stats = {"iterations": iters, "exitPlaced": exit_ok, "missing": missing, "adjacencyLoops": adj,
                      "bridges": bridged, "deepFixes": deep_fixed, "deadEndsKept": kept, "deadEndsCapped": capped,
                      "trimmed": removed, "verticalFixes": vfix, "ladders": ladders}
        return self


# ---------------------------------------------------------------- graph analysis (LayoutGraph.luau)

def alive(layout):
    return [p for p in layout.placements if not p["removed"]]


def edge_list(layout, include_secret):
    res = []
    for c in layout.connections:
        if c["removed"]:
            continue
        if c["kind"] == "secret" and not include_secret:
            continue
        res.append(c)
    return res


def cyclomatic(layout):
    v = len(alive(layout))
    e = len(edge_list(layout, False))
    comps = len(components(layout, False))
    return e - v + comps


def components(layout, include_secret):
    seen = {}
    comps = []
    adj = adjacency(layout, include_secret, None)
    for p in alive(layout):
        if p["id"] in seen:
            continue
        comp = [p["id"]]
        seen[p["id"]] = True
        qi = 0
        while qi < len(comp):
            u = comp[qi]
            qi += 1
            for v in adj.get(u, []):
                if v not in seen:
                    seen[v] = True
                    comp.append(v)
        comps.append(comp)
    return comps


def adjacency(layout, include_secret, edge_filter):
    adj = {}
    for c in edge_list(layout, include_secret):
        if edge_filter is not None and not edge_filter(c):
            continue
        adj.setdefault(c["a"], []).append(c["b"])
        adj.setdefault(c["b"], []).append(c["a"])
    return adj


def reach(layout, src, include_secret, edge_filter=None, node_filter=None):
    adj = adjacency(layout, include_secret, edge_filter)
    seen = {src: 0}
    q = [src]
    qi = 0
    while qi < len(q):
        u = q[qi]
        qi += 1
        if node_filter is not None and u != src and not node_filter(u):
            continue
        for v in adj.get(u, []):
            if v not in seen:
                seen[v] = seen[u] + 1
                q.append(v)
    return seen


def leaf_depths(layout):
    """Distance of each node from the cyclic core (nodes that survive iterative leaf pruning)."""
    adj = adjacency(layout, False, None)
    deg = {}
    for p in alive(layout):
        deg[p["id"]] = len(adj.get(p["id"], []))
    removed = {}
    order = []
    queue = [pid for pid in sorted(deg.keys()) if deg[pid] <= 1]
    qi = 0
    while qi < len(queue):
        u = queue[qi]
        qi += 1
        if u in removed:
            continue
        removed[u] = True
        order.append(u)
        for v in adj.get(u, []):
            if v not in removed:
                deg[v] -= 1
                if deg[v] == 1:
                    queue.append(v)
    # depth: core nodes 0; walk the pruned forest from the core outward
    depth = {}
    core = [pid for pid in sorted(deg.keys()) if pid not in removed]
    q = list(core)
    for pid in core:
        depth[pid] = 0
    if len(core) == 0 and len(order) > 0:
        depth[order[-1]] = 0
        q = [order[-1]]
    qi = 0
    while qi < len(q):
        u = q[qi]
        qi += 1
        for v in adj.get(u, []):
            if v not in depth:
                depth[v] = depth[u] + 1
                q.append(v)
    return depth


# ---------------------------------------------------------------- validator (LayoutValidator.luau)

def validate(layout):
    cfg = layout.cfg
    lv = layout.lv
    errors = []
    warnings = []
    stats = {}
    nodes = alive(layout)

    def fail(code, msg):
        errors.append((code, msg))

    def warn(code, msg):
        warnings.append((code, msg))

    # V01 overlap / occupancy integrity
    occ = {}
    for p in nodes:
        for (x, y, z) in p["cells"]:
            k = cell_key(x, y, z)
            if k in occ:
                fail("V01_OVERLAP", "cell %d,%d,%d used by %d and %d" % (x, y, z, occ[k], p["id"]))
            occ[k] = p["id"]
            if not layout.in_bounds(x, y, z):
                fail("V01_BOUNDS", "cell out of bounds %d,%d,%d" % (x, y, z))
    # V02 connection integrity (adjacent cells, opposite dirs, both alive)
    for c in edge_list(layout, True):
        pa = layout.placements[c["a"] - 1]
        pb = layout.placements[c["b"] - 1]
        if pa["removed"] or pb["removed"]:
            fail("V02_DANGLING", "connection %d references removed placement" % c["id"])
            continue
        (x, y, z) = c["cell"]
        dx, dz = DIRS[c["d"]]
        if occ.get(cell_key(x, y, z)) not in (pa["id"], pb["id"]) or occ.get(cell_key(x + dx, y, z + dz)) not in (pa["id"], pb["id"]):
            fail("V02_MISALIGNED", "connection %d cells do not belong to its placements" % c["id"])
        if c["width"] < 4.5:
            fail("V02_NARROW", "connection %d too narrow (%.1f)" % (c["id"], c["width"]))
    # V03 required counts
    tags = {}
    labels = {}
    loot = 0
    hide = 0
    craft = 0
    for p in nodes:
        if p["kind"] != "module":
            continue
        m = MODULE_BY_ID[p["moduleId"]]
        for t in m["tags"]:
            tags[t] = tags.get(t, 0) + 1
        if m["tags"].get("Containment"):
            labels[p.get("label")] = labels.get(p.get("label"), 0) + 1
        loot += m["loot"]
        hide += m["hide"]
        craft += m["craft"]
    stats["tags"] = tags
    if tags.get("Containment", 0) != 3 or labels.get("A") != 1 or labels.get("B") != 1 or labels.get("C") != 1:
        fail("V03_CONTAINMENT", "need exactly containment A,B,C (have %d)" % tags.get("Containment", 0))
    for tag in ("SafeRoom", "Workshop", "Storage", "Security", "Technical", "SupplyLift", "Secret"):
        need = cfg["counts"].get(tag, 0)
        if tags.get(tag, 0) < need:
            fail("V03_MISSING_" + tag.upper(), "%s %d/%d" % (tag, tags.get(tag, 0), need))
    if craft < cfg["craftingSlots"] - 2:
        fail("V03_CRAFTING", "crafting slots %d/%d (module slots)" % (craft, cfg["craftingSlots"] - 2))
    if tags.get("Entry", 0) != 1:
        fail("V03_ENTRY", "entry count %d" % tags.get("Entry", 0))
    if tags.get("Exit", 0) != 1:
        fail("V03_EXIT", "exit count %d" % tags.get("Exit", 0))
    stats["lootSlots"] = loot
    stats["hideSlots"] = hide
    # V04 connectivity
    start = layout.start["id"]
    r = reach(layout, start, False)
    unreachable = []
    for p in nodes:
        if p["id"] not in r:
            is_secret = p["kind"] == "module" and MODULE_BY_ID[p["moduleId"]]["tags"].get("Secret")
            if not is_secret:
                unreachable.append(p["id"])
    if len(unreachable) > 0:
        fail("V04_UNREACHABLE", "%d placements unreachable" % len(unreachable))
    r2 = reach(layout, start, True)
    for p in nodes:
        if p["id"] not in r2:
            fail("V04_SECRET_UNREACHABLE", "placement %d unreachable even with secrets open" % p["id"])
            break
    for p in nodes:
        if p["kind"] == "module" and MODULE_BY_ID[p["moduleId"]]["tags"].get("Secret") and p["id"] in r:
            warn("V04_SECRET_EXPOSED", "secret room %d reachable without its mechanism" % p["id"])
    # V05 loops
    loops = cyclomatic(layout)
    stats["loops"] = loops
    if loops < math.floor(cfg["loopTarget"] * 0.7):
        fail("V05_LOOPS", "independent loops %d < %d" % (loops, math.floor(cfg["loopTarget"] * 0.7)))
    # V06 dead-end depth / escape routes
    depth = leaf_depths(layout)
    maxd = 0
    for pid in depth:
        maxd = max(maxd, depth[pid])
    stats["maxBranchDepth"] = maxd
    if maxd > lv["maxDeadEndDepth"] + 1:
        fail("V06_DEEP_BRANCH", "branch depth %d > %d" % (maxd, lv["maxDeadEndDepth"] + 1))
    elif maxd > lv["maxDeadEndDepth"]:
        warn("V06_DEEP_BRANCH", "branch depth %d" % maxd)
    # V07 dead ends
    dead = 0
    for p in nodes:
        if p["kind"] == "corridor" and len(p["conns"]) <= 1:
            dead += 1
            if not p.get("deadEndCap"):
                fail("V07_PURPOSELESS_DEAD_END", "corridor %d is a dead end without purpose" % p["id"])
    stats["deadEnds"] = dead
    # V08 exit distance
    if layout.stats["exitPlaced"]:
        maxdist = max(r.values())
        ed = r.get(layout.exit["id"], 0)
        stats["exitDistance"] = ed
        if ed < maxdist * cfg["validation"]["exitDistanceRatio"]:
            fail("V08_EXIT_TOO_CLOSE", "exit graph distance %d < %.0f%% of %d" % (ed, cfg["validation"]["exitDistanceRatio"] * 100, maxdist))
    # V09 transport bottleneck
    min_w = cfg["transportMinWidth"]

    def node_ok(pid):
        p = layout.placements[pid - 1]
        return not (p["kind"] == "module" and MODULE_BY_ID[p["moduleId"]]["cat"] == "ladder")

    tr = reach(layout, start, False, lambda c: c["width"] >= min_w, node_ok)
    bad = []
    for p in nodes:
        if p["kind"] != "module":
            continue
        m = MODULE_BY_ID[p["moduleId"]]
        if m["tags"].get("Secret"):
            continue
        for t in ("SafeRoom", "Workshop", "Storage", "Containment", "Exit", "SupplyLift", "Security"):
            if m["tags"].get(t) and p["id"] not in tr:
                bad.append(p["id"])
    if len(bad) > 0:
        fail("V09_TRANSPORT", "%d required rooms not reachable with width >= %.1f" % (len(bad), min_w))
    # V10 vertical links
    storeys = lv["storeys"]
    for y in range(storeys - 1):
        upper_cells = layout.storey_cells[y + 1]
        lower_cells = layout.storey_cells[y]
        if upper_cells == 0 or lower_cells == 0:
            continue
        links = 0
        for p in nodes:
            if p["kind"] != "module":
                continue
            m = MODULE_BY_ID[p["moduleId"]]
            if not m["tags"].get("VerticalLink"):
                continue
            ys = {}
            for cid in p["conns"]:
                c = layout.connections[cid - 1]
                ys[c["cell"][1]] = True
            if ys.get(y) and ys.get(y + 1):
                links += 1
        need = cfg["validation"]["minVerticalLinksPerStorey"] if min(upper_cells, lower_cells) >= cfg["validation"]["verticalLinkMinCells"] else 1
        if links < need:
            fail("V10_VERTICAL", "storeys %d-%d linked by %d walkable links (< %d)" % (y, y + 1, links, need))
    # V11 size
    stats["cells"] = layout.cells_total
    if layout.cells_total < cfg["targetCells"] * cfg["validation"]["minCellRatio"]:
        fail("V11_TOO_SMALL", "cells %d < %d" % (layout.cells_total, cfg["targetCells"] * cfg["validation"]["minCellRatio"]))
    # V12 sightlines
    runs = straight_runs(layout)
    long_runs = len([x for x in runs if x >= lv["sightlineMin"]])
    stats["longestRun"] = max(runs) if runs else 0
    stats["sightlines"] = long_runs
    if long_runs < lv["sightlineCount"]:
        fail("V12_SIGHTLINES", "%d sightlines >= %d cells (need %d)" % (long_runs, lv["sightlineMin"], lv["sightlineCount"]))
    # V13 hide slots / loot
    if hide < cfg["hideSlots"] * 0.6:
        warn("V13_HIDE", "module hide slots %d < %d (corridor lockers added at build time)" % (hide, cfg["hideSlots"]))
    if loot < cfg["lootSlots"]:
        warn("V13_LOOT", "module loot slots %d < %d (corridor loot added at build time)" % (loot, cfg["lootSlots"]))
    return {"ok": len(errors) == 0, "errors": errors, "warnings": warnings, "stats": stats}


def straight_runs(layout):
    """Lengths (cells) of straight connected corridor runs along X and Z; Sightline rooms count by length."""
    res = []
    corr = {}
    for p in alive(layout):
        if p["kind"] == "corridor":
            corr[cell_key(*p["cells"][0])] = p
    linked = {}
    for c in edge_list(layout, False):
        pa = layout.placements[c["a"] - 1]
        pb = layout.placements[c["b"] - 1]
        if pa["kind"] == "corridor" and pb["kind"] == "corridor":
            (x, y, z) = c["cell"]
            dx, dz = DIRS[c["d"]]
            a = cell_key(x, y, z)
            b = cell_key(x + dx, y, z + dz)
            axis = c["d"] % 2
            linked[(a, b, axis)] = True
            linked[(b, a, axis)] = True
    for axis in (0, 1):
        dx, dz = DIRS[axis]
        for k in sorted(corr.keys()):
            p = corr[k]
            (x, y, z) = p["cells"][0]
            pk = cell_key(x - dx, y, z - dz)
            if (pk, k, axis) in linked:
                continue  # not a run start
            n = 1
            cx, cz = x, z
            while True:
                a = cell_key(cx, y, cz)
                b = cell_key(cx + dx, y, cz + dz)
                if (a, b, axis) in linked:
                    n += 1
                    cx, cz = cx + dx, cz + dz
                else:
                    break
            if n >= 2:
                res.append(n)
    for p in alive(layout):
        if p["kind"] == "module":
            m = MODULE_BY_ID[p["moduleId"]]
            if m["tags"].get("Sightline"):
                res.append(max(m["size"][0], m["size"][2]) * 2)
    return res


def layout_signature(layout):
    parts = []
    for p in alive(layout):
        parts.append("%s@%s/%s" % (p.get("moduleId", p.get("cls")), p["cells"][0], p.get("rot", 0)))
    return hash_string("|".join(parts))


def generate(level_id, seed, size="Medium", difficulty="Normal", players=1):
    cfg = resolve_config(level_id, seed, size, difficulty, players)
    attempts = []
    for attempt in range(1, cfg["retry"]["maxLayoutAttempts"] + 1):
        lay = Layout(cfg, attempt).run()
        res = validate(lay)
        attempts.append((attempt, res["errors"]))
        if res["ok"]:
            return lay, res, attempts
    return None, res, attempts
