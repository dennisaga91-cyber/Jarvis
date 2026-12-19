# Jarvis – technische Sicherheitsprüfung und Status

**Stand:** 19.12.2026  
**Repository:** `dennisaga91-cyber/Jarvis` (Fork von `AbuZar-Ansarii/Jarvis`)  
**App:** J.A.R.V.I.S. / PrivateAgent  
**Arbeitsstand:** PR #6 – Sicherheitsmaßnahmen und CI-Korrekturen; noch nicht als finale S25-Geräteabnahme bestätigt.

## 1. Bereits im aktuellen Sicherheitszweig umgesetzt

### Android Keystore für Zugangsdaten

Dateien: `MainActivity.kt`, `settings_service.dart`, `AndroidManifest.xml`

- API-Key, Telegram-Bot-Token und Home-Assistant-Token werden über einen nativen Android-MethodChannel mit AES-GCM verschlüsselt.
- Der AES-Schlüssel wird im Android Keystore erzeugt und ist nicht exportierbar.
- Bereits gespeicherte Klartextwerte werden beim App-Start in den verschlüsselten Speicher migriert und nach erfolgreicher Übernahme aus den alten SharedPreferences entfernt.
- Schlägt die Migration fehl, lädt Jarvis den betroffenen Klartextwert nicht als aktiven Zugangsschlüssel. In den Einstellungen erscheint eine Warnung.
- Die verschlüsselten Zugangsdaten werden von Android-Cloud-Backup und Geräteübertragung ausgeschlossen.

Die Lösung ist erst nach einem erfolgreichen Android-Build und einem Starttest auf dem Samsung S25 endgültig bestätigt. Bei einer fehlgeschlagenen Migration müssen Zugangsdaten gegebenenfalls erneut eingegeben werden.

### Telegram-Zugriff und Bildschirmdaten

Dateien: `telegram_service.dart`, `settings_service.dart`, `settings_screen.dart`, `main.dart`

- Die automatische Erstkopplung des ersten beliebigen Telegram-Chats wurde entfernt.
- Nur Chat-IDs, die der Besitzer ausdrücklich in Jarvis einträgt, dürfen Befehle senden.
- Der Telegram-Dienst startet nicht ohne Bot-Token und mindestens eine freigegebene Chat-ID.
- Ein manueller `/screenshot`-Befehl verlangt eine Bestätigung direkt auf dem Gerät.
- Automatische Screenshots nach Fernsteuerungsaufgaben sind standardmäßig ausgeschaltet und müssen separat in den Einstellungen aktiviert werden.
- Wird die Telegram-Freigabeliste geleert, wird der Fernzugriff gestoppt.

### Bestätigung sensibler Aktionen

Dateien: `security_alert_service.dart`, `task_executor.dart`, `jarvis_service.dart`

- Voice-, Telegram- und Overlay-Aufgaben laufen durch eine gemeinsame Bestätigungsschranke.
- Nachrichtenversand, Anrufe, Veröffentlichungen, Löschungen, Käufe und erkannte sensible Bildschirmaktionen erfordern eine sichtbare Bestätigung.
- Ist Jarvis nicht im Vordergrund und kann den Dialog nicht anzeigen, wird die sensible Aktion abgebrochen.
- Die Einstellung zur Bestätigung sensibler Aktionen kann nicht mehr deaktiviert werden.

### Sentry-Modus

Dateien: `sentry_service.dart`, `jarvis_settings_screen.dart`, `MainActivity.kt`

- Vor dem Aktivieren erscheint ein zusätzlicher Dialog, der die Bewegungsüberwachung, mögliche Frontkameraaufnahme und optionale Telegram-Übertragung erklärt.
- Die Funktion bleibt eine bewusst einzuschaltende Überwachungsfunktion. Der Sensor-Listener ist weiterhin an den Activity-Lifecycle gebunden; ein zuverlässiger dauerhafter Hintergrundbetrieb ist nicht nachgewiesen.

### WLAN-Netzwerkprüfung

Dateien: `network_audit_service.dart`, `network_audit_dialog.dart`

- Bei einem fehlgeschlagenen Scan werden keine Beispieldaten, erfundenen MAC-Adressen oder fingierten Sicherheitswerte mehr angezeigt.
- Ein Fehler wird mit `isSuccessful = false`, leerer Geräteliste, Score `-1` und einer Fehlermeldung ausgewiesen.
- Die Zeitangabe heißt jetzt Scan-Dauer und wird nicht mehr als Ping-Latenz ausgegeben.
- Der angezeigte Wert ist ausdrücklich nur ein vorläufiger Port-Exposure-Indikator.

## 2. Weiterhin offene Punkte

### Netzwerkscan ist bewusst begrenzt

Der Scanner prüft ausgewählte Ziele (Gateway, eigenes Gerät, ARP-Einträge und einige häufige LAN-Adressen) und eine kleine Portliste. Er inventarisiert nicht sämtliche Geräte eines /24-Netzes und ist kein vollständiger Sicherheitstest.

### Android-Berechtigungen

Das Manifest enthält weiterhin weitreichende Berechtigungen, unter anderem Accessibility, Mikrofon, Kamera, SMS/Kontakte, Overlay, Dateizugriff und App-Abfrage. Diese Rechte müssen auf dem Gerät einzeln geprüft werden. Accessibility kann Bildschirminhalte anderer Apps lesen und Bedienhandlungen ausführen.

### Klartext-HTTP

`android:usesCleartextTraffic="true"` ist weiterhin gesetzt, damit lokale HTTP-Endpunkte wie Ollama oder Home Assistant funktionieren. Das ist breiter als nötig und sollte später auf ausdrücklich benötigte lokale Ziele eingegrenzt werden.

### Local-First ist nicht die Voreinstellung

Der konfigurierte Standardanbieter ist DeepSeek; Neural Voice ist standardmäßig aktiviert. Der lokale Betriebsmodus muss bewusst gewählt und mit einem erreichbaren lokalen Modell sowie Offline-Sprachausgabe eingerichtet werden. Ohne API-Key ist der Cloud-Anbieter nicht nutzbar.

### Release-Signatur

Der Release-Workflow signiert derzeit mit der Debug-Signatur. Das ist für einen ersten Installationstest geeignet, aber kein stabiler Produktions-Updatepfad. Vor der dauerhaften Nutzung muss ein eigener Release-Keystore eingerichtet und sicher als GitHub Actions Secret hinterlegt werden.

### Repository-Sichtbarkeit

Das Repository war bei der Prüfung öffentlich. Vor dem Hinterlegen eines API-Keys, Telegram-Tokens, Home-Assistant-Tokens oder Release-Keystores muss der Besitzer das Repository auf **Private** umstellen. In diesem PR sind keine Zugangsdaten oder privaten Signaturschlüssel enthalten.

## 3. Noch notwendige Geräteabnahme auf dem Samsung S25

Nach einem erfolgreichen CI-Build sind mindestens folgende Punkte auf dem echten Gerät zu prüfen:

1. Erststart, Upgrade und automatische Migration der bisherigen Zugangsdaten.
2. App-Neustart und erneutes Lesen/Speichern des API-Keys, Telegram-Tokens und Home-Assistant-Tokens.
3. Telegram: fremde Chat-ID wird ignoriert; nur explizit freigegebene Chat-ID kann steuern.
4. Riskante Aktionen: Dialog erscheint; Abbrechen verhindert die Aktion; bei Hintergrundbetrieb wird nicht ohne Zustimmung ausgeführt.
5. Kamera/Sentry: Android-Kameraberechtigung, System-Datenschutzanzeige, Fotoaufnahme, Telegram-Ziel und Lifecycle prüfen.
6. Netzwerkscan: eigenes WLAN prüfen und Fehlerfälle kontrollieren.
7. Display aus, Doze, Energiesparmodus, Mikrofon, Sprachausgabe, Accessibility und Overlay real testen.

## 4. CI- und APK-Status

Der frühere CI-Lauf hat eine Release-APK erstellt und hochgeladen, aber wegen Analyzer-Warnungen die Qualitätsschranke nicht bestanden. PR #6 enthält die Analyzer-Korrektur, Tests für den Keystore-MethodChannel und die Sicherheitsänderungen. Eine APK aus einem älteren Lauf ist nicht als sicherheitsgehärtete Version zu behandeln.

**Wichtig:** Ein erfolgreicher CI-Build beweist die Kompilierbarkeit. Er ersetzt weder die Geräteabnahme noch die Prüfung der Android-Berechtigungen und der Hintergrundfunktionen.
