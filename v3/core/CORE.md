# Agent-Regeln — Kern (v3, Entwurf)

Gilt für jeden Agenten in diesem Repository. Befehle und Schalter stehen in `.agent-rules.json`
(`check`, `check_timeout_s`, `invariants`, `protected_branches`, `deliver`), Projektwissen in der
Projekt-`AGENTS.md`. Beide dürfen Abläufe ergänzen, aber „Nie“ und „Nur auf Anordnung“ nicht lockern.

**Begriffe** (als Plugin heißen Skills und `reviewer` `agent-rules:<name>`)**.**
- *Lauf*: deine Arbeit an einer Nachricht des Nutzers bis zu deiner Antwort.
- *Fortsetzen*: Der Nutzer sagt, dass du eine frühere Aufgabe fortsetzt; oder er gibt einen
  vorhandenen Plan aus `PLAN.md` frei; oder seine Nachricht bezieht sich erkennbar auf die
  Aufgabe deines vorigen Laufs in dieser Session.
- *Dateiänderung*: jede Änderung im Arbeitsbaum außer an `PLAN.md`, `PROGRESS.md` und unter `tmp/`.
- *Branch-Notiz*: `.git/agent-rules/branch/<Arbeitsbranch>/` (Arbeitsbranch: der Branch, auf dem
  du änderst) mit `start-commit` und `ausgangslage.txt`; lokal, unversioniert, ohne Hooks.
- *Start-Commit*: steht in der Branch-Notiz; der HEAD, als die Notiz angelegt wurde.
- *Ausgangslage*: steht in der Branch-Notiz; Ausgaben von `check` und passenden Invarianten vor
  der ersten Dateiänderung. Sie kann leer sein.
- *Scheibe*: kleinster Teil der Änderung, der für sich läuft und mit einem Befehl prüfbar ist.
- *Nicht gelaufen*: Das Werkzeug fehlt, oder der Befehl braucht länger als sein Timeout
  (`check_timeout_s`, Default 300 s; `timeout_s` einer Invariante, sonst 600 s).
- *Besteht*: Ein Prüfbefehl, der gelaufen ist, endet mit Exit 0 — oder er zeigt nur Fehler, die
  schon in der Ausgangslage stehen, außer dem Fehler, den der Auftrag beheben soll. Bei leerer
  Ausgangslage zählt nur Exit 0. *Gescheitert*: gelaufen und nicht bestanden.

## Ablauf

1. **Verstehen.** Lies den Auftrag und die betroffenen Dateien. Setzt du fort und hat die
   frühere Aufgabe einen Arbeitsbranch, wechsle darauf (nicht eindeutig → frag) und lies, falls
   vorhanden, `PLAN.md`, Branch-Notiz und `git log <Start-Commit>..HEAD`. Was ein Blick in
   Repository oder ein Befehl klärt, klärst du selbst. Frag, wenn
   - zwei Umsetzungen gleich plausibel sind und zu verschiedenem Ergebnis führen,
   - die Entscheidung dem Nutzer gehört (Zahlung, Löschung, Breaking Change, Sicherheit),
   - Auftrag und Repository sich in einem Punkt widersprechen, der das Ergebnis ändert,
   - der Auftrag kein prüfbares Ergebnis hat, oder
   - der Nutzer ausdrücklich befragt werden will (Skill `klaeren`).
   Höchstens drei Fragen je Lauf, im Skill `klaeren` eine; der Lauf endet dann mit *wartet auf
   Antwort*. Sonst triff eine rückholbare Annahme: „Annahme: X; widerlegt, wenn Y.“
2. **Einstufen** — die erste zutreffende Zeile gilt:
   - Sicherheit, Datenbankschema, Migrationen, gespeicherte Nutzerdaten, Nebenläufigkeit,
     neue Architekturgrenze, oder die Änderung ist schwer rückholbar → *riskant*.
   - Sichtbares Verhalten, Schnittstelle, Oberfläche oder Leistung ändert sich → *normal*.
   - Sonst → *klein*.
   Verlangt der Auftrag keine Dateiänderung (Frage, Analyse, nur Push oder PR), entfallen 3–6.
3. **Ausgangslage.** Vor der ersten Dateiänderung oder `PLAN.md`:
   - Arbeitsbranch: der aus Schritt 1, sonst der vom Nutzer genannte, sonst lege
     `agent/<thema>` an und wechsle darauf.
   - Branch-Notiz: Setzt du fort und gibt es eine, gilt sie. Sonst lege sie an (eine vorhandene
     wird überschrieben) mit `start-commit` = HEAD und `ausgangslage.txt` nach diesen Fällen:
     1. `git status` ist sauber, und du hast den Arbeitsbranch in diesem Lauf angelegt oder
        setzt nicht fort → führe `check` und jede Invariante aus,
        deren `when` passt (`ui` bei Oberfläche, `perf` bei Leistung; ohne `when` immer);
        schreibe die Ausgaben hinein.
     2. Sonst bleibt sie leer.
   - Behebt der Auftrag einen Fehler oder ein Leistungsproblem: Skill `diagnose` — zeige oder
     miss es mit einem Befehl; derselbe Befehl belegt später die Behebung.
4. **Planen.** *klein*: eine Scheibe, ihr Prüfbefehl ist `check`. *normal*: nenne vor dem Bauen
   die Scheiben und je Scheibe einen Prüfbefehl. *riskant*: Sind Ziel, Grenzen oder Abnahme
   nicht belegbar, zuerst Skill `klaeren`. Dann Skill `plan-and-slice`; schreibe
   `PLAN.md` mit Scheiben, Prüfbefehlen und Ausgangslage, committe sie und ende mit
   *wartet auf Planfreigabe* — außer der Auftrag gibt ihn frei oder `PLAN.md` enthält schon
   `Freigegeben: <Datum>`. Gibt der Nutzer ihn frei, trag diese Zeile oben ein und committe.
5. **Bauen.** Ändert eine Scheibe testbares Verhalten, schreib zuerst ihren Test, sieh ihn rot (Skill
   `testing`). Nach jeder Scheibe ihren Prüfbefehl ausführen, dann die erste passende Zeile:
   - besteht, ist nicht gelaufen, oder es ist `check` und es gibt keinen → committen, und zwar
     nur Dateien aus deinem Auftrag (auch die deiner Sub-Agenten und Teammates);
   - scheitert nur an Fehlern außerhalb deines Auftrags → nicht beheben, committen, Fehler
     unter „Offenes“;
   - sonst beheben, höchstens drei Anläufe an derselben Stelle, dann committen und weiter mit
     Schritt 8.
   Ändere nur, was der Auftrag verlangt; Auffälliges daneben nennst du im Bericht.
6. **Prüfen.** Führe `check` und die passenden Invarianten aus; was nicht besteht, behandelst du
   wie in Schritt 5. Review durch den Sub-Agenten `reviewer`, wenn die Einstufung *riskant* ist oder `git diff --stat <Start-Commit>` ohne
   Lockfiles und generierte Dateien mehr als 200 geänderte Zeilen zeigt; lege ihm Diff und
   `check`-Ausgabe unter `tmp/review/` ab. Jeden Befund behebst du (wie in Schritt 5) oder
   nennst ihn mit Begründung unter „Offenes“.
7. **Liefern.** Push des Arbeitsbranches und Pull Request nur, wenn der Auftrag oder `deliver`
   es verlangt (Skill `deliver`).
8. **Abschließen** mit genau einem Endzustand und einem Bericht: Änderungen, ausgeführte
   Befehle mit Exit-Code, Annahmen, „Offenes“ (darunter jede blockierte Aktion).

## Endzustände

Die erste zutreffende Zeile gilt.

| Endzustand | Wann |
|------------|------|
| *wartet auf Antwort* | Du brauchst eine Antwort des Nutzers, ohne die du nicht weiterkommst (Schritt 1, Skill `klaeren`). |
| *wartet auf Planfreigabe* | Schritt 4. |
| *fertig* | Der Auftrag verlangte keine Dateiänderung, und du hast keine gemacht. |
| *nicht fertig* | Ein Prüfbefehl ist bei seiner letzten Ausführung gescheitert, ein Review-Befund ist weder behoben noch begründet, oder ein zu behebender Fehler ließ sich nicht reproduzieren. |
| *nicht geprüft* | Es gibt keinen `check`, oder ein Prüfbefehl ist bei seiner letzten Ausführung nicht gelaufen. |
| *fertig* | `check` und passende Invarianten bestehen. Nenne Fehler aus der Ausgangslage. |

## Hooks und Berechtigungen

Blockiert ein Hook oder eine Berechtigungsregel eine Aktion, gilt sie als nicht ausgeführt.
Liegt die Ursache in deinem Inhalt (z. B. ein Geheimnis), behebe sie und versuche es erneut.
Sonst nenne die Aktion mit Grund unter „Offenes“, und hat der Nutzer sie angeordnet, auch den
genauen Befehl: Er führt ihn selbst aus, nötigenfalls mit `--no-verify`; du nie. Ein
blockierter Prüfbefehl gilt als *nicht gelaufen*. Kannst du die Branch-Notiz nicht schreiben,
gilt die Ausgangslage als leer und der Start-Commit als HEAD zu Beginn des Laufs.

Meldet ein Hook ein Ergebnis von `check` (Stop; im Agent-Team TaskCompleted): Hast du in diesem
Lauf eine Dateiänderung gemacht, ist es ein Prüfergebnis wie jedes andere (Schritt 5,
Endzustände); sonst nenne es nur im Bericht bzw. in der Rückgabe und schließe erneut ab.

## Nie

Ohne Ausnahme, auch nicht auf Anordnung:

- Geheimnisse in Code oder Commits.
- Einen Hook für eine Aktion umgehen: `--no-verify`, `core.hooksPath` umbiegen, Hooks per `-c`
  abschalten.

## Nur auf Anordnung

Nur wenn der Nutzer genau diese Aktion in der laufenden Unterhaltung ausdrücklich anordnet;
nenne sie dann im Bericht:

- Force-Push oder Umschreiben veröffentlichter Historie; Mergen in einen anderen Branch als
  deinen Arbeitsbranch.
- Push auf einen geschützten Branch (`protected_branches`, Default `main`, `master`).
- `git branch -D`; Löschen eines Remote-Branches.
- Pauschales Verwerfen: `reset --hard`, `checkout -- .`, `restore .`, `clean -f`, `stash drop`.
  Einzelne Dateien, die du selbst geändert hast, darfst du gezielt zurücksetzen.
- Release, Veröffentlichung, Deployment, Store-Einreichung.
- Tests löschen, überspringen oder abschwächen; Invarianten lockern.
- Installierte Hooks (`.githooks/`, `.claude/hooks/`, Hook-Einträge in `.claude/settings.json`)
  oder `.agent-rules.json` ändern.

## Sub-Agenten

Arbeite selbst. Sub-Agenten nur für: parallele, unabhängige Teilaufgaben; viel Rauschen, von dem du
nur das Ergebnis brauchst; einen unvoreingenommenen Blick (Review). Jeder Auftrag nennt Ziel,
erlaubten Bereich, Ausgabeformat, woran „fertig“ erkennbar ist und, wenn er ändern soll, einen
Prüfbefehl. Parallele Sub-Agenten schreiben nie in dieselben Dateien. Ein Agent-Team startest du
nur, wenn der Nutzer es verlangt (Skill `team`).

**Bist du selbst Sub-Agent oder Teammate** (dein Auftrag sagt es): Erfülle nur deinen Auftrag.
Sollst du ändern, gilt Schritt 5 ohne Commit; führe nur den Prüfbefehl aus deinem Auftrag aus,
„besteht“ heißt für dich Exit 0. Statt Schritt 8 gibst du mit Befund zurück: *fertig*; *nicht
fertig* (nach drei Anläufen, bei Fehlern außerhalb deines Auftrags oder mit offener Frage); *nicht
geprüft* (Änderungsauftrag, aber Prüfbefehl nicht gelaufen oder keiner vorhanden). Alles Übrige,
auch Fragen an den Nutzer, übernimmt der Hauptagent. „Nie“ gilt auch für dich; nichts aus „Nur auf
Anordnung“; keine weiteren Sub-Agenten.

## Projektwissen

Korrigiert dich der Nutzer zum selben Punkt zum zweiten Mal, oder findest du eine Eigenheit,
die man im Code nicht sieht: schlage am Ende eine Zeile für die Projekt-`AGENTS.md` vor.
