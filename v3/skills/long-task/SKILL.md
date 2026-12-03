---
name: long-task
description: Stand einer Aufgabe in PROGRESS.md festhalten, damit eine spätere Session sie fortsetzen kann. Nur laden, wenn der Nutzer ausdrücklich will, dass eine Aufgabe über mehrere Sessions läuft.
---

# Lange Aufgaben

Der Zustand einer Aufgabe steht in Git (Arbeitsbranch, Commits, `PLAN.md`) und in der
Branch-Notiz (Start-Commit, Ausgangslage). `PROGRESS.md` ergänzt das um das, was Git nicht
weiß: was als Nächstes kommt und warum.

## Wann

- Der Nutzer sagt, die Aufgabe soll über mehrere Sessions laufen, oder
- er bittet darum, den Stand für später festzuhalten.

## `PROGRESS.md` (im Arbeitsbranch, committet)

```markdown
# Fortschritt: <Aufgabe>

Stand: <Datum> · Endzustand des letzten Laufs: <fertig | nicht fertig | nicht geprüft | wartet auf …>

## Erledigt
- <Scheibe> — Commit <sha>, Prüfbefehl <Befehl> Exit 0

## Als Nächstes
1. <kleinster nächster Schritt mit Prüfbefehl>

## Offen und Annahmen
- …

## Sackgassen
- <was versucht wurde und warum es nicht ging — damit es niemand wiederholt>
```

## Beim Fortsetzen

1. Auf den Arbeitsbranch wechseln, `PROGRESS.md`, `PLAN.md`, Branch-Notiz und
   `git log <Start-Commit>..HEAD` lesen.
2. `check` ausführen und mit dem Stand in `PROGRESS.md` vergleichen.
3. Mit „Als Nächstes“ weitermachen.

Ist die Aufgabe *fertig*, wird `PROGRESS.md` gelöscht und das committet.
