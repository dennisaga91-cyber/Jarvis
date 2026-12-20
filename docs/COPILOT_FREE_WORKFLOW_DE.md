# Copilot Free im JARVIS-Projekt verwenden

**Empfohlener Einsatz:** Copilot CLI lokal auf dem Windows-PC als gelegentlicher Zweitprüfer. Kein automatischer Copilot-Lauf bei jedem Commit und keine direkte MCP-Brücke zwischen diesem Chat und Copilot.

## Warum diese Variante?

Copilot CLI ist mit allen Copilot-Tarifen verfügbar und kann lokal im Projektordner arbeiten. Es unterstützt interaktive Sitzungen und einen programmatischen Modus. Für JARVIS genügt zunächst eine manuelle, lesende Zweitprüfung. Dadurch entstehen keine zusätzlichen Branches oder Abstimmungsschleifen, solange kein konkreter Befund vorliegt.

## Free-Kontingent und Kosten

- Copilot Free kostet 0 USD pro Monat.
- Enthalten sind bis zu 2.000 Codevervollständigungen pro Monat.
- Chat und CLI verbrauchen zusätzlich das monatliche GitHub-AI-Credit-Kontingent. GitHub veröffentlicht auf der Tarifübersicht keine feste Free-Credit-Anzahl.
- Ein GitHub AI Credit entspricht 0,01 USD bei nutzungsbasierter Abrechnung. Die Kosten einer Interaktion hängen vom Modell und der Zahl der verarbeiteten Tokens ab.
- **Keine Zusatzkosten zulassen:** In den GitHub-Billing-/Budgets-Einstellungen das zusätzliche Copilot-Nutzungsbudget auf 0 USD belassen. Wenn das enthaltene Free-Kontingent erschöpft ist, auf den nächsten Monatszyklus warten, statt Zusatznutzung zu aktivieren.
- Keine Modellwahl erzwingen: Free verwendet automatische Modellauswahl.
- Vor der ersten Nutzung die tatsächlich angezeigte Free-Verfügbarkeit im eigenen GitHub-Konto prüfen.

Offizielle Tarif- und Abrechnungsinformationen:
- https://docs.github.com/en/copilot/get-started/plans
- https://docs.github.com/en/copilot/concepts/billing-and-usage/individuals/billing

## Installation auf Windows

In PowerShell:

```powershell
winget install GitHub.Copilot
```

Danach ein neues PowerShell-Fenster öffnen und prüfen:

```powershell
copilot --version
```

Im lokalen JARVIS-Projektordner starten:

```powershell
cd <PFAD-ZUM-JARVIS-REPOSITORY>
copilot
```

In der Copilot-Sitzung anmelden:

```text
/login
```

GitHub.com wählen und den angezeigten OAuth-Schritten folgen. Copilot CLI speichert die Anmeldung unter Windows normalerweise im Windows Credential Manager.

Offizielle Anleitungen:
- Installation: https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/install-copilot-cli
- Anmeldung: https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/authenticate-copilot-cli

## Erster Einsatz: nur lesen und prüfen

Im JARVIS-Repository ist eine `AGENTS.md` hinterlegt. Copilot CLI liest diese Agent-Anweisungen automatisch aus dem Repository-Kontext.

Diesen Prompt in Copilot einfügen:

```text
Lies zuerst AGENTS.md vollständig. Prüfe danach ausschließlich lesend den aktuellen Git-Diff und die betroffenen Call-Sites im JARVIS-Projekt.
Ändere keine Dateien, erstelle keine Commits und führe keine Netzwerk- oder kostenpflichtigen Aktionen aus.
Suche nur nach konkreten Problemen bei Android-RAM-Profilen, Modellwechseln, lokaler Bild-/Audioverarbeitung, API-Kostenfreigabe, Android-Berechtigungen und Tests.
Nenne jeden bestätigten Befund mit Datei, Zeile, Auswirkung und einem minimalen Lösungsvorschlag.
Trenne bestätigte Fehler von Vermutungen. Wenn du keinen relevanten Fehler findest, sage das ausdrücklich.
```

## Gemeinsamer Arbeitsablauf

1. ChatGPT legt eine klar abgegrenzte Aufgabe fest und benennt die betroffenen Dateien.
2. Copilot prüft genau diesen Bereich lokal und zunächst nur lesend.
3. Der Copilot-Bericht wird hier zurückgegeben oder als Textdatei bereitgestellt.
4. ChatGPT prüft die Befunde gegen den tatsächlichen Code und die Tests.
5. Nur bestätigte, nützliche Änderungen werden in einem Feature-Branch umgesetzt.
6. CI bleibt die technische Qualitätskontrolle. Erst danach wird eine Preview gebaut.

Copilot soll nicht bei jedem Arbeitsschritt parallel mitlaufen. Sinnvoll ist er vor allem bei sicherheitskritischen Änderungen, größeren Refactorings und vor einer PR-Freigabe.

## Warum vorerst keine MCP-Brücke?

Eine direkte Verbindung dieses ChatGPT-Chats zu einem lokalen Copilot-Prozess würde einen zusätzlichen lokalen Dienst, Authentifizierung, Rechteverwaltung und eine sichere Erreichbarkeit zwischen den Systemen benötigen. Das bringt momentan mehr Betriebs- und Fehleraufwand als zusätzlichen Nutzen.

Copilot CLI kann seinerseits MCP-Server verwenden; der GitHub MCP Server ist dort bereits eingebaut. Das ist aber nicht dasselbe wie ChatGPT kann Copilot direkt aufrufen. Eine solche Brücke wird erst neu bewertet, wenn der manuelle Zweitprüfer in mehreren konkreten JARVIS-Aufgaben nachweisbar Zeit spart.

Offizielle MCP-Dokumentation:
- https://docs.github.com/en/copilot/concepts/customizations/mcp
- https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-mcp-servers
