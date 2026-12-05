---
name: plan-and-slice
description: Ein-Seiten-Plan (PLAN.md) mit vertikalen Scheiben und je einem Prüfbefehl. Laden, wenn eine Änderung nach Kern Schritt 2 als riskant eingestuft ist (Kern Schritt 4) oder der Nutzer einen schriftlichen Plan verlangt.
---

# Plan und Scheiben

Ziel: Bevor Produktionscode entsteht, steht auf einer Seite, was gebaut wird, in welchen
Schritten, und woran jeder Schritt geprüft wird. Bei *riskant* gibt der Nutzer den Plan frei
(Kern Schritt 4).

## `PLAN.md`

```markdown
# Plan: <kurzer Titel>

## Auftrag
<ein bis drei Sätze, in den Worten des Nutzers>

## Geklärt
<nur nach Skill `klaeren`: Ziel, Abnahme mit Befehl, Grenzen, Entscheidungen des Nutzers>

## Einstufung
<Stufe> — <welches Merkmal aus Kern Schritt 2 und warum>

## Ausgangslage
<check und Invarianten vor der ersten Änderung: Befehl, Exit-Code, vorbestehende Fehler>

## Annahmen
- Annahme: X; widerlegt, wenn Y.

## Änderungen im Überblick
- Dateien neu / geändert / gelöscht (Baum-Diff, nur Pfade)
- Neue oder geänderte Typen, Schnittstellen, Signaturen
- Bei geändertem Kontrollfluss: Aufrufkette vorher → nachher

## Scheiben
| # | Scheibe (für sich lauffähig) | Prüfbefehl | erwartet |
|---|------------------------------|------------|----------|
| 1 | … | `…` | Exit 0 |

## Rückweg
<wie die Änderung zurückgenommen wird; bei Migrationen: Rückmigration oder Sicherung>

## Risiken
<was schiefgehen kann und woran man es merkt>
```

## Regeln für Scheiben

- Eine Scheibe geht durch alle betroffenen Schichten und ist für sich lauffähig — nicht
  „erst alle Typen, dann alle Handler“.
- Jede Scheibe hat genau einen Prüfbefehl, der vorher rot und nachher grün sein kann. Ein
  Befehl, der immer grün ist, prüft nichts.
- Die erste Scheibe ist die kleinste, die das Risiko sichtbar macht (z. B. Migration auf
  Kopie der Daten, Sperre mit zwei gleichzeitigen Aufrufern).
- Reihenfolge so, dass nach jeder Scheibe ein Commit sinnvoll ist.

## Nach der Freigabe

Trage oben die Zeile `Freigegeben: <Datum>` ein — erst jetzt, die Vorlage enthält sie bewusst nicht — und committe `PLAN.md`. Weicht die Umsetzung später vom Plan
ab, ergänze den Plan (Abschnitt „Abweichungen“) statt ihn still zu ändern.
