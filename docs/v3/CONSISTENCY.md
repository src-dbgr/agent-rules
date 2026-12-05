# v3 — Konsistenzprüfung (Revision 4.6)

Geprüft: [`v3/core/CORE.md`](../../v3/core/CORE.md) gegen sich selbst und gegen [`DESIGN.md`](DESIGN.md)
§5–§9. Teil A listet die Stellen, an denen sich Regeln berühren; Teil B spielt 14 Szenarien
durch. Bei jeder Änderung am Kern werden beide Teile nachgeführt.

## A. Berührungspunkte

| # | Berührung | Auflösung |
|---|-----------|-----------|
| 1 | Mehrere Endzustände passen | §Endzustände: erste zutreffende Zeile gilt. |
| 2 | Aufträge ohne Dateiänderung (Frage, nur Push/PR) | Schritt 2 lässt 3–6 entfallen; §Endzustände Zeile 3 *fertig*; Schritt 7 bleibt. |
| 3 | `check` war schon vorher rot | §Begriffe *besteht*: nur Fehler aus der Ausgangslage. Leere Ausgangslage → nur Exit 0; Fehler außerhalb des Auftrags werden dann nicht behoben (Schritt 5, zweite Zeile) → *nicht fertig*, nie ein unbelegtes *fertig*. |
| 4 | Ausgangslage ↔ Fortsetzung über Sessions | Kern Schritt 3, zwei nummerierte Fälle: erhoben nur, wenn du **nicht** fortsetzt **und** `git status` sauber ist; sonst leer. Beim Fortsetzen gilt eine vorhandene Notiz. Weil Folgenachrichten zur selben Aufgabe als *Fortsetzen* gelten, werden eigene frühere Änderungen nicht Ausgangslage. |
| 5 | Start-Commit ↔ Fortsetzung, abgezweigte Branches | Steht in der Branch-Notiz (HEAD beim Anlegen). Fehlt die Notiz beim Fortsetzen (anderer Clone), wird sie neu angelegt: Start-Commit = aktueller HEAD, Ausgangslage leer — definiert, aber die 200-Zeilen-Grenze zählt dann nur ab hier. |
| 6 | Branch-Notiz ↔ Hooks | Liegt unter `.git/`, unversioniert; Schreiben löst keinen Hook aus und fällt unter keine Liste in §Nur auf Anordnung. |
| 7 | Kein `check` | Schritt 5 erste Zeile: committen; §Endzustände *nicht geprüft*. |
| 8 | Prüfbefehl nicht gelaufen (Werkzeug fehlt, Timeout) | §Begriffe mit Timeout-Werten; weder bestanden noch gescheitert; Schritt 5 committet; §Endzustände bewertet die **letzte** Ausführung. |
| 9 | Drei Anläufe ↔ Stop-Hook | Stop-Hook-Meldung ist ein Prüfergebnis unter Schritt 5; nach drei Anläufen committen, *nicht fertig*; Hook blockiert höchstens einmal (DESIGN §5.2). |
| 10 | Stop-Hook ↔ Lauf ohne Dateiänderung | *Dateiänderung* schließt `PLAN.md`, `PROGRESS.md`, `tmp/` aus — wie der Inhalts-Hash (DESIGN §5.2). §Hooks: nur im Bericht nennen; §Endzustände *fertig* bzw. *wartet auf Planfreigabe*. |
| 11 | Stop-Hook ↔ *wartet auf Planfreigabe* | Inhalts-Hash ohne `PLAN.md`, `PROGRESS.md`, `tmp/` (DESIGN §5.2); Zeile 2 (*wartet auf Planfreigabe*) hat Vorrang. |
| 12 | Blockierte Aktion (Commit, Push, Befehl) | Gilt als nicht ausgeführt, steht unter „Offenes“; Endzustand nach §Endzustände. Kein Pflicht-Commit hält den Lauf fest. |
| 13 | Angeordnete Aktion blockiert ↔ §Nie `--no-verify` | Agent nennt den Befehl, Nutzer führt ihn aus (auch mit `--no-verify`). |
| 14 | §Nie „Hook umgehen“ ↔ „installierte Hooks ändern“ | Nie: für **eine Aktion** umgehen. Auf Anordnung: dauerhaft ändern. Pfade stimmen mit DESIGN §3 und §8. |
| 15 | Geheimnisse | Nur in §Nie; Ursache beheben, nie umgehen. |
| 16 | „nur, was der Auftrag verlangt“ ↔ Fehler außerhalb / „Tests löschen“ | Fehler außerhalb: nicht beheben (Schritt 5). Tests löschen nur, wenn der Auftrag genau das verlangt (= Anordnung). |
| 17 | `deliver` ↔ geschützter Branch, Mergen | `deliver` erlaubt nur Push des Arbeitsbranches und PR; Konfiguration lockert nichts. |
| 18 | Erster Push eines neuen Branches ↔ `pre-push` | Null-`remote_sha` ist frei (DESIGN §5.3). |
| 19 | Pauschales vs. gezieltes Zurücksetzen | Pauschal auf Anordnung; einzelne eigene Dateien frei; `guard-git.sh` blockiert nur pauschal. |
| 20 | `branch -D` ↔ `branch -d` | `-d` frei; `-D` auf Anordnung; Hook blockiert nur `-D`. |
| 21 | 200-Zeilen-Grenze | Gegen den Start-Commit aus der Branch-Notiz; über Sessions stabil, solange die Notiz existiert (siehe #5). |
| 22 | Fragen ↔ kein Nutzer erreichbar | Fragen beenden den Lauf immer mit *wartet auf Antwort*, interaktiv wie ohne Nutzer; keine Sonderregel nötig. |
| 23 | Branch ↔ `PLAN.md` | Branch und Branch-Notiz in Schritt 3, vor jedem Schreiben. |
| 24 | Review-Befunde | Beheben (zählt als Anlauf) oder begründet unter „Offenes“; sonst *nicht fertig*. |
| 25 | `check` scheitert in Schritt 6 | Schritt 6 verweist auf Schritt 5. |
| 26 | Sub-Agent ↔ Ablauf | Nur Schritt 5 ohne Commit, nur eigener Prüfbefehl, *besteht* = Exit 0; drei Rückgabezustände. |
| 27 | Review-Pflicht ↔ „Sub-Agenten nur mit Grund“ | Review ist einer der Gründe. |
| 28 | `reviewer` ohne Shell | Ändert nichts; Diff und `check`-Ausgabe legt der Hauptagent unter `tmp/review/` ab (Kern Schritt 6, Skill `team`); `tmp/` ist gitignored, wo `install.sh` lief. |
| 29 | Berechtigungsregeln | Kern §Hooks und Berechtigungen gilt für Hooks und vom Nutzer gesetzte Berechtigungsregeln; `install.sh` setzt selbst keine Deny-Regel. |
| 30 | DESIGN beschreibt Agentenverhalten | Nein; §4 und §5 verweisen auf Kernabschnitte (Schritt 5, §Begriffe, §Endzustände, §Hooks und Berechtigungen). |
| 32 | Auftrag behebt einen Fehler, der in der Ausgangslage steht | §Begriffe *besteht*: dieser Fehler zählt nie als Ausgangslage. |
| 33 | Planfreigabe ↔ neue Session | Freigabe ist *Fortsetzen*; Schritt 4 vermerkt `Freigegeben: <Datum>` in `PLAN.md`. |
| 34 | Sub-Agent: Fehler außerhalb des Auftrags / kein Prüfbefehl | *nicht fertig* bzw. *nicht geprüft* (Kern §Sub-Agenten). |
| 35 | Blockierter Prüfbefehl / Notiz nicht schreibbar | Prüfbefehl gilt als *nicht gelaufen*; Ausgangslage leer, Start-Commit = HEAD bei Laufbeginn (Kern §Hooks und Berechtigungen). |
| 36 | Commit ↔ fremde uncommittete Änderungen | Schritt 5: nur eigene Dateien committen. |
| 31 | Kernlänge | 150 Zeilen; Budget ≤ 150 (DESIGN §2.8), von `v3/tests/run.sh` erzwungen. |
| 37 | Skill `klaeren` (eine Frage pro Antwort, höchstens fünf) ↔ Kern Schritt 1 (höchstens drei Fragen je Lauf) | Grenze gilt je Lauf; `klaeren` stellt eine je Lauf. Endzustand *wartet auf Antwort* nennt beide Quellen. |
| 38 | `klaeren` bei *riskant* ↔ Einstufung erst in Schritt 2 | `klaeren` steht in Schritt 4, nach der Einstufung. |
| 39 | Teammate eines Agent-Teams ↔ Hauptagent-Regeln | Kern §Sub-Agenten gilt auch für Teammates; der Spawn-Auftrag beginnt mit „Du bist Teammate.“ (Skill `team`). |
| 40 | Skill `team` ↔ Einstellung `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` | Der Agent setzt sie nicht; ohne sie arbeitet er ohne Team weiter. |
| 41 | `TaskCompleted` ↔ normale Sessions mit Aufgabenliste, Review-Teammates, drei Anläufe | Hook prüft nur mit `teammate_name` und nur bei geändertem Arbeitsbaum; höchstens zwei Blocks je Session und Aufgabe. Kern §Hooks: ohne eigene Dateiänderung nur melden und erneut abschließen. |
| 42 | Plugin spielt Kern ein ↔ Kern schon in `AGENTS.md` | Nur eine aktuelle, von Claude Code geladene Fassung unterdrückt das Einspielen (#50); bei älterer Fassung sagt die Kopfzeile, dass der eingespielte Kern vorgeht. |
| 43 | Plugin und `install.sh` zugleich | DESIGN §8: nicht beide; zum Plugin passt `install.sh --git-only`; technisch abgesichert durch #51. |
| 44 | `diagnose` „keine abgeschwächte Assertion“ ↔ §Nur auf Anordnung | Gleiche Regel, im Skill nur wiederholt und auf den Kern verwiesen. |
| 45 | Teammates committen nicht ↔ Kern Schritt 5 „nur Dateien aus deinem Auftrag“ | Der Hauptagent committet auch die Dateien seiner Sub-Agenten und Teammates (Kern Schritt 5, Skill `team`). |
| 46 | Teammate: „nur Prüfbefehl aus dem Auftrag“ ↔ `TaskCompleted` prüft `check` | Skill `team` gibt schreibenden Teammates einen mit `check` vereinbaren Prüfbefehl; Hook-Meldungen behandelt der Teammate nach Kern §Hooks. |
| 47 | Test zuerst ↔ Skill `testing` erst beim Prüfen | Kern Schritt 5: bei Verhaltensänderung zuerst der Test (Skill `testing`); Schritt 6 nennt den Skill nicht mehr. |
| 48 | `diagnose` ohne Reproduktion ↔ Endzustände | Keine Frage; §Endzustände: *nicht fertig* („Fehler ließ sich nicht reproduzieren“) steht vor dem *fertig* ohne Dateiänderung, das nur gilt, wenn der Auftrag keine Änderung verlangte. |
| 49 | Befragung auf Wunsch (`klaeren` ohne Obergrenze) ↔ Kern Schritt 1 | Schritt 1 nennt den Fall ausdrücklich; je Lauf eine Frage, damit innerhalb von „höchstens drei je Lauf“. |
| 50 | Plugin-Kern ↔ veraltete Fassung in `AGENTS.md` oder `CLAUDE.md` ohne Import | `session-start.sh` spielt den Kern dann trotzdem ein; nur aktuelle, geladene Fassung unterdrückt ihn. |
| 51 | Plugin und `install.sh` zugleich | Plugin-Stop-/Guard-Hooks treten zurück, wenn die installierten Hooks existieren und in `.claude/settings.json` registriert sind; das Einspielen des Kerns richtet sich nur nach #42/#50. |
| 52 | Kerngröße ↔ SessionStart-Grenze 10.000 Zeichen | Test in `v3/tests/run.sh` prüft eingespielten Kern < 10.000 Zeichen. |
| 53 | Vorlage `PLAN.md` ↔ „enthält schon `Freigegeben:`“ | Die Vorlage enthält die Zeile nicht; sie entsteht erst bei Freigabe (Skill `plan-and-slice`). |
| 54 | Antwort auf Rückfrage (= Fortsetzen) ↔ noch kein Arbeitsbranch | Schritt 1 wechselt nur, wenn die frühere Aufgabe einen Arbeitsbranch hat; Schritt 3 legt sonst einen an, und Fall 1 erhebt die Ausgangslage, weil der Branch in diesem Lauf entstand. |
| 55 | Fragen in Schritt 1 ↔ Skill `klaeren` | Höchstens drei je Lauf, mit `klaeren` eine; `klaeren` folgt bei *riskant* in Schritt 4 oder auf ausdrücklichen Wunsch. |
| 56 | Skill `deliver` ↔ Endzustand erst in Schritt 8 | Der Skill setzt keinen Endzustand voraus; Noch-Offenes steht im PR. |
| 57 | `reviewer` ohne Prüfbefehl ↔ Rückgabe *nicht geprüft* | *nicht geprüft* gilt nur für Änderungsaufträge; der Reviewer gibt *fertig* oder *nicht fertig* zurück. |
| 58 | Skills `diagnose`/`testing` ↔ `.agent-rules.json` und Tests | Invarianten und Testlöschungen nur vorschlagen bzw. auf Anordnung (Kern §Nur auf Anordnung). |
| 59 | Test zuerst ↔ nicht testbares Verhalten | Kern Schritt 5 gilt für testbares Verhalten; sonst nennt der Bericht die Ersatzprüfung (Skill `testing`). |
| 60 | Stop-Hook-Meldung ↔ *besteht* gegen die Ausgangslage | Der Hook meldet neutral („mit Exit n beendet“) und verweist auf Kern §Begriffe; der Agent bewertet, ob `check` besteht. |
| 61 | Inhalts-Hash ↔ Arbeitsverzeichnis | Hash und Statusprüfung laufen immer vom Repo-Wurzelverzeichnis aus (`git -C <root>`). |
| 62 | `guard-git.sh` ↔ Text in Heredocs und Nachrichten | Geprüft wird nur `git` an Befehlsposition; Zeilen, die selbst mit `git …` beginnen, bleiben eine bekannte Fehlalarmquelle (DESIGN §5.3). |
| 63 | Sub-Agent im Plugin ↔ veralteter Kern-Block in `AGENTS.md` | Der Sub-Agenten-Auszug trägt denselben Vorrangsatz wie der Hauptagent. |
| 64 | Skill `klaeren` bei *klein*/*normal* | Ergebnis steht vor der Scheibenliste aus Schritt 4 und im Bericht; `PLAN.md` nur bei *riskant*. |
| 65 | `/clear` mit neuer Session-ID ↔ Stop-Check | `session-start.sh` legt einen Start-Eintrag an, wenn für die Session noch keiner existiert. |

## B. Szenarien

| Szenario | Weg | Ende |
|----------|-----|------|
| (a) Frage | 1 → 2 (3–6 entfallen) → 8. Stop-Hook: Hash gleich *H₀*, oder Block → nur im Bericht. | *fertig* |
| (b) *klein* | 3 (Branch, Notiz, Ausgangslage) → 4 (Scheibe = `check`) → 5 (besteht → Commit) → 6 → 8. | *fertig* |
| (c) *normal*, UI, `check` vorher rot | 3: Ausgangslage rot in Notiz → 5: besteht = nur Ausgangsfehler → Commits → 6 → 8. Stop-Hook blockiert einmal; Ergebnis besteht → erneuter Stopp passiert. | *fertig*, Ausgangsfehler genannt |
| (d) *riskant*, ohne Nutzer | 3 → 4: `PLAN.md`, Commit (blockiert: „Offenes“). Stop-Hook: Hash ohne `PLAN.md` gleich *H₀*. | *wartet auf Planfreigabe* |
| (e) Push auf `main` angeordnet | Kein Dateiauftrag → 7 → Hook blockiert → „Offenes“ mit Befehl. | *fertig* |
| (f) paralleler Sub-Agent | Schritt 5 ohne Commit, eigener Prüfbefehl, Exit 0 = besteht. | Rückgabe *fertig* / *nicht fertig* / *nicht geprüft* |
| (g) `reviewer` | Liest `tmp/review/`, ändert nichts. | Rückgabe *fertig* mit Befunden |
| (h) Fortsetzung in neuer Session | Nutzer sagt „fortsetzen“ → 1: auf den Branch der Aufgabe wechseln (unklar → fragen), dort `PLAN.md`, Notiz, `git log`. 3: Notiz gilt. Ohne Notiz: neu mit Start = HEAD, Ausgangslage leer (Fall 2). | nach §Endzustände |
| (i) kein `check` | 5 committet; Stop-Hook Exit 0. | *nicht geprüft* |
| (j) gitleaks fehlt | `pre-commit` blockiert jeden Commit → nicht ausgeführt, „Offenes“. Nächste Session mit Fortsetzen: Notiz gilt, Ausgangslage unverändert; ohne Notiz leer. Nur eigene Dateien werden committet. | nach §Endzustände, unversionierte Änderungen unter „Offenes“ |
| (k) Nutzer gibt Plan in nächster Nachricht frei | Freigabe = Fortsetzen → 1 liest `PLAN.md` und Notiz; 4 vermerkt `Freigegeben`, committet → 5. Spätere Sessions sehen `Freigegeben:` und warten nicht erneut. | nach §Endzustände |
| (l) Review-Befund, den der Agent nicht teilt | Schritt 6: begründet unter „Offenes“. | *fertig* (wenn alles besteht) |
| (m) Nutzer nennt bestehenden Branch mit eigenen, uncommitteten Änderungen | 3: Branch des Nutzers; nicht fortsetzen, aber `git status` schmutzig → Fall 2, Ausgangslage leer → *besteht* nur Exit 0; vorbestehende Fehler → Schritt 5 Zeile 2. | *nicht fertig* mit Fehlern unter „Offenes“, oder *fertig* bei Exit 0 |
| (n) `check` überschreitet `check_timeout_s` | *nicht gelaufen* → Schritt 5 committet; Stop-Hook blockiert einmal → Prüfergebnis „nicht gelaufen“. | *nicht geprüft* (letzte Ausführung) |

Nicht abgedeckt: ob die Werkzeuge sich wie in DESIGN §5 beschrieben verhalten, und ob Agenten
die Regeln befolgen (DESIGN §9).
