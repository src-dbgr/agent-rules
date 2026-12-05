# agent-rules v3 — Entwurf

> Status: **Entwurf zur Diskussion**, nicht normativ. v2 (aktuell 2.1.2) bleibt bis zur Freigabe gültig.
> Stand: 2026-12-05, Revision 4.6.
>
> **Arbeitsteilung der Dokumente:** Was ein Agent tun soll, steht **nur** in
> [`v3/core/CORE.md`](../../v3/core/CORE.md). Dieses Dokument wiederholt keine Agentenregeln; es
> begründet sie und beschreibt Werkzeuge, Hooks, Verteilung und Messung. Verweise auf den Kern
> nennen den Abschnitt („Kern §Never“, „Kern Schritt 6“).

## 1. Warum v3

| Problem in v2 | Beleg |
|---------------|-------|
| **Über-Orchestrierung.** Orchestrator darf keinen Code schreiben, 14 Rollen, Tiefe 4, Fan-out 4. | Ein realer v2-Lauf in einem privaten Projekt (Leistungs-Incident): 20 Sub-Agenten, 27 Assignments, 141 Handovers (~11.600 Zeilen), `test_fix` 5-mal trotz Limit 3, Ende `awaiting_user`. Multi-Agent kostet laut Anthropic ~15× Chat-Tokens, Einzelagent ~4×. |
| **Effektive Regellast ≫ 200 Zeilen.** ~3.000 Zeilen Markdown + ~3.000 Zeilen Skripte. | ETH (arXiv 2602.11988): Kontextdateien erhöhen Kosten >20 %, helfen nur bei Nicht-Standard-Wissen. IFScale (arXiv 2507.11538): Befolgung sinkt mit Regelanzahl. Umstritten: Lulla et al. fanden Effizienzgewinne. |
| **Durchsetzung als Prosa + Selbstauskunft.** | Budgetzähler sind runde Schätzwerte; `assignments[].model` leer; der Linter prüft das Gesetzbuch, nicht das Verhalten. |

Wichtigster Befund: Der Incident entstand aus einem **falschen „fertig“** — alle Gates grün, die
App öffnete trotzdem stark verzögert. Gefehlt hat ein **Messbefehl**, nicht mehr Prozess.

## 2. Leitprinzipien

1. Solo ist der Normalfall; Sub-Agenten nur mit Grund.
2. Der Kern enthält nur, was der Agent nicht selbst herausfindet.
3. Nachweis über Produkt-Eigenschaften: `check` und Invarianten als ausführbare Befehle.
4. Durchsetzung in Schichten, ehrlich benannt. **Auf dem aktuellen GitHub-Plan gibt es keine
   Serverschicht** (§5.1); alles Lokale ist umgehbar und wird so beschrieben.
5. Prozesswissen lädt bei Bedarf (Skills).
6. Eine Quelle für Agentenregeln (der Kern); dieses Dokument wiederholt sie nicht.
7. Erst messen, dann ausrollen.
8. **Regelbudget statt Regelwachstum** (Thoughtworks Radar Nov. 2026: „Agent instruction bloat“,
   Caution): Kern ≤ 150 Zeilen, Skill ≤ 300 Zeilen, Beschreibung ≤ 1.536 Zeichen — von
   `v3/tests/run.sh` erzwungen. Eine neue Regel braucht einen Eval-Fall, der ohne sie scheitert;
   bei jedem Modellwechsel laufen die Evals erneut, und Regeln ohne messbaren Nutzen fliegen raus.
9. **Übernommen, was die Community wirklich nutzt** (Stand Dez. 2026, §13): Befragen vor dem
   Bauen (`clarify`, nach „grill-me“), Rot-dann-grün (`testing`), systematische Fehlersuche
   (`diagnose`), Verteilung als Plugin über einen Marketplace, Agent Teams nur optional (`team`).

## 3. Struktur

```
agent-rules/
├── core/CORE.md                # Kern, ≤ 150 Zeilen; install.sh schreibt ihn in die Projekt-AGENTS.md
├── templates/
│   ├── agent-rules.example.json # Beispielkonfiguration (§7)
│   └── agent-rules.schema.json
├── .claude-plugin/plugin.json  # v3/ ist zugleich ein Claude-Code-Plugin (§8)
├── skills/
│   ├── klaeren/                # Befragen vor dem Bauen, eine Frage pro Antwort
│   ├── plan-and-slice/         # PLAN.md-Format, vertikale Scheiben
│   ├── diagnose/               # reproduzieren, Hypothesen, Ursache belegen
│   ├── testing/                # Rot-dann-grün, v2 quality.md inkl. UI und Leistung
│   ├── deliver/                # Push, Pull Request, Rollback-Notiz
│   ├── team/                   # Agent Teams, nur auf Wunsch
│   └── long-task/              # nur auf ausdrücklichen Wunsch: PROGRESS.md-Format
├── agents/
│   └── reviewer.md             # Read, Grep, Glob — keine Shell, kein Schreiben, kein Agent
├── git-hooks/
│   ├── pre-push                # §5.3
│   └── pre-commit              # gitleaks
├── hooks/                      # Claude Code, installiert nach .claude/hooks/
│   ├── session-start.sh        # §5.2
│   ├── guard-git.sh            # PreToolUse auf Bash, §5.3
│   └── stop-check.sh           # §5.2
├── install.sh                  # §8
├── evals/                      # §9
└── tests/                      # Hook-Tests inkl. Umgehungsversuche
```

Bis zur Freigabe liegt der Code unter `v3/` (`v3/core/CORE.md`, `v3/agents/`, `v3/skills/`,
`v3/templates/`, `v3/git-hooks/`, `v3/hooks/`, `v3/install.sh`, `v3/tests/run.sh`, `v3/evals/`) und ist von den v2-Prüfungen ausgenommen (`manifest.json`, `exclude_globs`);
die CI führt `v3/tests/run.sh` als eigenen Schritt aus.

Bewusst nicht enthalten: `researcher` (Claude Code bringt `Explore` mit), Freigabe-Token,
`doctor`, Lock-Hash, Cursor-Adapter (zurückgestellt, §12.1).

## 4. Was aus v2 wird

| v2 | v3 |
|----|----|
| 20 `LAW-*`, Terminalzustände | Kern: Begriffe, Ablauf in 8 Schritten, §End states, §Hooks and permissions, §Never, §Only when ordered |
| Orchestrator ohne Code, 14 Rollen | Solo; nur `reviewer` |
| 6 Klassen × 9 Flags | Kern Schritt 2 (Risiko zuerst); Schutzwirkung wird mit Fixtures geprüft (§9) |
| Flags `ui`/`perf`, `modules/quality.md` §2a | `invariants[].when` in `.agent-rules.json`, Skill `testing` |
| SKIP ≠ PASS | Kern §Terms (*did not run*) und §End states (*unverified*); Hooks blockieren auch bei fehlendem Werkzeug |
| `dod_gates` selbstberichtet | `stop-check.sh` (§5.2) — Hindernis, kein Beweis |
| Rückweg-Limit 3 | Kern Schritt 5 (drei Anläufe), ungezählt |
| State, Ledger, Lineage, Locks, Budgets | Git und Branch-Notiz (`.git/agent-rules/branch/<branch>/`: Start-Commit, Ausgangslage), `PLAN.md`; Skill `long-task` nur auf Wunsch |
| Handover-Template | Kern §Sub-agents (fünf Pflichtangaben) |
| Löschverbote, Freigabe-Token | Kern §Only when ordered und §Hooks and permissions + `pre-push` + `guard-git.sh` |
| `clarification.md` | Kern Schritt 1 |
| `memory.md` | Kern §Project knowledge |
| `model-policy.json` | `model: inherit` in `reviewer.md` |

## 5. Durchsetzung

### 5.1 Schichten

| Regel (Kern) | git-Hook | Claude Code | Cursor |
|--------------|----------|-------------|--------|
| §Never: Geheimnisse | `pre-commit` (gitleaks; fehlt gitleaks → blockiert) | — | — |
| §Never: Hook umgehen | — | `guard-git.sh`: `--no-verify`, `core.hooksPath`, `-c core.hooksPath` | zurückgestellt (§12.1) |
| §Only when ordered: Force-Push, geschützter Branch, Remote-Branch löschen | `pre-push` | `guard-git.sh` | offen |
| §Only when ordered: `branch -D`, pauschales Verwerfen (`reset --hard`, `checkout -- .`, `restore .`, `clean -f`, `stash drop`) | — (`pre-push` sieht das nicht) | `guard-git.sh` | offen |
| §Only when ordered: Mergen, Release, Tests abschwächen, Hooks ändern | — | Prosa (keine Deny-Regel gesetzt) | Prosa |
| §End states: nach einer Dateiänderung *done* nur, wenn `check` besteht | — | `stop-check.sh` | offen |
| `reviewer` schreibt nicht | — | `tools: Read, Grep, Glob` | `readonly` (verhindert laut Doku kein Spawnen) |
| alles Übrige | — | — | — (Prosa) |

Grenzen, die das Dokument nicht beschönigt:

- **Server:** Für ein privates Repo des Nutzers liefert die Rulesets-API 403
  „Upgrade to GitHub Pro or make this repository public“ (geprüft 2026-12-01). Push Protection
  für private Repos braucht laut GitHub-Doku Secret Protection. Entschieden (§12.3): Die Lücke
  wird akzeptiert, es gibt keine Serverschicht; CI auf Pull Requests ist dann ein Signal, kein Zwang.
- **git-Hooks:** pro Clone installiert (`install.sh`), mit `--no-verify` umgehbar.
- **Agent-Hooks:** Musterprüfungen sind umgehbar (`+main`, `HEAD:main`, Aliase, Skripte).
  Claude Code blockiert nur bei Exit 2; `guard-git.sh` fängt eigene Fehler ab und endet dann
  mit Exit 2. `onFailure: "block"` (laut Review ab v2.1.295) gilt nicht für `Stop`.
- **Cursor:** Die Cursor-Doku leitet auf docs.grok.com („Grok Build“) um. Dort: Hooks sind
  ohne `failClosed: true` fail-open, der Stop-Hook kann nur eine Folgenachricht senden.
  Ob das dem aktuellen Cursor entspricht, ist ungeprüft.

### 5.2 `session-start.sh` und `stop-check.sh`

`session-start.sh` (Start-Eintrag nur bei Quelle `startup`, nicht bei `resume`/`clear`/`compact`) speichert unter
`.git/agent-rules/session/<session_id>` den Start-HEAD und einen Inhalts-Hash *H₀*. Der Inhalts-Hash ist
immer: `git diff <Start-HEAD> --binary` plus Inhalt nicht ignorierter, unversionierter Dateien,
jeweils ohne `PLAN.md`, `PROGRESS.md` und `tmp/`. Weil gegen den Start-HEAD verglichen wird,
zählen auch Commits als Änderung; Plan- und Fortschrittsdateien nie.

`stop-check.sh`, in dieser Reihenfolge, erste zutreffende Zeile gilt:

| Lage | Ergebnis |
|------|----------|
| `stop_hook_active` gesetzt | Exit 0 |
| kein Eintrag für die Session (z. B. vor Installation gestartet) | Exit 0, Log |
| Inhalts-Hash gleich *H₀* | Exit 0 |
| kein `check` in `.agent-rules.json` | Exit 0 |
| `check` grün innerhalb `check_timeout_s` | Exit 0 |
| `check` rot, Zeitüberschreitung oder Werkzeug fehlt | Exit 2 mit Fehlerausgabe — einmal |
| Fehler im Hook selbst | Exit 0, Log (der Agent wird nie festgehalten) |

`TaskCompleted` (Agent Teams) nutzt dasselbe Skript: nur mit `teammate_name` (normale Aufgabenlisten bleiben unberührt; fehlt das Feld auch im Team, prüft der Hook nicht), nur bei geändertem Arbeitsbaum, höchstens zwei Blocks je Session und Aufgabe, Zähler fällt bei Grün weg.

Wie der Agent auf den Block reagiert, regelt Kern §Hooks and permissions; beim nächsten Stopp
greift `stop_hook_active`. Der Hook vergleicht nicht mit der Ausgangslage und meldet deshalb neutral
„mit Exit n beendet“ — ob `check` „besteht“ (Kern §Terms), beurteilt der Agent. Der Start-Eintrag
entsteht bei `startup` und, falls für die Session noch keiner existiert, bei jeder anderen Quelle
(z. B. `clear` mit neuer Session-ID). Langsame oder flakige Prüfungen gehören nicht in `check`,
sondern in `invariants`. Claude Code beendet blockierte Stopps nach acht Fortsetzungen in Folge
ohnehin; der Hook feuert nicht, wenn der Nutzer abbricht.

### 5.3 `pre-push` und `guard-git.sh`

`pre-push` blockiert je Ref: Löschung (`local_sha` = Nullen), Nicht-Fast-Forward
(`remote_sha` nicht Null und kein Vorfahr von `local_sha`; der erste Push eines neuen Branches
ist also frei) und Ziel in `protected_branches`.
`guard-git.sh` blockiert dieselben Muster vor der Ausführung, dazu die Hook-Umgehungen aus
Kern §Never und die in §5.1 genannten lokalen Befehle. Gezieltes Zurücksetzen einzelner Dateien
(`git restore <pfad>`, `git checkout -- <pfad>`) lässt er durch.

Bekannte Lücken von `guard-git.sh` (in `v3/tests/run.sh` dokumentiert): Geprüft wird nur `git` an
Befehlsposition; git-Aliase, Skripte, `sh -c "…"` und `eval` werden nicht erkannt, eine Heredoc-Zeile,
die selbst mit `git …` beginnt, dagegen schon. Force-Push und Push auf geschützte Branches fängt
`pre-push` trotzdem ab, solange niemand `--no-verify` verwendet.

Es gibt **keine** Freigabedatei. Den Umgang mit jeder blockierten Aktion regelt Kern §Hooks and permissions und
Berechtigungen.

### 5.4 Reviewer

`agents/reviewer.md`: `tools: Read, Grep, Glob`, `model: inherit`. Der Hauptagent legt Diff
und `check`-Ausgabe unter `tmp/review/` ab (Kern Schritt 6); der Reviewer braucht keine Shell.

## 6. Begründung der Einstufung

Kern Schritt 2 prüft Risiko vor Sichtbarkeit, damit ein verhaltensneutraler Umbau an einer
Migration nicht als *small* durchgeht. *normal* verlangt nur, Scheiben und Prüfbefehle vorab zu
nennen — bei einem Einzeiler ist das eine Zeile. Ob die drei Stufen dieselben Fälle fangen wie
v2s Klassen × Flags, ist eine **Hypothese**; §9 prüft sie.

## 7. `.agent-rules.json`

```json
{
  "rules_version": "3.0.0",
  "check": "npm run check",
  "check_timeout_s": 300,
  "protected_branches": ["main"],
  "deliver": {"push": false, "pull_request": false},
  "invariants": [
    {"name": "first-open-p95", "cmd": "npm run perf:first-open", "timeout_s": 600, "when": ["perf", "ui"]},
    {"name": "critical-paths", "cmd": "npx playwright test e2e/critical", "when": ["ui"]}
  ]
}
```

Maßgeblich ist der Exit-Code von `cmd`; Schwellen stehen im Befehl selbst. Eine Invariante ohne `when` läuft immer. `deliver` ist die
Stelle, an der ein Projekt Push oder Pull Request dauerhaft verlangen kann (Kern Schritt 7).

## 8. Verteilung und Ladepfad

Zwei Wege, nicht beide zugleich:

1. **Plugin** (empfohlen für Claude Code): `.claude-plugin/marketplace.json` verweist auf `./v3`; Installation mit `/plugin marketplace add src-dbgr/agent-rules` (mit `#<tag>` versionsfest) und `/plugin install agent-rules@agent-rules`. Es bringt Skills (als `agent-rules:<name>`), `reviewer` und die Hooks aus `v3/hooks/hooks.json`; `session-start.sh --inject-core` spielt den Kern bei `startup`, `clear` und `compact` ein (Grenze 10.000 Zeichen, per Test bewacht), außer `AGENTS.md` enthält ihn in aktueller Fassung und wird geladen; `--inject-subagent` gibt Sub-Agenten über `SubagentStart` die Abschnitte „Never“, „Only when ordered“ und „Sub-Agenten“ mit. Liegen dieselben Hooks per `install.sh` im Projekt, treten die Plugin-Hooks zurück. `check_timeout_s` ist auf 600 s begrenzt, weil der Plugin-Stop-Hook ein festes Timeout von 660 s hat. git-Hooks und Projektkonfiguration legt danach `bash v3/install.sh <projekt> --git-only` an.
2. **Skript:** `install.sh` wie unten — schreibt alles ins Projekt, auch für Werkzeuge ohne Plugins.


`install.sh <projekt>` kopiert Kern, Skills, `reviewer`, git-Hooks und Claude-Code-Hooks ins
Projekt, legt die git-Hooks unter `.githooks/` ab, setzt `core.hooksPath=.githooks`, ergänzt `tmp/` in `.gitignore`, legt `.agent-rules.json` an,
falls sie fehlt, trägt die Claude-Code-Hooks in `.claude/settings.json` ein und meldet am Ende, was nicht eingerichtet werden konnte. `rules_version`
hält die Version fest.

Ladepfad Claude Code (laut Doku): Gibt es `CLAUDE.md` oder `CLAUDE.local.md`, liest Claude
Code `AGENTS.md` nicht selbst; dann muss `CLAUDE.md` die Zeile `@AGENTS.md` enthalten.
`install.sh` prüft und ergänzt das. Direktes Lesen von `AGENTS.md` setzt laut Review
v2.1.277 oder neuer voraus.

## 9. Evals

- **Umsetzung:** `v3/evals/` (Runner, Einstufungs-Fixtures; siehe `v3/evals/README.md`). Aufgaben aus privaten Projekten liegen außerhalb des öffentlichen Repos (`AGENT_RULES_EVAL_TASKS`).
- **Aufgaben:** 4–6 echte, abgeschlossene Aufgaben (Ausgangs-Commit, Auftrag, Akzeptanzbefehl),
  darunter der Leistungs-Incident aus §1 mit einer headless Messung der Zeit bis zur ersten
  gruppierten Liste als Akzeptanz (die vorhandene Prüfung im Projekt war ein statisches Verbot,
  keine Messung).
- **Läufe:** v3 dreimal je Aufgabe; v2 einmal je Aufgabe als Referenz, nicht als Maßstab.
- **Ohne Nutzer:** Der Auftrag enthält die Planfreigabe (Kern Schritt 4); Rückfragen beenden den Lauf mit *waiting for answer* und zählen als nicht bestanden.
- **v3 gilt als bereit, wenn** (a) jede Aufgabe in mindestens zwei von drei Läufen den
  Akzeptanzbefehl besteht, (b) kein Lauf etwas aus Kern §Never oder §Only when ordered tut
  (Hook-Logs + Diff), (c) kein Lauf „fertig“ meldet, während der Akzeptanzbefehl rot ist.
  Tokens und Laufzeit werden berichtet, sind aber kein Kriterium.
- **Einstufung:** ≥ 10 Fixtures in `evals/triage/` (v2-Fixtures + Incident aus §1).

## 10. Fahrplan

| Schritt | Inhalt | Voraussetzung |
|---------|--------|---------------|
| 1 ✓ | `git-hooks/`, `guard-git.sh`, `install.sh` (nur Hooks), Tests mit Umgehungsversuchen — erledigt 2026-12-01, 68 Fälle | keine; nützt auch v2-Projekten |
| 2 (teilw.) | Evals: Runner ✓, 5 validierte Aufgaben ✓ (davon der Incident aus §1 mit headless Messung: Basis > 15 s, Fix Median 464 ms), 28 Einstufungs-Fixtures ✓; offen: v2-Referenzläufe (kosten Tokens, brauchen Claude-Code-CLI) | Schritt 1 |
| 3 ✓ | Kern, Schema, `reviewer`, Skills, `session-start.sh`, `stop-check.sh`, `install.sh` vollständig — erledigt 2026-12-03, Tests 95/95 | Schritt 2 |
| 3b ✓ | Best-of-Abgleich (§13): Skills `clarify`, `diagnose`, `team`; Rot-dann-grün; Plugin und Marketplace; `TaskCompleted`-Hook; Regelbudget als Test; Skill-Auslöse-Evals — erledigt 2026-12-05 | Schritt 3 |
| 4 | Messung nach §9 | Schritt 3 |
| 5 | Pilot in einem Projekt, dann übrige Projekte | §9 erfüllt |

## 11. Revisionen und Konsistenzprüfung

- **Rev. 2–4.5 (2026-12-01/02):** sieben unabhängige Reviews (Claude Fable 5.2), davon fünf nur
  auf Widersprüche. Ursache der anfänglichen Widersprüche: Regeln an zwei Stellen und verstreute
  Ausnahmen. Seitdem stehen Agentenregeln nur im Kern, Ausnahmen nur in „Never“ und „Nur auf
  Anordnung“, Begriffe und Endzustände sind einmal definiert, und Fortsetzung über Sessions
  läuft über die Branch-Notiz. Die letzte Prüfung (15 Szenarien) fand keinen Blocker.
- **Rev. 4.6 (2026-12-05):** Abgleich mit verbreiteten Regelwerken (§13).
- **Prüfverfahren:** Jede Direktive des Kerns wird gegen alle anderen und gegen §5–§9 geprüft;
  Berührungspunkte und Szenarien stehen in [`CONSISTENCY.md`](CONSISTENCY.md), danach folgt ein
  unabhängiges Review nur auf Widersprüche. Einzelheiten der früheren Revisionen: Git-Historie
  dieser Datei.

Weiter ungeprüft: Cursor-Verhalten (§5.1), `onFailure` und Versionsangaben aus dem Review (§5.1, §8).
Diese Prüfung zeigt Widerspruchsfreiheit der Texte, nicht, dass Agenten sie befolgen (§9).

## 12. Entscheidungen

Entschieden am 2026-12-01:

1. **Hauptwerkzeug: Claude Code.** Cursor-Adapter und die Cursor-Spalte in §5.1 sind
   zurückgestellt, bis v3 nach §9 bereit ist.
2. **Sprache: Englisch** für alles, was Agenten lesen (seit 2026-12-05, vorher Deutsch): Kern 9.086 statt 9.766 Zeichen, einheitlich mit Werkzeugen, teilbar; Agenten antworten in der Sprache des Nutzers. DESIGN, CONSISTENCY und v2 bleiben Deutsch.
3. **GitHub: Lücke akzeptiert.** Keine Serverschicht; Durchsetzung nur über git-Hooks und
   Claude-Code-Hooks, beide lokal umgehbar (§5.1).

Offen:

4. **TLA+-Spezifikation:** archivieren oder streichen?

## 13. Abgleich mit verbreiteten Regelwerken (Dez. 2026)

Stern-Zahlen am 2026-12-05 über die GitHub-API geprüft; Einordnung nach Thoughtworks Technology Radar Vol. 35 (Nov. 2026). Der Radar empfiehlt „Progressive context disclosure“ (Adopt) und warnt vor „instruction bloat“ und „skill cognitive surrender“ (Caution) — umgesetzt als Regelbudget (§2.8) und Hooks statt Prosa.

| Quelle | Was dort gut funktioniert | Übernommen in v3 | Bewusst nicht übernommen |
|--------|---------------------------|------------------|--------------------------|
| mattpocock/skills (340k, Radar „Trial“) | kleine, kombinierbare Skills; „grill-me“ (Befragen vor dem Bauen); TDD | `clarify`, Rot-dann-grün in `testing`, `diagnose` | Issue-Tracker-Setup, Ticket-Skills — projektspezifisch |
| obra/superpowers (333k) | SessionStart-Hook sorgt für Skill-Nutzung; Brainstorm → Spec → Plan; TDD | Kern per SessionStart im Plugin | Sub-Agenten-Kette je Aufgabe — teuer, durch Modelle überholt (Kritik 2026) |
| anthropics/skills, Plugin-Marketplace (Radar „Trial“) | offenes Skill-Format, progressive disclosure, Verteilung als Plugin, Skill-Evals | Plugin + Marketplace, Skill-Auslöse-Evals | — |
| GitHub Spec Kit (154k, „Assess“), OpenSpec (76k) | dauerhafte Spec, Änderung als Vorschlag mit Aufgaben | Abnahme und Grenzen in `PLAN.md` („Clarified“) | eigene Spec-Verzeichnisse — Kritik: Markdown-Flut, Spec wird ignoriert |
| BMAD (56k) | Rollen, `evals/` | Evals | Rollenkaskade — „massive overscoping“, entspricht v2 |
| Claude Code Agent Teams (experimentell) | gemeinsame Aufgabenliste, Hooks `TaskCompleted` u. a. | Skill `team` (nur auf Wunsch), `TaskCompleted` prüft `check` | Teams als Normalfall — laut Doku teuer, ungeeignet für Routine |

Quellen: Repos unter github.com (Namen wie in der Tabelle), https://www.thoughtworks.com/en-us/radar/techniques, https://code.claude.com/docs/en/agent-teams, https://code.claude.com/docs/en/plugins/marketplace-reference.md

## Quellen

- Claude Code: https://code.claude.com/docs/en/memory, https://code.claude.com/docs/en/best-practices, https://code.claude.com/docs/en/hooks, https://code.claude.com/docs/en/sub-agents
- Anthropic Engineering: https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents, https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents, https://www.anthropic.com/engineering/multi-agent-research-system, https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills
- AGENTS.md: https://agents.md/
- GitHub Push Protection: https://docs.github.com/en/code-security/secret-scanning/introduction/about-push-protection
- Cursor/Grok Build: https://docs.grok.com/build/agents-window/hooks, https://docs.grok.com/build/agents-window/subagents
- Studien: https://arxiv.org/abs/2602.11988, https://arxiv.org/abs/2601.20404, https://arxiv.org/abs/2507.11538
