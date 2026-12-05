# Konflikte zwischen Referenzbildern und Text

Regel aus dem Auftrag: **Bilder bestimmen den Stil, nicht das Layout. Bei Widersprüchen gilt der
schriftliche Text.** Hier steht, wo ich Widersprüche gesehen habe und wie ich entschieden habe.

| # | Bild zeigt | Text sagt | Entscheidung |
|---|---|---|---|
| 1 | Level 6 (Return) mit „falschen Schutzräumen“ als Gestaltungselement | Mindestens 8 echte Schutzräume mit 2 Etagenbetten, Spinden und Sicherheitstür; Schwierigkeit steigt nicht | **Keine falschen Schutzräume.** Alle Schutzräume sind vollwertig und bestehen B05. Täuschung ist eine spätere Event-/Kreatur-Mechanik, keine Kartenlüge. |
| 2 | Echo „hartnäckiger“ als in früheren Leveln | Horror steigt, Schwierigkeit nicht | Nur Atmosphäre und Marker-Dichte (Sichtachsen, Patrouillen) steigen. Keine engeren Gänge, keine weniger Fluchtwege. Verhalten = spätere KI. |
| 3 | Crawler „extrem schnell“ | Keine unfairen Engpässe, Alternativrouten | Depths hat **mehr** Schleifen (`loopsPer100` = 5) und ein Versteck mehr pro Raum, damit sich die Geschwindigkeit später fair ausbalancieren lässt. Geschwindigkeit selbst = spätere KI. |
| 4 | Sektor-Schilder wie „ARRIVAL ZONE B-1“ oder „SECTOR M-3“ | Keine Vorgabe | Format `<Buchstabe>-<Nummer>` übernommen. Buchstaben pro Level aus `sectorLetters` (Blackout `K`–`M`…, Depths `D`–`F`…), vergeben in Generierungsreihenfolge. Deshalb heißt der erste Sektor in Arrival `A-1`, nicht immer `B-1`. Return nutzt bewusst wieder Nummer 1 (zurück in der Arrival). |
| 5 | Konkrete Grundrisse auf den Level-Boards | Prozedural, seed-basiert | Grundrisse **nicht** nachgebaut, nur Raumtypen, Materialien, Licht und Objekte übernommen. |
| 6 | Menü- und HUD-Bilder (5 Menüs, 1 HUD) | Phase 1 nur Karte; keine Menüs/HUD | Nicht umgesetzt. Das Dev-Panel ist bewusst schlicht und kein finales UI. |
| 7 | Ego-Perspektive mit Körper auf dem HUD-Bild | Keine finale Kamera/FOV/Körper in Phase 1 | Nicht umgesetzt. Standard-Roblox-Kamera für Tests. |

Offene Punkte für dich, falls du es anders willst:

- Sollen in Return später **zusätzliche** Schein-Schutzräume (Deko, ohne Funktion) entstehen?
  Das ginge über ein neues Modul ohne `SafeRoom`-Tag, ohne die 8 echten zu ersetzen.
- Soll der Startsektor exakt wie auf dem Board heißen (z. B. Arrival immer `B-1`)? Dann
  `sectorLetters` in `LevelDefinitions.json` umsortieren.
