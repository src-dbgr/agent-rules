---
name: testing
description: Rot-dann-grün, welche Tests Mehrwert haben und wie Oberfläche und Leistung geprüft werden. Laden, bevor eine Scheibe Verhalten ändert (Kern Schritt 5), wenn du Tests schreibst oder reviewst, oder wenn Oberfläche oder Leistung betroffen sind.
---

# Testen mit Mehrwert

Leitidee: Fehlerklassen möglichst durch Schnitt und Verträge unmöglich machen; Tests sind das
Netz darunter — scharf, nicht aufgebläht. Übernommen aus v2 `modules/quality.md`.

## Regression durch Aufbau verhindern

- **Abhängigkeitsregel:** Innere Schichten kennen keine äußeren Details. Keine Zyklen.
- **Schmale, stabile Verträge:** Öffentliche Schnittstellen, Events und Schemas versionieren;
  Breaking Changes sind *riskant* (Kern Schritt 2).
- **Eine Schreibautorität je Datum.** Parallele Arbeit bekommt getrennte Dateien.
- **Idempotente Grenzen:** Wiederholen ergibt denselben Zustand.
- **Riskante Umschaltungen** hinter Schalter oder Adapter, damit der Rückweg kein Hotfix ist.
- **Charakterisierung vor Umbau:** Bei Altcode erst das Verhalten mit wenigen Tests festhalten.

## Rot, dann grün

Für jede Verhaltensänderung und jeden Fehler:

1. Schreibe zuerst den Test, der das neue Verhalten verlangt oder den Fehler zeigt.
2. Führe ihn aus und sieh ihn **rot** — aus dem erwarteten Grund, nicht wegen eines Tippfehlers.
3. Schreibe den kleinsten Code, der ihn grün macht. Dann aufräumen, Test bleibt grün.
4. Ein Test, den du nie rot gesehen hast, belegt nichts.
5. Ein Test, dann der Code — nicht alle Tests vorab. Teste über die öffentliche Schnittstelle der
   Einheit, nicht über ihre Interna.

Wo das nicht geht (Oberfläche ohne Testbarkeit, Prototyp), sag es im Bericht und nenne, wie
du stattdessen geprüft hast.

## Was getestet werden muss

| Ebene | Zweck | Wann |
|-------|-------|------|
| Vertrag / Schema | kaputte Schnittstellen sofort sehen | öffentliche APIs, Events, Persistenz |
| Unit am Fachkern | Invarianten der Logik | reine Logik ohne I/O |
| Integration an Grenzen | Adapter, DB, Queue | wo echte Grenzen existieren |
| Charakterisierung | Altverhalten halten | vor riskantem Umbau |
| Gezielte Regression | genau der Fehler, der behoben wurde | nach jedem Fix — Pflicht |
| E2E / visuell | wenige kritische Nutzerpfade | nicht jeder Klick |

## Was nicht getestet wird

- Getter, Setter, Framework-Kleber ohne Logik
- private Hilfsfunktionen, die sich beim Refactoring drehen
- Spiegel des Produktionscodes („alles gemockt, assert true“)
- Snapshot-Wände ohne Aussage
- dieselbe Invariante auf drei Ebenen
- Tests nur, weil ein Coverage-Werkzeug rot war

Faustregel: Wenn der Test fehlschlägt — würde ein Nutzer oder ein Vertrag brechen? Sonst schreib ihn
nicht oder heb ihn auf die richtige Ebene. Bestehende Tests löschen oder abschwächen nur auf
Anordnung (Kern).

## Oberfläche (`when: ui`)

1. Wenige kritische Pfade automatisiert, mit dem Werkzeug des Projekts (typisch Playwright):
   Normalfall plus relevante Leer- und Fehlerzustände.
2. Visuelle Regression nur, wo Layout regressionsanfällig ist; schmale Ausschnitte.
3. Bei komplexer Oberfläche zusätzlich Screenshots ansehen und gegen den Auftrag prüfen.
4. Prüf-Screenshots liegen unter `tmp/`, nie im Commit. Baselines der Produkt-Suite verwaltet
   das Projekt nach seiner Konvention.

## Leistung (`when: perf`)

1. Erst messen, dann ändern: derselbe Befehl zeigt das Problem vorher und die Behebung nachher.
2. Gemessen wird, was der Nutzer spürt (z. B. Zeit bis die Liste steht), nicht ein Hilfswert.
3. Mehrere Läufe, Median; frischer Zustand je Lauf, wenn der erste Start das Problem ist.
4. Die Schwelle steht im Befehl der Invariante; Exit 0 heißt bestanden.
5. Langsame oder schwankende Messungen gehören in `invariants`, nicht in `check` — schlage sie
   vor; `.agent-rules.json` ändert nur, wer es anordnet (Kern §Nur auf Anordnung).

## Abschluss

Im Bericht: welche Tests neu sind und warum, welche du bewusst nicht geschrieben hast.
