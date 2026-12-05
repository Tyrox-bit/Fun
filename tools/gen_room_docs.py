"""
Generates docs/ROOM_TYPES.md from src/shared/Data/ModuleCatalog.json + LevelDefinitions.json,
so the room overview can never drift from the data the generator actually uses.

usage: python3 tools/gen_room_docs.py
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cat = json.load(open(os.path.join(ROOT, "src/shared/Data/ModuleCatalog.json"), encoding="utf-8"))
lv = json.load(open(os.path.join(ROOT, "src/shared/Data/LevelDefinitions.json"), encoding="utf-8"))

SIDE = {"N": "Nord", "S": "Süd", "E": "Ost", "W": "West"}
CATS = {
    "start": "Start", "exit": "Ausgang", "room": "Raum", "hall": "Halle (2 Etagen)", "stairs": "Treppe",
    "ladder": "Leiterschacht", "corridorPiece": "Korridorstück", "cap": "Abschluss",
}
FUNCTIONAL = ["Entry", "Exit", "Containment", "SafeRoom", "Workshop", "Storage", "Security", "SupplyLift",
              "Secret", "Technical", "VerticalLink", "VerticalLinkLadder", "DeadEndPurpose"]


def sockets(m):
    out = []
    for s in m["s"]:
        storey = s[3] if len(s) > 3 else 0
        out.append("%s%d %s%s" % (s[0], s[1], s[2], (" E%d" % (storey + 1)) if storey else ""))
    return ", ".join(out)


lines = []
add = lines.append
add("# Raumtypen pro Level")
add("")
add("> Automatisch erzeugt mit `python3 tools/gen_room_docs.py` aus `ModuleCatalog.json` und")
add("> `LevelDefinitions.json`. Nicht von Hand bearbeiten – Daten ändern und neu erzeugen.")
add("")
add("Größe = Zellen X × Etagen × Z (1 Zelle = 20 × 20 Studs, 1 Etage = 24 Studs). Sockets: Seite,")
add("Zellindex, Öffnungsart (E2 = obere Etage). `loot/hide/craft` = garantierte Marker-Anzahl im Raum.")
add("Gewicht 0 / `nur Pflicht` = wird nur über die Pflichtliste gesetzt, nie zufällig.")
add("")
add("## Gemeinsame Funktionsräume (alle Level)")
add("")
add("| Modul | Typ | Größe | Tags | Sockets | loot/hide/craft |")
add("|---|---|---|---|---|---|")
for m in cat["modules"]:
    if len(m["levels"]) == 6:
        add("| `%s` | %s (%s) | %s | %s | %s | %s/%s/%s |" % (
            m["id"], m["type"], CATS.get(m["cat"], m["cat"]), "×".join(str(v) for v in m["size"]),
            ", ".join(m.get("tags", [])) or "–", sockets(m), m.get("loot", 0), m.get("hide", 0), m.get("craft", 0)))
add("")
for L in lv["levels"]:
    add("## %d · %s (`%s`)" % (L["index"], L["displayName"], L["id"]))
    add("")
    add("- Etagen: %d (Start auf Etage %d), Zielgröße Medium: %d Zellen, Sektoren: %s-%d …" % (
        L["storeys"], L["startStorey"] + 1, L["baseTargetCells"], L["sectorLetters"][0], L["sectorNumber"]))
    add("- Korridorklassen: " + ", ".join("%s (Breite %s, Decke %s, %s)" % (c["id"], c["w"], c["ceil"], c["style"])
                                         for c in L["corridorClasses"]))
    add("- Kreaturen-Vorbereitung: aktiv **%s**, passiv **%s**, geheim **%s**" % (
        L["creatures"]["active"], L["creatures"]["passive"], L["creatures"]["secret"] or "–"))
    add("- Marker-Mindestmengen: " + ", ".join("%s ≥ %d" % (k, v) for k, v in L["markerMinimums"].items()))
    add("")
    add("| Modul | Typ | Größe | Tags | Gewicht | max | Rezept |")
    add("|---|---|---|---|---|---|---|")
    for m in cat["modules"]:
        if L["id"] in m["levels"] and len(m["levels"]) < 6:
            w = "nur Pflicht" if m.get("req") == "only" else m.get("weight", 1)
            add("| `%s` | %s | %s | %s | %s | %s | `%s` |" % (
                m["id"], m["type"], "×".join(str(v) for v in m["size"]), ", ".join(m.get("tags", [])) or "–",
                w, m.get("max", "–"), m.get("furnish", "none")))
    add("")

out = os.path.join(ROOT, "docs", "ROOM_TYPES.md")
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
print("wrote", os.path.relpath(out, ROOT), len(lines), "lines")
