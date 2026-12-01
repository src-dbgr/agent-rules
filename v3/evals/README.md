# v3-Evals

Misst, ob v3 Agenten besser arbeiten lässt als v2 (DESIGN §9). Alles läuft in Wegwerf-Klonen;
die Projekt-Repos werden nur gelesen.

## Aufbau

- `run.sh` — Runner; Ergebnisse landen in `results/` (gitignored).
- `triage/cases.json` — 28 Einstufungs-Fälle für Kern Schritt 2.
- Aufgaben liegen **nicht** in diesem öffentlichen Repo, sondern in `AGENT_RULES_EVAL_TASKS`
  (Default `~/.config/agent-rules/evals/tasks/`), weil sie aus privaten Projekten stammen.

## Aufgabenformat

`<tasks>/<id>/task.json`:

```json
{
  "id": "t1-beispiel",
  "status": "entwurf",
  "repo": "pfad/unter/AGENT_RULES_EVAL_REPOS",
  "base": "<sha vor dem Fix>",
  "fix": "<sha des echten Fixes>",
  "stufe": "normal",
  "prompt": "Auftrag, wie ein Nutzer ihn schreiben würde — ohne die Lösung zu verraten.",
  "setup": "npm ci --no-audit --no-fund",
  "check": "npx jest --silent",
  "hidden_tests": ["pfad/zum/test/aus/dem/fix.test.js"],
  "accept": "npx jest pfad/zum/test/aus/dem/fix.test.js",
  "timeout_s": 2400
}
```

Versteckte Tests stammen aus dem Fix-Commit und kommen erst nach dem Agentenlauf in den Klon.
Sie dürfen nur Schnittstellen benutzen, die es auf dem Basis-Commit schon gibt. Wo es keine
Tests gibt, liegt neben `task.json` ein `accept.sh`; `accept` ist dann `bash .eval-accept.sh`.

## Ablauf

```bash
bash v3/evals/run.sh list
bash v3/evals/run.sh validate <id>                 # kostenlos: Basis rot, Fix grün → status "bereit" setzen
DRY_RUN=1 bash v3/evals/run.sh run <id> v2 1        # zeigt den Aufruf, kostet nichts
```

Echte Läufe kosten Tokens und brauchen das Claude-Code-CLI:

```bash
CLAUDE_BIN=/pfad/zu/claude AGENT_RULES_EVAL_ALLOW_BYPASS=1 bash v3/evals/run.sh run <id> v2 3
bash v3/evals/run.sh report
```

Der Agent läuft mit `--permission-mode bypassPermissions` in einem flachen Klon ohne Remote
und ohne spätere Historie. Er kann trotzdem auf andere Pfade des Rechners zugreifen; wer das
nicht will, startet den Runner in einer VM oder einem Container.
