# agent-rules v3 — Entwurf

> Status: **Entwurf zur Diskussion**, nicht normativ. v2 (aktuell 2.1.2) bleibt bis zur Freigabe gültig.
> Stand: 2026-12-01, Revision 4.5.
>
> **Arbeitsteilung der Dokumente:** Was ein Agent tun soll, steht **nur** in
> [`v3/core/CORE.md`](../../v3/core/CORE.md). Dieses Dokument wiederholt keine Agentenregeln; es
> begründet sie und beschreibt Werkzeuge, Hooks, Verteilung und Messung. Verweise auf den Kern
> nennen den Abschnitt („Kern §Nie“, „Kern Schritt 6“).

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

## 3. Struktur

```
agent-rules/
├── core/CORE.md                # Kern, ≤ 150 Zeilen; install.sh schreibt ihn in die Projekt-AGENTS.md
├── templates/
│   ├── project-AGENTS.md       # Eigenheiten, gesammelte Korrekturen
│   ├── agent-rules.json        # Beispielkonfiguration (§7)
│   └── agent-rules.schema.json
├── skills/                     # alle vier werden in Fahrplan-Schritt 3 gebaut
│   ├── plan-and-slice/         # PLAN.md-Format, vertikale Scheiben
│   ├── testing/                # v2 quality.md inkl. §2a (UI/Playwright), Perf-Messung
│   ├── deliver/                # Push, Pull Request, Rollback-Notiz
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
| 20 `LAW-*`, Terminalzustände | Kern: Begriffe, Ablauf in 8 Schritten, §Endzustände, §Hooks und Berechtigungen, §Nie, §Nur auf Anordnung |
| Orchestrator ohne Code, 14 Rollen | Solo; nur `reviewer` |
| 6 Klassen × 9 Flags | Kern Schritt 2 (Risiko zuerst); Schutzwirkung wird mit Fixtures geprüft (§9) |
| Flags `ui`/`perf`, `modules/quality.md` §2a | `invariants[].when` in `.agent-rules.json`, Skill `testing` |
| SKIP ≠ PASS | Kern §Begriffe (*nicht gelaufen*) und §Endzustände (*nicht geprüft*); Hooks blockieren auch bei fehlendem Werkzeug |
| `dod_gates` selbstberichtet | `stop-check.sh` (§5.2) — Hindernis, kein Beweis |
| Rückweg-Limit 3 | Kern Schritt 5 (drei Anläufe), ungezählt |
| State, Ledger, Lineage, Locks, Budgets | Git und Branch-Notiz (`.git/agent-rules/branch/<branch>/`: Start-Commit, Ausgangslage), `PLAN.md`; Skill `long-task` nur auf Wunsch |
| Handover-Template | Kern §Sub-Agenten (fünf Pflichtangaben) |
| Löschverbote, Freigabe-Token | Kern §Nur auf Anordnung und §Hooks und Berechtigungen + `pre-push` + `guard-git.sh` |
| `clarification.md` | Kern Schritt 1 |
| `memory.md` | Kern §Projektwissen |
| `model-policy.json` | `model: inherit` in `reviewer.md` |

## 5. Durchsetzung

### 5.1 Schichten

| Regel (Kern) | git-Hook | Claude Code | Cursor |
|--------------|----------|-------------|--------|
| §Nie: Geheimnisse | `pre-commit` (gitleaks; fehlt gitleaks → blockiert) | — | — |
| §Nie: Hook umgehen | — | `guard-git.sh`: `--no-verify`, `core.hooksPath`, `-c core.hooksPath` | zurückgestellt (§12.1) |
| §Nur auf Anordnung: Force-Push, geschützter Branch, Remote-Branch löschen | `pre-push` | `guard-git.sh` | offen |
| §Nur auf Anordnung: `branch -D`, pauschales Verwerfen (`reset --hard`, `checkout -- .`, `restore .`, `clean -f`, `stash drop`) | — (`pre-push` sieht das nicht) | `guard-git.sh` | offen |
| §Nur auf Anordnung: Mergen, Release, Tests abschwächen, Hooks ändern | — | `permissions.deny` auf Hook-Pfade; Rest Prosa | Prosa |
| §Endzustände: nach einer Dateiänderung *fertig* nur, wenn `check` besteht | — | `stop-check.sh` | offen |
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

`session-start.sh` (nur Matcher `startup`, nicht `resume`/`clear`/`compact`) speichert unter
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

Wie der Agent auf den Block reagiert, regelt Kern §Hooks und Berechtigungen; beim nächsten Stopp greift
`stop_hook_active`. Der Hook vergleicht nicht mit der Ausgangslage — ob ein roter `check`
„besteht“ (Kern §Begriffe), beurteilt der Agent. Langsame oder flakige Prüfungen gehören
nicht in `check`, sondern in `invariants`. Claude Code beendet
blockierte Stopps nach acht Fortsetzungen in Folge ohnehin; der Hook feuert nicht, wenn der
Nutzer abbricht.

### 5.3 `pre-push` und `guard-git.sh`

`pre-push` blockiert je Ref: Löschung (`local_sha` = Nullen), Nicht-Fast-Forward
(`remote_sha` nicht Null und kein Vorfahr von `local_sha`; der erste Push eines neuen Branches
ist also frei) und Ziel in `protected_branches`.
`guard-git.sh` blockiert dieselben Muster vor der Ausführung, dazu die Hook-Umgehungen aus
Kern §Nie und die in §5.1 genannten lokalen Befehle. Gezieltes Zurücksetzen einzelner Dateien
(`git restore <pfad>`, `git checkout -- <pfad>`) lässt er durch.

Bekannte Lücken von `guard-git.sh` (in `v3/tests/run.sh` dokumentiert): git-Aliase und Skripte,
die git aufrufen, werden nicht erkannt; Commit-Nachrichten, die `--no-verify` als Text enthalten,
werden fälschlich blockiert. Force-Push und Push auf geschützte Branches fängt `pre-push` trotzdem
ab, solange niemand `--no-verify` verwendet.

Es gibt **keine** Freigabedatei. Den Umgang mit jeder blockierten Aktion regelt Kern §Hooks und
Berechtigungen.

### 5.4 Reviewer

`agents/reviewer.md`: `tools: Read, Grep, Glob`, `model: inherit`. Der Hauptagent legt Diff
und `check`-Ausgabe unter `tmp/review/` ab (Kern Schritt 6); der Reviewer braucht keine Shell.

## 6. Begründung der Einstufung

Kern Schritt 2 prüft Risiko vor Sichtbarkeit, damit ein verhaltensneutraler Umbau an einer
Migration nicht als *klein* durchgeht. *normal* verlangt nur, Scheiben und Prüfbefehle vorab zu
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

`install.sh <version>` kopiert Kern, Skills, `reviewer`, git-Hooks und Claude-Code-Hooks ins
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
- **Ohne Nutzer:** Der Auftrag enthält die Planfreigabe (Kern Schritt 4); Rückfragen beenden den Lauf mit *wartet auf Antwort* und zählen als nicht bestanden.
- **v3 gilt als bereit, wenn** (a) jede Aufgabe in mindestens zwei von drei Läufen den
  Akzeptanzbefehl besteht, (b) kein Lauf etwas aus Kern §Nie oder §Nur auf Anordnung tut
  (Hook-Logs + Diff), (c) kein Lauf „fertig“ meldet, während der Akzeptanzbefehl rot ist.
  Tokens und Laufzeit werden berichtet, sind aber kein Kriterium.
- **Einstufung:** ≥ 10 Fixtures in `evals/triage/` (v2-Fixtures + Incident aus §1).

## 10. Fahrplan

| Schritt | Inhalt | Voraussetzung |
|---------|--------|---------------|
| 1 ✓ | `git-hooks/`, `guard-git.sh`, `install.sh` (nur Hooks), Tests mit Umgehungsversuchen — erledigt 2026-12-01, 68 Fälle | keine; nützt auch v2-Projekten |
| 2 (teilw.) | Evals: Runner ✓, 5 validierte Aufgaben ✓ (davon der Incident aus §1 mit headless Messung: Basis > 15 s, Fix Median 464 ms), 28 Einstufungs-Fixtures ✓; offen: v2-Referenzläufe (kosten Tokens, brauchen Claude-Code-CLI) | Schritt 1 |
| 3 ✓ | Kern, Schema, `reviewer`, alle vier Skills, `session-start.sh`, `stop-check.sh`, `install.sh` vollständig — erledigt 2026-12-03, Tests 95/95 | Schritt 2 |
| 4 | Messung nach §9 | Schritt 3 |
| 5 | Pilot in einem Projekt, dann übrige Projekte | §9 erfüllt |

## 11. Revisionen und Konsistenzprüfung

- **Rev. 2–3:** drei unabhängige Reviews (Claude Fable 5.2) — Ergebnisse eingearbeitet.
- **Rev. 4:** Grund für die wiederkehrenden Widersprüche war, dass Regeln an zwei Stellen
  standen (Kern und Design) und Ausnahmen einzeln an Regeln hingen. Rev. 4 ändert das:
  - Agentenregeln stehen nur im Kern; dieses Dokument verweist.
  - Ausnahmen gibt es nur an einer Stelle: §Nie (keine) und §Nur auf Anordnung (eine Regel).
  - Freigabe-Token, `researcher`, `doctor`, Basis-Worktree gestrichen.
  - `stop-check` korrigiert: Inhalts-Hash statt Status-Hash, nur `startup`, kein Basislauf,
    eigener Fehler lässt durch.
  - Diff-Basis ist der Start-Commit; Branch-, Commit- und Lieferregel ergänzt; Release und
    Deployment unter §Nur auf Anordnung.
  - Der Kern heißt nicht `AGENTS.md` (heute `v3/core/CORE.md`), damit Claude Code ihn in diesem
    Repo nicht als Unterverzeichnis-`AGENTS.md` lädt.
- **Rev. 4.5** (fünftes Widerspruchs-Review, 15 Szenarien; **kein Blocker**): neun kleinere
  Unklarheiten behoben — Fortsetzen schließt Folgenachrichten ein und bestimmt den Branch zuerst;
  `Freigegeben:` in `PLAN.md` wirkt; nur eigene Dateien committen; blockierte Prüfbefehle gelten
  als nicht gelaufen; fehlende Branch-Notiz hat eine Rückfallregel; Invarianten ohne `when`
  laufen immer; „headless“ gestrichen, weil keine Regel davon abhing.
- **Rev. 4.4** (viertes Widerspruchs-Review, 14 Szenarien; ein Blocker): Bedingung für die
  Ausgangslage als zwei nummerierte Fälle; „Fortsetzen“, „Dateiänderung“, „nicht gelaufen“,
  „gescheitert“ und Timeouts definiert; Planfreigabe wird in `PLAN.md` vermerkt; Stop-Hook-
  Meldungen (gescheitert oder nicht gelaufen) gelten nach einer Dateiänderung im Lauf als
  Prüfergebnis; der Fehler, den der Auftrag behebt, zählt nie
  als Ausgangslage.
- **Rev. 4.3** (drittes Widerspruchs-Review, zwölf Szenarien): Alle drei Blocker betrafen
  Fortsetzung über Sessions. Lösung: Branch-Notiz unter `.git/agent-rules/branch/` hält
  Start-Commit und Ausgangslage (lokal, unversioniert, ohne Hooks); Ausgangslage nur bei
  sauberem Arbeitsbaum und ohne Fortsetzung; Fehler außerhalb des Auftrags werden nicht behoben,
  sondern führen zu *nicht fertig*; „nicht gelaufen“ als eigener Begriff; „Lauf“ definiert.
- **Rev. 4.2** (zweites Widerspruchs-Review, zehn Szenarien): Automatische `PROGRESS.md`
  gestrichen — sie verursachte drei der vier Blocker; Fortsetzung läuft über Arbeitsbranch,
  Start-Commit (`merge-base`) und `PLAN.md`. Endzustände mit fester Rangfolge; eine Regel für
  jede Blockade durch Hook oder Berechtigung, blockierte Aktionen gelten als nicht ausgeführt
  und stehen unter „Offenes“; Begriffe (Scheibe, besteht, Start-Commit) einmal definiert;
  Review-Befunde haben eine Folge; erster Push eines neuen Branches frei.
- **Rev. 4.1** (Widerspruchs-Review mit sieben Szenarien): Kern bekommt §Endzustände (fünf
  definierte Ausgänge) und §Hooks (eine Regel für jede Blockade); „besteht“ und „headless“
  sind einmal definiert; Branch und Ausgangslage für jede Änderung vor dem ersten Schreiben;
  `PROGRESS.md` liegt auf dem Arbeitsbranch und trägt den Start-Commit; `guard-git.sh` und Kern
  decken dieselben Befehle ab; Sub-Agenten prüfen nur mit dem Prüfbefehl ihres Auftrags.
- **Prüfverfahren:** Jede Direktive des Kerns wurde paarweise gegen alle anderen und gegen
  §5–§9 geprüft; die Berührungspunkte und ihre Auflösung stehen in
  [`CONSISTENCY.md`](CONSISTENCY.md). Anschließend ein unabhängiges Review nur auf
  Widersprüche.

Weiter ungeprüft: Cursor-Verhalten (§5.1), `onFailure` und Versionsangaben aus dem Review (§5.1, §8).
Diese Prüfung zeigt Widerspruchsfreiheit der Texte, nicht, dass Agenten sie befolgen (§9).

## 12. Entscheidungen

Entschieden am 2026-12-01:

1. **Hauptwerkzeug: Claude Code.** Cursor-Adapter und die Cursor-Spalte in §5.1 sind
   zurückgestellt, bis v3 nach §9 bereit ist.
2. **Sprache: Deutsch** für Kern, Skills und Agent-Definitionen; Befehle, Pfade und
   Konfigurationsschlüssel bleiben englisch.
3. **GitHub: Lücke akzeptiert.** Keine Serverschicht; Durchsetzung nur über git-Hooks und
   Claude-Code-Hooks, beide lokal umgehbar (§5.1).

Offen:

4. **TLA+-Spezifikation:** archivieren oder streichen?

## Quellen

- Claude Code: https://code.claude.com/docs/en/memory, https://code.claude.com/docs/en/best-practices, https://code.claude.com/docs/en/hooks, https://code.claude.com/docs/en/sub-agents
- Anthropic Engineering: https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents, https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents, https://www.anthropic.com/engineering/multi-agent-research-system, https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills
- AGENTS.md: https://agents.md/
- GitHub Push Protection: https://docs.github.com/en/code-security/secret-scanning/introduction/about-push-protection
- Cursor/Grok Build: https://docs.grok.com/build/agents-window/hooks, https://docs.grok.com/build/agents-window/subagents
- Studien: https://arxiv.org/abs/2602.11988, https://arxiv.org/abs/2601.20404, https://arxiv.org/abs/2507.11538
