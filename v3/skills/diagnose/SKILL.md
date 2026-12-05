---
name: diagnose
description: Fehler und Leistungsprobleme systematisch eingrenzen — reproduzieren, Hypothesen prüfen, Ursache belegen, dann beheben. Laden, wenn der Auftrag einen Fehler, eine Regression, einen Absturz oder ein Leistungsproblem behebt (Kern Schritt 3).
---

# Diagnose

Ziel: die Ursache **belegen**, bevor du sie behebst. Ein grüner Test nach einer Vermutung ist
kein Beleg, wenn er vorher nicht rot war.

## 1. Reproduzieren

- Schreibe den kleinsten Befehl, der den Fehler zeigt (Test, Skript, Messung). Er muss jetzt
  rot sein bzw. den schlechten Messwert zeigen.
- Gelingt das nicht: notiere, was du versucht hast, und frag nach den fehlenden Bedingungen
  (Daten, Umgebung, Schritte). Ohne Reproduktion keine Behebung.
- Bei Leistung: mehrere Läufe, Median, frischer Zustand je Lauf; gemessen wird, was der Nutzer
  spürt (Skill `testing`, Abschnitt Leistung).

## 2. Eingrenzen

- Schreibe zwei bis vier Hypothesen auf, je mit einer Beobachtung, die sie widerlegen würde.
- Prüfe die billigste zuerst: Logs, gezielte Ausgaben, ein Breakpoint, ein Test mit weniger Daten.
- Bei Regressionen: `git bisect run <reproduktionsbefehl>` zwischen letztem guten und erstem
  schlechten Stand, wenn der Befehl schnell genug ist.
- Halte jede verworfene Hypothese fest; sie gehört in den Bericht (Sackgassen).

## 3. Ursache belegen

Die Ursache gilt als belegt, wenn eine gezielte Änderung genau an ihr den Reproduktionsbefehl
von rot auf grün bringt — und das Zurücknehmen dieser Änderung ihn wieder rot macht.

## 4. Beheben

- Behebe die Ursache, nicht das Symptom. Kein `try/catch` um den Fehler, kein längerer Timeout,
  keine abgeschwächte Assertion (Kern §Nur auf Anordnung).
- Der Reproduktionsbefehl wird zum Regressionstest bzw. zur Invariante, wo es sinnvoll ist.
- Suche nach demselben Muster an anderen Stellen; nenne Funde im Bericht, statt sie ungefragt
  mitzuändern (Kern Schritt 5).

## Bericht

Reproduktion (Befehl, vorher/nachher), belegte Ursache, verworfene Hypothesen, Behebung,
ähnliche Stellen.
