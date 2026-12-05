---
name: team
description: Ein Claude-Code-Agent-Team für parallele Reviews, konkurrierende Fehler-Hypothesen oder getrennte Teilbereiche aufsetzen und führen. Nur laden, wenn der Nutzer ausdrücklich ein Team will; für Routine und sequenzielle Arbeit nicht geeignet.
---

# Agent-Team

Agent Teams (Claude Code, experimentell) sind mehrere Instanzen mit eigenem Kontext, gemeinsamer
Aufgabenliste und Nachrichten untereinander. Sie kosten deutlich mehr Tokens als eine Session.
Doku: https://code.claude.com/docs/en/agent-teams

## Wann

Nur auf ausdrücklichen Wunsch des Nutzers (Kern §Sub-Agenten), und nur für:

- **Review aus mehreren Blickwinkeln** (z. B. Sicherheit, Leistung, Tests) desselben Diffs;
- **Diagnose mit konkurrierenden Hypothesen**, je Teammate eine (Skill `diagnose`);
- **getrennte Teilbereiche** mit getrennten Dateien (z. B. Frontend, Backend, Tests).

Nicht für sequenzielle Arbeit, nicht für Änderungen an denselben Dateien, nicht für Routine.

## Voraussetzung

`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` muss gesetzt sein. Ist es nicht gesetzt, sag das dem
Nutzer und arbeite ohne Team weiter; die Einstellung nimmt der Nutzer selbst vor. Im headless
Modus (`-p`) gibt es keine Teams.

## Aufsetzen

1. Drei bis fünf Teammates. Je Teammate ein Spawn-Auftrag, der mit „Du bist Teammate.“ beginnt
   (Kern §Sub-Agenten), mit: Ziel, erlaubtem Bereich
   (Dateien), Prüfbefehl, Ausgabeformat, Fertig-Kriterium. Teammates erben deinen Kontext
   nicht — alles Nötige steht im Auftrag.
2. Teammates mit Schreibauftrag bekommen disjunkte Dateien. Review-Teammates ändern nichts.
3. Aufgaben in der gemeinsamen Liste so schneiden, dass jede für sich prüfbar ist.

## Führen und Abschließen

- Du bleibst Hauptagent im Sinne des Kerns: Einstufen, Planen, Commits, Liefern, Bericht.
- Eine Team-Aufgabe gilt erst als erledigt, wenn ihr Prüfbefehl besteht. Der installierte
  `TaskCompleted`-Hook prüft `check`, wenn Dateien geändert wurden.
- Teammates führen nichts aus „Nur auf Anordnung“ aus; ihre Rechte sind deine.
- Am Ende: Teammates beenden, Ergebnisse zusammenführen, `check` und Invarianten selbst
  ausführen, Endzustand nach Kern §Endzustände.
