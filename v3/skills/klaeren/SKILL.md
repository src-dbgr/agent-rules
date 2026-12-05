---
name: klaeren
description: Interview vor dem Bauen („grill me“) — den Nutzer gezielt befragen, eine Frage pro Antwort, bis Ziel, Grenzen und Abnahme belegt sind. Laden bei riskanten Aufträgen mit unklaren Anforderungen, oder wenn der Nutzer ausdrücklich befragt oder ausgefragt werden will.
---

# Klären

Ein unklarer Auftrag kostet später mehr als drei gute Fragen jetzt. Dieser Skill macht aus
„frag, wenn blockiert“ (Kern Schritt 1) ein geordnetes Gespräch — ohne Pseudo-Fragen.

## Vorher selbst klären

Lies Auftrag, betroffene Dateien, `AGENTS.md`, vorhandene Specs und Issues. Alles, was dort
steht oder ein Befehl zeigt, fragst du nicht. Halte das Gelesene fest; es fließt in `PLAN.md`.

## Die offenen Punkte, in dieser Reihenfolge

1. **Ziel:** Welches beobachtbare Ergebnis will der Nutzer? Wer merkt den Unterschied?
2. **Abnahme:** Woran ist „fertig“ prüfbar — welcher Befehl, welcher Messwert, welche Schwelle?
3. **Grenzen:** Was ausdrücklich nicht? Welche Schnittstellen, Daten, Nutzer dürfen sich nicht ändern?
4. **Entscheidungen des Nutzers:** Löschung, Breaking Change, Kosten, Sicherheit.
5. **Risiken:** Was wäre der teuerste Fehler, und wie früh sehen wir ihn?

Überspringe jeden Punkt, der schon belegt ist.

## Wie du fragst

- **Eine Frage pro Antwort.** Stell die wichtigste offene Frage, beende den Lauf mit
  *wartet auf Antwort* und mach mit der nächsten weiter, wenn die Antwort da ist.
- Jede Frage bietet zwei bis vier konkrete Optionen und deine Empfehlung mit einem Satz Grund.
- Keine Fragen, die Auftrag oder Repository beantworten; keine Geschmacksfragen ohne Wirkung
  auf die Abnahme — dort triffst du eine Annahme („Annahme: X; widerlegt, wenn Y“).
- Höchstens fünf Fragen insgesamt — außer der Nutzer will ausdrücklich befragt werden: Dann gehst
  du den Entscheidungsbaum Zweig für Zweig durch, bis ihr ein gemeinsames Verständnis habt oder er
  abbricht. Fasse dabei jeden geklärten Zweig in einem Satz zusammen, bevor du weitergehst.
- Sagt der Nutzer „entscheide du“, triffst du die empfohlene Option und notierst sie als Annahme.

## Ergebnis

Ziel, Abnahme mit Befehl, Grenzen, Entscheidungen des Nutzers, Annahmen — bei *riskant* als
Abschnitt „Geklärt“ oben in `PLAN.md` (Skill `plan-and-slice`), sonst vor der Scheibenliste aus
Kern Schritt 4 und im Bericht. Erst danach folgen die Scheiben.
