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

Das eignet sich für Fragen zum Code, Erklärungen und verfügbare Cloud-Funktionen. Der Copilot-Webzugang kann nicht direkt auf Dateien im privaten Termux-Dateisystem zugreifen. Copilot Free hat nur eingeschränkten Agent-Zugriff.

### B. Copilot CLI im S25 – bevorzugter lokaler Zweitprüfer

**Wichtig:** Copilot CLI führt Linux-ARM64-Builds, Android/Termux selbst ist aber kein offiziell aufgeführtes Zielbetriebssystem. Die native Termux-Umgebung verwendet Android/Bionic statt der üblichen glibc-Laufzeit. Für aktuelle Copilot-CLI-Versionen gibt es dokumentierte Probleme mit nativer Termux-Ausführung.

Daher nicht blind im normalen Termux-Shell installieren. Zuerst eine bereits vorhandene Debian- oder Ubuntu-Distribution über `proot-distro` verwenden. Die Linux-ARM64-Version läuft dort nur, wenn die Laufzeitbedingungen erfüllt sind; Android/PRoot bleibt eine nicht offiziell zertifizierte Kombination.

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

#### Schritt 3 – offizielle Linux-ARM64-CLI installieren

Nur wenn die Prüfung aus Schritt 1 erfolgreich war:

```bash
curl -fsSL https://gh.io/copilot-install | bash
copilot --version
```

Das offizielle Installationsskript erkennt Linux und ARM64. Bei einem Fehler nicht auf die native Termux-Installation ausweichen und keine inoffiziellen Binärdateien verwenden.

Anschließend starten:

```bash
copilot
```

In der CLI mit `/login` den angezeigten GitHub-Anmeldeschritten folgen. Keine persönlichen Zugriffstoken in Chatnachrichten, Dateien oder Git-Commits einfügen. OAuth-/Anmeldeinformationen bleiben lokal in der vorgesehenen Anmeldeverwaltung.

#### Schritt 4 – Repository öffnen

Falls noch kein lokaler Checkout existiert:

```bash
mkdir -p "$HOME/projects"
cd "$HOME/projects"
git clone https://github.com/dennisaga91-cyber/Jarvis.git
cd Jarvis
```

Wenn das Repository bereits lokal vorhanden ist, stattdessen in diesen bestehenden Ordner wechseln. Keine zweite Kopie anlegen, ohne den Speicherort des vorhandenen Checkouts zu prüfen.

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
- Copilot Chat, Copilot CLI und Cloud-Agent-Funktionen verbrauchen AI Credits. Ein AI Credit entspricht 0,01 USD.
- Free verwendet die automatische Modellauswahl; eine freie Auswahl aller Modelle wird nicht vorausgesetzt.
- **Zusatznutzungsbudget auf 0 USD belassen.** Vor dem ersten CLI-Einsatz im GitHub-Konto unter den Abrechnungs-/Budgeteinstellungen kontrollieren, dass kein zusätzliches Nutzungsbudget freigegeben ist.
- Wenn das enthaltene Kontingent erschöpft ist: Nutzung pausieren und auf den nächsten Monatszyklus warten. Kein Upgrade und keine Zusatznutzung aktivieren.
- Keine bezahlten Modelle, Credits oder Abos freischalten. Keine kostenpflichtigen API-Aufrufe auslösen.

GitHub weist darauf hin, dass AI Credits nach Verbrauch zusätzlich gekauft werden können. Ein Budget von 0 USD ist deshalb Teil unseres Kostenschutzes und darf nicht eigenständig erhöht werden.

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
- [Copilot CLI installieren](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/install-copilot-cli)
- [Copilot CLI – Schnellstart](https://docs.github.com/en/copilot/get-started/cli-quickstart)
- [Abrechnung und GitHub AI Credits](https://docs.github.com/en/copilot/concepts/billing-and-usage/individuals/billing)
- [Copilot CLI Releases – Linux ARM64](https://github.com/github/copilot-cli/releases)
- [Dokumentierter Termux-/glibc-Konflikt](https://github.com/github/copilot-cli/issues/3333)
