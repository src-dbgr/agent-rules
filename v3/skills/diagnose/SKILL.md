---
name: diagnose
description: Fehler, Regressionen, Abstürze, sporadische Fehler und Leistungsprobleme systematisch eingrenzen — schnelle Reproduktion, Hypothesen, Ursache belegen, dann beheben. Laden, wenn der Auftrag einen Fehler oder ein Leistungsproblem behebt (Kern Schritt 3).
---

# Diagnose

Ziel: die Ursache **belegen**, bevor du sie behebst. Ein grüner Test nach einer Vermutung ist
kein Beleg, wenn er vorher nicht rot war.

Ist die Ursache nach dem Lesen offensichtlich (z. B. Tippfehler, falscher Vergleich), genügen
Schritt 1, 3 und 4; die Hypothesen in Schritt 2 entfallen.

## 1. Reproduzieren

- Erstes Ziel ist eine **schnelle** Rückmeldung: der kleinste Befehl, der den Fehler in Sekunden
  zeigt (Test, Skript, Messung). Er muss jetzt rot sein bzw. den schlechten Messwert zeigen.
- Sporadische Fehler: den Befehl in einer Schleife laufen lassen (z. B. 50-mal) und die Fehlerrate
  festhalten; Rate erhöhen durch mehr Last, weniger Zeit, parallele Läufe.
- Gelingt keine Reproduktion: notiere, was du versucht hast, und welche Bedingungen fehlen
  (Daten, Umgebung, Schritte). Ohne Reproduktion keine Behebung — Endzustand *nicht fertig*,
  die fehlenden Bedingungen unter „Offenes“ (Kern §Endzustände).
- Bei Leistung: mehrere Läufe, Median, frischer Zustand je Lauf; gemessen wird, was der Nutzer
  spürt (Skill `testing`, Abschnitt Leistung).

## 2. Eingrenzen

- Schreibe zwei bis vier Hypothesen auf, je mit einer Beobachtung, die sie widerlegen würde.
- Prüfe die billigste zuerst: Logs, gezielte Ausgaben, ein Breakpoint, ein Test mit weniger Daten.
- Instrumentiere an Komponentengrenzen (Eingang/Ausgang je Schicht), um die Stelle zu finden, an
  der richtige Daten zu falschen werden. Entferne die Instrumentierung danach.
- Bei Regressionen: `git bisect run <reproduktionsbefehl>` zwischen letztem guten und erstem
  schlechten Stand, wenn der Befehl schnell genug ist.
- Halte jede verworfene Hypothese fest; sie gehört in den Bericht (Sackgassen).

## 3. Ursache belegen

Die Ursache gilt als belegt, wenn eine gezielte Änderung genau an ihr den Reproduktionsbefehl
von rot auf grün bringt — und das Zurücknehmen dieser Änderung ihn wieder rot macht.

## 4. Beheben

- Behebe die Ursache, nicht das Symptom. Kein `try/catch` um den Fehler, kein längerer Timeout,
  keine abgeschwächte Assertion (Kern §Nur auf Anordnung).
- Der Reproduktionsbefehl wird zum Regressionstest. Passt er besser als Invariante, schlage das
  im Bericht vor; `.agent-rules.json` ändert nur, wer es anordnet (Kern §Nur auf Anordnung).
- Suche nach demselben Muster an anderen Stellen; nenne Funde im Bericht, statt sie ungefragt
  mitzuändern (Kern Schritt 5).

## Bericht

Reproduktion (Befehl, vorher/nachher), belegte Ursache, verworfene Hypothesen, Behebung,
ähnliche Stellen.
