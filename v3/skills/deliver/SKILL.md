---
name: deliver
description: Arbeitsbranch pushen und Pull Request anlegen, mit Rollback-Notiz. Laden, wenn der Auftrag oder deliver in .agent-rules.json Push oder Pull Request verlangt (Kern Schritt 7).
---

# Liefern

## Voraussetzungen

- Geliefert wird in Kern Schritt 7, vor dem Endzustand. Steht noch etwas aus (z. B. ein Prüfbefehl
  gescheitert), liefere trotzdem nur, wenn Auftrag oder `deliver` es verlangen, und nenne es im PR.
- Alle Commits liegen auf dem Arbeitsbranch (`agent/<thema>` oder dem genannten Branch).
- Push auf einen geschützten Branch und Mergen sind „Nur auf Anordnung“ (Kern) — dieser Skill
  macht beides nicht.

## Schritte

1. `git push -u origin <arbeitsbranch>` — ohne `--force`, ohne `--no-verify`.
   Blockiert ein Hook: Kern §Hooks und Berechtigungen.
2. Pull Request nur, wenn verlangt: zuerst `tmp/pr.md` nach der Vorlage unten schreiben, dann
   `gh pr create --base <basis> --head <arbeitsbranch> --title "<titel>" --body-file tmp/pr.md`
   (`<basis>`: der Branch, von dem der Arbeitsbranch abzweigt, meist `main`).
3. Im Bericht: Branch, PR-Link, Endzustand. Nicht mergen, kein Auto-Merge setzen.

## Vorlage `tmp/pr.md`

```markdown
## Was und warum
<ein bis drei Sätze>

## Prüfung
- `check`: <Exit-Code>
- Invarianten: <Name: Exit-Code>
- Vorbestehende Fehler (Ausgangslage): <keine | Liste>

## Rückweg
<Revert dieses PRs genügt | zusätzliche Schritte, z. B. Rückmigration>

## Offen
<Annahmen, blockierte Aktionen, Befunde aus dem Review mit Begründung>
```
