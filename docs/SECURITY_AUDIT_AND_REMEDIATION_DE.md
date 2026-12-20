# JARVIS – Sicherheits- und Qualitätsprüfung

**Prüfstand:** 20.12.2026  
**Arbeitszweig:** `feature/modular-local-ai-runtimes`  
**Pull Request:** [#10 – Android-first Copilot setup and modular local AI runtime foundations](https://github.com/dennisaga91-cyber/Jarvis/pull/10)

## Zweck und Einordnung

Dieses Dokument hält die aus der lesenden Copilot-Bestandsaufnahme abgeleiteten Befunde, die tatsächlich vorgenommenen Korrekturen und die noch offenen Punkte getrennt fest. Ein Eintrag gilt erst nach erfolgreichem CI-Lauf als technisch gebaut; ein grüner CI-Lauf ersetzt keinen Test auf dem Samsung Galaxy S25 oder Lenovo-Tablet.

## Umgesetzte Korrekturen im Branch

| Bereich | Änderung | Status / Einschränkung |
|---|---|---|
| Telegram-Steuerung | Nur private Einzelchats; Absender-ID muss Chat-ID entsprechen; Gruppen, fremde Absender und Bot-Absender werden abgewiesen; Allowlist bleibt verpflichtend. | Implementiert; Regressionstests ergänzt. |
| Runtime-Berechtigungsdialog | SMS- und Kontaktezugriff wurden aus dem gebündelten Basisdialog entfernt. Sie werden bei der jeweiligen Funktion separat angefordert. | Implementiert; sensible Berechtigungsdeklarationen im Manifest bestehen für die Funktionen weiterhin. |
| Android-Backup | `allowBackup=false`; Full-Backup- und Data-Extraction-Regeln schließen private App-Daten aus. | Implementiert. Android-Backup und Geräteübertragung sind dadurch deaktiviert. Ein verschlüsselter Export/Import ist vor einer späteren Datenmigration erforderlich. |
| Sprach-/Aufgabenlogs | Erkannte Sprachtranskripte, Kandidatenlisten und rohe KI-Modellantworten werden nicht mehr in den betreffenden technischen Logs ausgegeben. | Implementiert in den geprüften Pfaden; weitere Log-Aufrufe müssen im Rahmen einer vollständigen Datenschutzprüfung separat durchsucht werden. |
| RAM-Sicherheit | Wenn Android den physischen RAM nicht ermitteln kann, wird das kleinste Profil empfohlen und kein Modell als kompatibel freigegeben. | Implementiert; reale Speicher-/Thermalwerte müssen auf Zielgeräten gemessen werden. |
| Modell-Download | Ein veralteter/ungültiger Range-Fortsetzungszustand (HTTP 416 oder unpassender 206-Range-Start) wird einmal zurückgesetzt und ab Byte 0 neu begonnen. | Implementiert; SHA-256 bleibt die abschließende Integritätsprüfung. |
| Modelltransparenz | Modellkatalog liefert Basis-Modelllizenz und Modellkarten-URL. Die Einstellungen zeigen Lizenz und an, ob der SHA-256-Hash in der aktuellen App-Sitzung bereits geprüft wurde. | Implementiert. Der Status „noch nicht geprüft“ ist keine Hash-Bestätigung; die erste lokale Inferenz führt die Integritätsprüfung aus. |

## Weiterhin offen – nicht als behoben ausgeben

### P2 – Klartext-HTTP global freigegeben

Das Manifest verwendet weiterhin `android:usesCleartextTraffic="true"`. Die App unterstützt optionale lokale Endpunkte wie Ollama und Home Assistant, die häufig per HTTP im lokalen Netz angesprochen werden. Ein pauschales Abschalten würde diese Verbindungen beschädigen. Nächster Schritt ist eine gezielte Endpoint-Prüfung mit expliziter Trennung von Loopback/LAN und externen Hosts; externe Dienste müssen HTTPS verwenden. Bis dahin bleibt die globale Freigabe ein dokumentiertes Risiko.

### P2 – Umfangreiche Manifest-Berechtigungen

Accessibility, Overlay, Mikrofon, SMS/Kontakte, Kamera, Paketabfrage und breiter Speicherzugriff bleiben deklarierte Funktionen. Der Basisdialog fordert SMS und Kontakte nun nicht mehr gesammelt an. Eine Entfernung aus dem Manifest darf erst erfolgen, wenn alle zugehörigen Funktionen auf gezielte Android-APIs bzw. den Storage Access Framework umgestellt oder bewusst entfernt wurden. Für Accessibility, Overlay und Notification Listener muss die App vor Aktivierung Zweck und Umfang verständlich erklären.

### P2 – Kostenfreigabe ohne internes Ausgabenlimit

Die App verlangt eine ausdrückliche Freigabe für kostenpflichtige Anbieter und stellt Providerpreise dar. Diese Freigabe ist jedoch kein monatliches Budget, keine harte Ausgabengrenze und kein verlässlicher Verbrauchszähler. Bis ein Anbieter-Budget technisch durchgesetzt werden kann, darf die App keine automatische Provider-Umschaltung aktivieren und muss kostenpflichtige Aufrufe ohne ausdrückliche Freigabe blockieren. Kontoseitige Limits müssen zusätzlich beim jeweiligen Anbieter eingerichtet werden.

### P2 – Audio- und Streaming-Erwartungen

Android-Spracherkennung und lokale Audioeingabe an das Modell sind unterschiedliche Pfade. Das Vorhandensein einer Audio-Payload-Verarbeitung beweist keine vollständige app-eigene Mikrofonaufnahme und kein Token-Streaming. UI und README müssen die tatsächlich vorhandenen Fähigkeiten pro Provider/Runtime beschreiben. Echte lokale Token-Streaming- und Audio-Capture-Tests sind noch offen.

### P2 – Gerätevalidierung

Die vorhandenen Flutter-Tests verwenden für die native KI-Brücke einen Mock. Sie beweisen nicht, dass die LiteRT-LM-Runtime auf einem Samsung Galaxy S25 oder Lenovo-Tablet lädt. Erforderlich sind native Smoke- und Integrationstests: Modell laden/entladen, Textgenerierung, Abbruch, Speicherfreigabe, CPU/GPU-Fallback, RAM-Spitze, Temperatur und Akkubelastung.

### P2 – Preview-APK statt Produktionsrelease

Der bestehende Workflow erzeugt eine Preview-APK mit separater Application-ID und Debug-Signatur. Das ist kein produktiver Updatepfad. Für Produktion sind eine eigene Paket-ID-Strategie, ein privater Release-Key, sichere Geheimnisverwaltung, Versionierung und Wiederherstellung der Signatur erforderlich.

### P2 – MNN noch nicht integriert

MNN ist weiterhin nicht Teil des JARVIS-Gradle-/Flutter-Builds. Es gibt keine JNI-Brücke, keinen MNN-Modellstore und keine Laufzeitauswahl. Der Runtime-Plan beschreibt eine Zielarchitektur, keine bestehende Funktion. Die Integration beginnt erst nach Stabilisierung der bestehenden LiteRT-LM-Laufzeit und erfolgt mit eigenem Build und Gerätevergleich.

### P3 – Dokumentationspflege

README-Providerliste, Architekturdiagramm, Versionshinweise und Aussagen über Streaming/Always-On müssen gegen den aktiven Providerkatalog und die tatsächlich implementierten Pfade abgeglichen werden. Historische Release Notes dürfen als historische Angaben bleiben, müssen aber klar vom aktuellen Entwicklungsstand getrennt sein.

## Test- und Freigabestatus

- Flutter-Analyse und automatisierte Tests: Ergebnis wird im GitHub-Actions-Lauf des aktuellen PR-Commits geprüft.
- Android-APK-Build: muss im selben Lauf erfolgreich abgeschlossen sein.
- Galaxy-S25-Gerätetest: noch ausstehend.
- Lenovo-Gerätetest: noch ausstehend.
- Produktionsfreigabe: nicht erteilt.

**Wichtig:** Änderungen auf diesem Branch werden erst nach Prüfung und Merge Bestandteil von `master`. Eine Preview-APK ist nicht als produktionsreife JARVIS-Version zu behandeln.
