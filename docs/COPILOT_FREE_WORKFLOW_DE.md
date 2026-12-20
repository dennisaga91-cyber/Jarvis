# Copilot Free im JARVIS-Projekt – Android-first-Arbeitsablauf

**Stand: 20.12.2026**

**Verbindliche Geräteannahme:** Für die Entwicklung steht aktuell kein Windows-PC oder anderer Desktop-PC zur Verfügung. Das Hauptgerät ist das Samsung Galaxy S25. Das Lenovo IdeaTab 11 ist ein ergänzendes Android-Gerät; dort ist derzeit keine Linux-Distribution eingerichtet.

## 1. Geräte- und Aufgabenverteilung

| Gerät / Dienst | Aufgabe |
|---|---|
| Samsung Galaxy S25 | Hauptarbeitsgerät, Termux, vorhandene Debian-/Ubuntu-Umgebung, lokale Prüfungen und Geräte-Tests |
| GitHub im mobilen Browser | Repository, Dateien, Branches, Pull Requests, Actions und Copilot-Weboberfläche |
| GitHub Actions | Reproduzierbare Flutter-Analyse, Tests und Android-APK-Builds in der Cloud |
| Lenovo IdeaTab 11 | Lesen, Dokumentation, GitHub-Weboberfläche und spätere Tests auf dem Tablet |
| Linux auf dem Lenovo | Noch nicht voraussetzen oder vorsorglich installieren; nur bei einer konkreten Aufgabe nachholen |

Der Desktop-Modus im Android-Browser kann die GitHub-Weboberfläche komfortabler darstellen. Er macht Android aber nicht zu einem Windows-PC und stellt keine lokale Build-Umgebung bereit.

## 2. Zwei mögliche Copilot-Zugänge

### A. Copilot im Browser – ohne lokale Installation

Auf dem S25 (oder später dem Lenovo) im Browser `https://github.com/copilot` öffnen und mit dem GitHub-Konto anmelden. Im Browsermenü kann bei Bedarf „Desktopwebsite“ aktiviert werden.

Mit Copilot Free erhältst du dort Chat für Fragen zum Repository und Erklärungen. **Wichtig: Seit dem 28. Oktober 2026 ist der neue „Copilot in the cloud“-Agent laut GitHub nicht mehr im Free-Plan enthalten.** Der Browser-Chat kann außerdem nicht auf Dateien im privaten Termux-Dateisystem zugreifen. Für einen lokalen Agenten am JARVIS-Checkout ist deshalb die CLI der relevante Weg.

### B. Copilot CLI im S25 – bevorzugter lokaler Zweitprüfer

**Wichtig:** GitHub führt Copilot CLI als für alle Copilot-Pläne verfügbar und nennt Linux als unterstütztes Betriebssystem. Die offiziellen Voraussetzungen nennen unter Linux die OpenSSL-Laufzeitbibliotheken. Android/Termux selbst ist aber kein offiziell aufgeführtes Zielbetriebssystem. Native Termux-Ausführung ist bei aktuellen CLI-Versionen wegen Bionic/glibc-Abhängigkeiten dokumentiert problematisch.

Wir verwenden deshalb nicht die native Termux-Shell, sondern prüfen zuerst die vorhandene Debian-/Ubuntu-Distribution unter `proot-distro`. Eine glibc-basierte Proot-Umgebung kann den Linux-Laufzeitteil bereitstellen, bleibt auf Android aber eine nicht offiziell zertifizierte Kombination. Das Installationsskript in `tool/install_copilot_linux.sh` prüft Debian/Ubuntu, ARM64, glibc und OpenSSL und bricht bei unpassenden Voraussetzungen ab.

#### Schritt 1 – vorhandene Linux-Distribution auf dem S25 prüfen

Im normalen Termux-Terminal:

```bash
proot-distro list
```

Danach genau eine bereits installierte Distribution öffnen, zum Beispiel:

```bash
proot-distro login debian
```

oder, falls stattdessen Ubuntu verwendet werden soll:

```bash
proot-distro login ubuntu
```

Nicht beide Umgebungen parallel installieren oder neu aufsetzen. In der geöffneten Linux-Shell prüfen:

```bash
cat /etc/os-release
uname -m
getconf GNU_LIBC_VERSION
openssl version
command -v curl git tar
```

Erwartet werden eine ARM64-Architektur (`aarch64`), eine glibc-Laufzeit und OpenSSL 3. Wenn die Ausgaben davon abweichen oder ein Befehl fehlschlägt, vor einer Installation anhalten und die Ausgaben prüfen.

#### Schritt 2 – fehlende Standardwerkzeuge nur bei Bedarf ergänzen

Nur innerhalb der Debian-/Ubuntu-Shell:

```bash
apt update
apt install -y ca-certificates curl git tar openssl
```

Das installiert keine Windows-Werkzeuge und verändert nicht die Android-Systempartition. Keine Java-/Android-SDK-Installation für Copilot vornehmen; Copilot CLI benötigt das nicht.

#### Schritt 3 – Voraussetzungen prüfen und offizielle CLI installieren

Wechsle im Debian-/Ubuntu-Terminal in den lokalen JARVIS-Checkout. Falls du noch keinen lokalen Checkout hast, verwende zuerst Schritt 4 und kehre anschließend hierher zurück.

Starte dann:

```bash
bash tool/install_copilot_linux.sh
```

Das Skript prüft Debian/Ubuntu, ARM64, glibc und OpenSSL. Es lädt ausschließlich das offizielle GitHub-Installationsskript und installiert Copilot in `$HOME/.local`. Es führt keine Anmeldung aus und verändert weder JARVIS-Dateien noch die Android-Systempartition.

Wenn die Prüfung fehlschlägt, nicht mit einer erzwungenen Installation fortfahren. Keine nativen Termux-Binärdateien oder inoffiziellen Downloads verwenden.

#### Schritt 4 – lokalen JARVIS-Checkout öffnen

Falls noch kein lokaler Checkout existiert:

```bash
mkdir -p "$HOME/projects"
cd "$HOME/projects"
git clone --branch feature/modular-local-ai-runtimes https://github.com/dennisaga91-cyber/Jarvis.git
cd Jarvis
```

Wenn das Repository bereits lokal vorhanden ist, stattdessen in diesen bestehenden Ordner wechseln und den Branch `feature/modular-local-ai-runtimes` auschecken. Keine zweite Kopie anlegen, ohne den Speicherort des vorhandenen Checkouts zu prüfen.

#### Schritt 5 – Copilot starten und anmelden

```bash
copilot --version
copilot --deny-tool='write' --deny-tool='shell(git commit)' --deny-tool='shell(git push)'
```

Diese Startparameter sperren den Datei-Schreibzugriff über das Copilot-Write-Werkzeug sowie Git-Commits und Pushes. Shell-Befehle, die Copilot anfordert, bleiben einzeln freigabepflichtig: zunächst ausschließlich klar lesende Befehle wie `git status`, `git diff`, `git show` oder gezielte Dateilesezugriffe freigeben. Änderungen, Löschungen, Downloads, Netzwerkaktionen und unbekannte Befehle ablehnen. Niemals `--allow-all-tools`, `--yolo` oder pauschale Berechtigungen aktivieren.

In der CLI `/login` eingeben und den offiziellen GitHub-Anmeldeschritten folgen. Keine persönlichen Zugriffstoken in Chatnachrichten, Dateien oder Git-Commits einfügen. OAuth-/Anmeldeinformationen bleiben lokal in der vorgesehenen Anmeldeverwaltung.

## 3. Erster Copilot-Auftrag: ausschließlich lesen

Zunächst nur eine unabhängige Prüfung starten. Copilot darf keine Dateien ändern, keine Commits erstellen und keine kostenpflichtigen Aktionen ausführen. Bei Berechtigungsabfragen Schreibzugriffe und nicht erforderliche Werkzeuge ablehnen; niemals pauschal alle Werkzeuge freigeben.

Diesen Auftrag verwenden:

```text
Lies AGENTS.md vollständig und beachte alle Projektregeln.
Prüfe ausschließlich lesend den aktuellen Git-Status, den Diff und die betroffenen Call-Sites.
Ändere keine Dateien, erstelle keine Branches oder Commits und führe keine Netzwerk- oder kostenpflichtigen Aktionen aus.
Suche nach konkreten Problemen bei Android-RAM-Profilen, Modellwechseln, lokaler Bild-/Audioverarbeitung, API-Kostenfreigabe, Android-Berechtigungen, Datensicherheit und Tests.
Nenne jeden bestätigten Befund mit Datei, Zeile, Auswirkung und kleinstmöglichem Lösungsvorschlag.
Trenne bestätigte Fehler von Vermutungen. Wenn du keinen relevanten Fehler findest, sage das ausdrücklich.
```

Copilot dient zunächst als gelegentlicher Zweitprüfer. Der Bericht wird anschließend hier geprüft. Änderungen werden nur für klar abgegrenzte Aufgaben in einem eigenen Feature-Branch umgesetzt.

## 4. Kosten- und Kontoschutz

- Copilot Free: 0 USD monatliche Grundgebühr.
- Enthalten sind 2.000 Codevervollständigungen pro Monat.
- Copilot Free hat zusätzlich ein monatliches AI-Credit-Kontingent. GitHub nennt in der allgemeinen Tarifübersicht dafür keine feste numerische Free-Menge; im Konto angezeigte Werte sind maßgeblich.
- Copilot Chat und Copilot CLI verbrauchen AI Credits. Ein AI Credit entspricht 0,01 USD. Der neue Copilot-Cloud-Agent ist seit dem 28.10.2026 nicht im Free-Plan enthalten.
- Free verwendet die automatische Modellauswahl; eine freie Auswahl aller Modelle wird nicht vorausgesetzt.
- **Zusatznutzungsbudget auf 0 USD begrenzen.** Vor dem ersten CLI-Einsatz unter [GitHub Billing → Budgets and alerts](https://github.com/settings/billing) ein AI-Credits-Budget von 0 USD mit harter Nutzungsgrenze einrichten. GitHub dokumentiert, dass Benutzerbudgets automatisch hart stoppen.
- Wenn das enthaltene Kontingent erschöpft ist: Nutzung pausieren und auf den nächsten Monatszyklus warten. Kein Upgrade und keine Zusatznutzung aktivieren.
- Keine bezahlten Modelle, Credits oder Abos freischalten. Keine kostenpflichtigen API-Aufrufe auslösen.

GitHub weist darauf hin, dass AI Credits nach Verbrauch zusätzlich gekauft werden können. Ein Benutzerbudget von 0 USD verhindert zusätzliche AI-Credit-Ausgaben; im Konto muss die Einstellung tatsächlich angelegt sein. Ich kann die persönliche Billing-Einstellung nicht aus dem Repository heraus ändern oder ihren Zustand einsehen.

## 5. PC-freier Entwicklungsablauf

1. Aufgabe und betroffene Dateien hier festlegen.
2. Änderungen in einem eigenen Branch des GitHub-Repositories vorbereiten.
3. Bei größeren oder sicherheitskritischen Änderungen Copilot lokal auf dem S25 unabhängig und lesend prüfen lassen.
4. Befunde gegen den tatsächlichen Code prüfen; nur bestätigte Probleme beheben.
5. Pull Request öffnen und GitHub Actions ausführen lassen.
6. Analyse, Tests und APK-Build anhand der CI-Ergebnisse kontrollieren.
7. APK-Artefakt auf dem S25 herunterladen und dort installieren/testen. Ein erfolgreicher CI-Lauf ersetzt keinen Gerätetest.

Der vorhandene Workflow `.github/workflows/android-apk.yml` übernimmt Analyse, Tests und den reproduzierbaren APK-Build in GitHub Actions. Dafür ist kein lokaler Windows-PC erforderlich.

## 6. Lenovo erst bei konkretem Bedarf vorbereiten

Das Lenovo kann zunächst über den Browser und GitHub genutzt werden. Debian/Ubuntu unter Termux wird dort erst eingerichtet, wenn eine Aufgabe nachweislich eine lokale Linux-Shell auf dem Tablet benötigt. Vorher ist keine Linux-Installation erforderlich.

Bei späterer Einrichtung zuerst Modell, Android-Version, freien Speicher und tatsächlich verfügbaren RAM prüfen. Keine großen SDKs oder KI-Modelle allein für Copilot installieren.

## 7. Offizielle Quellen

- [Copilot-Pläne und Funktionsumfang](https://docs.github.com/en/copilot/get-started/plans)
- [Änderung von Copilot in the cloud am 28.10.2026](https://docs.github.com/en/copilot/get-started/whats-changing-with-copilot-in-the-cloud)
- [Copilot CLI installieren](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/install-copilot-cli)
- [AI-Credit-Budgets einrichten](https://docs.github.com/en/billing/how-tos/set-up-budgets)
- [Copilot CLI – Schnellstart](https://docs.github.com/en/copilot/get-started/cli-quickstart)
- [Abrechnung und GitHub AI Credits](https://docs.github.com/en/copilot/concepts/billing-and-usage/individuals/billing)
- [Copilot CLI Releases – Linux ARM64](https://github.com/github/copilot-cli/releases)
- [Dokumentierter Termux-/glibc-Konflikt](https://github.com/github/copilot-cli/issues/3333)
