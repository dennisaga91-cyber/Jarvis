# JARVIS – technische Sicherheitsprüfung und Status

**Stand:** 20.12.2026  
**Repository:** `dennisaga91-cyber/Jarvis` (Fork von `AbuZar-Ansarii/Jarvis`)  
**App:** J.A.R.V.I.S. / PrivateAgent  
**Arbeitsstand:** Sicherheitsmaßnahmen, lokale KI mit automatischer RAM-Profilwahl, Mediengenerator-Verknüpfungen, Anbieter-Kostenkontrolle und Android-CI. Die Geräteabnahme auf dem Samsung S25 und Lenovo-Tablet steht noch aus.

## 1. Im aktuellen Arbeitszweig umgesetzt

### Android Keystore für Zugangsdaten

Dateien: `MainActivity.kt`, `settings_service.dart`, `AndroidManifest.xml`

- API-Key, Telegram-Bot-Token und Home-Assistant-Token werden über einen nativen Android-MethodChannel mit AES-GCM verschlüsselt.
- Der AES-Schlüssel wird im Android Keystore erzeugt und ist nicht exportierbar.
- Bereits gespeicherte Klartextwerte werden beim App-Start in den verschlüsselten Speicher migriert und nach erfolgreicher Übernahme aus den alten SharedPreferences entfernt.
- Schlägt die Migration fehl, lädt JARVIS den betroffenen Klartextwert nicht als aktiven Zugangsschlüssel. In den Einstellungen erscheint eine Warnung.
- Die verschlüsselten Zugangsdaten werden von Android-Cloud-Backup und Geräteübertragung ausgeschlossen.
- KI-API-Schlüssel werden getrennt je Anbieter gespeichert. Der Wechsel zwischen OpenAI, DeepSeek, Gemini oder anderen Anbietern überschreibt nicht den jeweils anderen Schlüssel.
- Ein alter einzelner API-Schlüssel wird dem zuvor eingestellten Anbieter zugeordnet. Er wird nicht automatisch für andere Anbieter wiederverwendet.

Die Lösung ist erst nach einem erfolgreichen Android-Build und einem Starttest auf dem Samsung S25 endgültig bestätigt. Bei einer fehlgeschlagenen Migration müssen Zugangsdaten gegebenenfalls erneut eingegeben werden.

### KI-Auswahl, Preise und Ausgabenschutz

Dateien: `settings_service.dart`, `settings_screen.dart`, `ai_service.dart`

- Der integrierte lokale Anbieter ist standardmäßig ausgewählt. Die konkrete Modellvariante wird anhand des vom Android-System gemeldeten physischen RAMs empfohlen: SmolLM2 360M für 4–6 GB, Gemma 4 E2B für 6–9 GB, Gemma 4 E4B ab 9 GB. Wenn Android den RAM nicht melden kann, wird vorsichtshalber das kompakte SmolLM2-Profil empfohlen. Modell-Downloads beginnen erst nach ausdrücklichem Start in den Einstellungen.
- Zusätzlich gibt es getrennte Cloud-Presets für kostenlose Tarife (Groq Free, OpenRouter Free und Gemini Free) und nutzungsabhängige bezahlte APIs (DeepSeek, OpenAI, Gemini Paid und Groq Developer).
- Die Einstellungen zeigen Abo- bzw. API-Abrechnungsmodell, Usage-Preise, Kontingente, Datenschutzhinweise, offizielle Preis-/Limitseiten und den Prüfstand der Preisinformationen.
- Ein ChatGPT-, Gemini- oder anderes Verbraucher-Abo wird nicht mit der jeweiligen API-Abrechnung gleichgesetzt.
- Kostenpflichtige API-Anfragen sind standardmäßig gesperrt. Die Freigabe erfolgt einzeln und anbieterbezogen nach Anzeige von Abo- und Usage-Informationen. Ein Anbieterwechsel entzieht diese Freigabe.
- Bei Groq Free und Gemini Free muss zusätzlich bestätigt werden, dass das externe Konto/Projekt im Gratis-Tarif bleibt. JARVIS kann eine spätere Tarifänderung direkt auf der Website des Anbieters nicht erkennen.
- Preisegebundene Anbieter-Presets halten Modell-ID und API-Endpunkt fest, damit die angezeigten Preise nicht durch eine abweichende Modell-ID verfälscht werden.
- Ein eigener Endpunkt mit unbekanntem Preis bleibt gesperrt, bis verifizierte Kosteninformationen hinterlegt sind.
- Keine automatische Aufladung und kein stiller Wechsel in einen kostenpflichtigen Tarif.

**Preisprüfung:** 20.12.2026. Anbieter können Preise und Kontingente jederzeit ändern. Vor einer kostenpflichtigen Nutzung ist daher immer die verlinkte offizielle Preisseite zu prüfen.

### Lokale KI und multimodale Eingabe

Dateien: `OnDeviceAiManager.kt`, `ai_service.dart`, `vision_perception_service.dart`, `settings_screen.dart`, `settings_service.dart`, `android/app/build.gradle.kts`

- Die App verwendet Googles LiteRT-LM Android Runtime (`litertlm-android:0.21.0`). Das Sprachmodell wird separat heruntergeladen und im app-eigenen privaten Speicher abgelegt; es liegt nicht im APK.
- **Gemma 4 E4B** ist das Standardprofil auf Geräten ab 9 GB RAM. Der offizielle LiteRT-LM-Export ist ungefähr 3,66 GB groß. Vor dem Download werden mindestens 4,5 GB freier Speicher verlangt.
- **Gemma 4 E2B** bleibt als ausgewogenes multimodales Profil verfügbar (ungefähr 2,48 GB Download; mindestens 3,25 GB freier Speicher). **SmolLM2 360M** ist als RAM-sparendes Textmodell für Geräte mit 4–6 GB RAM ergänzt (ungefähr 374 MB Download; mindestens 700 MB freier Speicher). Jedes Modell hat eine eigene Datei und SHA-256-Prüfung; ein Modellwechsel überschreibt keinen bereits heruntergeladenen Modellstand.
- Der Modell-Download ist fortsetzbar. Vor Aktivierung wird die vollständige Datei anhand einer fest hinterlegten SHA-256-Prüfsumme verifiziert.
- Textanfragen laufen nach dem Download ohne API-Key, ohne Ollama-App und ohne lokalen Server direkt auf dem Telefon. Der integrierte On-device-Anbieter ist die Standardauswahl; optionale Cloud-Anbieter müssen aktiv ausgewählt werden. Kostenpflichtige API-Aufrufe bleiben bis zur gesonderten Freigabe gesperrt.
- Der vorhandene „Jarvis Eye“-Kamerapfad kann Bildbytes an den lokalen Gemma-4-Pfad übergeben. Im On-device-Modus wird dafür keine Cloud-API aufgerufen.
- Gemma 4 E2B/E4B aktiviert Text-, Vision- und Audio-Backends. GPU wird für Text/Vision versucht; bei einem Initialisierungsfehler wird auf CPU für Text, Vision und Audio zurückgefallen. SmolLM2 verwendet CPU mit zwei Threads und initialisiert keine Vision-/Audio-Backends.
- Eine lokale Audio-Clip-Schnittstelle nimmt Audio-Bytes entgegen. **Eine eigene Mikrofon-Aufnahmefunktion mit sichtbarer Aufnahme-Steuerung ist noch nicht angebunden.** Die bestehende Android-Spracherkennung bleibt davon getrennt und ist noch nicht als vollständig offline auf dem Samsung S25 abgenommen.
- Fehler bei der Bildanalyse werden nicht mehr als erfolgreiche Analyse ausgegeben, sondern als Fehler an den aufrufenden Dienst weitergereicht.
- Live-Web-Werkzeuge benötigen weiterhin Internet. Auch die erstmaligen Modell-Downloads benötigen Internet; nach erfolgreichem Download bleibt die lokale Inferenz offline nutzbar.
- Die E4B-Modelldatei und deren SHA-256 wurden mit dem offiziellen Hugging-Face-Modellartefakt abgeglichen. Der tatsächliche Speicherverbrauch, die Geschwindigkeit, Temperatur und Akkubelastung müssen noch auf dem Samsung S25 gemessen werden.

Die Code- und Downloadpfade sind integriert. Die tatsächliche Text-/Bild-/Audio-Inferenz auf dem Samsung S25 ist noch nicht durch eine Geräteabnahme bestätigt.

### Telegram-Zugriff und Bildschirmdaten

Dateien: `telegram_service.dart`, `settings_service.dart`, `settings_screen.dart`, `main.dart`

- Die automatische Erstkopplung des ersten beliebigen Telegram-Chats wurde entfernt.
- Nur Chat-IDs, die der Besitzer ausdrücklich in JARVIS einträgt, dürfen Befehle senden.
- Der Telegram-Dienst startet nicht ohne Bot-Token und mindestens eine freigegebene Chat-ID.
- Ein manueller `/screenshot`-Befehl verlangt eine Bestätigung direkt auf dem Gerät.
- Automatische Screenshots nach Fernsteuerungsaufgaben sind standardmäßig ausgeschaltet und müssen separat in den Einstellungen aktiviert werden.
- Wird die Telegram-Freigabeliste geleert, wird der Fernzugriff gestoppt.

### Bestätigung sensibler Aktionen

Dateien: `security_alert_service.dart`, `task_executor.dart`, `jarvis_service.dart`

- Voice-, Telegram- und Overlay-Aufgaben laufen durch eine gemeinsame Bestätigungsschranke.
- Nachrichtenversand, Anrufe, Veröffentlichungen, Löschungen, Käufe und erkannte sensible Bildschirmaktionen erfordern eine sichtbare Bestätigung.
- Ist JARVIS nicht im Vordergrund und kann den Dialog nicht anzeigen, wird die sensible Aktion abgebrochen.
- Die Einstellung zur Bestätigung sensibler Aktionen kann nicht mehr deaktiviert werden.

### Sentry-Modus

Dateien: `sentry_service.dart`, `jarvis_settings_screen.dart`, `MainActivity.kt`

- Vor dem Aktivieren erscheint ein zusätzlicher Dialog, der die Bewegungsüberwachung, mögliche Frontkameraaufnahme und optionale Telegram-Übertragung erklärt.
- Die Funktion bleibt eine bewusst einzuschaltende Überwachungsfunktion.
- Der Sensor-Listener ist weiterhin an den Activity-Lifecycle gebunden; ein zuverlässiger dauerhafter Hintergrundbetrieb ist nicht nachgewiesen.

### WLAN-Netzwerkprüfung

Dateien: `network_audit_service.dart`, `network_audit_dialog.dart`

- Bei einem fehlgeschlagenen Scan werden keine Beispieldaten, erfundenen MAC-Adressen oder fingierten Sicherheitswerte mehr angezeigt.
- Ein Fehler wird mit `isSuccessful = false`, leerer Geräteliste, Score `-1` und einer Fehlermeldung ausgewiesen.
- Die Zeitangabe heißt Scan-Dauer und wird nicht mehr als Ping-Latenz ausgegeben.
- Der angezeigte Wert ist ausdrücklich nur ein vorläufiger Port-Exposure-Indikator. Der Scanner inventarisiert nicht das gesamte lokale Subnetz.

### Geräteprofile für lokale KI

Die lokale Modellwahl richtet sich nach dem vom Android-System gemeldeten physischen RAM:

- **4–6 GB RAM:** SmolLM2 360M als kompaktes Textmodell. Download ca. 374 MB, Apache-2.0-Lizenz, LiteRT-LM-kompatibel. Die App nutzt CPU mit zwei Threads und initialisiert keine GPU-, Bild- oder Audio-Backends. Dies ist das vorgesehene Profil für das Lenovo-Tablet mit 4 GB RAM.
- **6–9 GB RAM:** Gemma 4 E2B als ausgewogenes multimodales Profil.
- **Ab 9 GB RAM:** Gemma 4 E4B als leistungsstärkstes multimodales Profil.
- Ein Modell oberhalb des erkannten Geräteprofils kann nicht neu ausgewählt oder heruntergeladen werden. Bereits vorhandene Dateien bleiben erhalten.

Die RAM-Schwellen sind konservative Auswahlregeln, keine Garantie für eine bestimmte Geschwindigkeit. Tatsächlicher Arbeitsspeicher, Temperatur, Akku und Stabilität sind auf beiden Geräten zu messen. SmolLM2 ist ein kleineres Textmodell und erreicht nicht dieselbe Antwortqualität oder Bild-/Audio-Fähigkeit wie Gemma 4.

### Externe Mediengeneratoren

JARVIS zeigt optionale Browser-Verknüpfungen zu externen Diensten. Das sind keine integrierten lokalen Generatoren und keine API-Verbindungen:

- Perchance AI Image Generator: kostenloser externer Text-zu-Bild-Generator.
- Google Vids: bis zu drei Omni-1.2-Videoclips pro Monat mit jeweils bis zu 15 Sekunden ohne Zusatzkosten mit Google-Konto (Produktankündigung vom 05.11.2026). Der offizielle Einstieg ist `https://vids.new`. Die aktuelle Google-Hilfe weist für persönliche Google-AI-Konten folgende Vids-Videosekunden pro Monat aus: AI Plus 60 s, Pro 500 s, Ultra 5× 2.500 s, Ultra 20× 10.000 s. Deutsche Abo-Preise: Plus 4,99 €/Monat (400 GB), Pro 21,99 €/Monat, Ultra 99,99 €/Monat (5×) bzw. 219,99 €/Monat (20×). Kontotyp und Funktionszugriff können die Nutzung begrenzen.
- Digen AI MiniMax H3: Free-Zugriff ist begrenzt auf 360p und maximal 5 Sekunden. H3 kostet 30 Credits je 5 Sekunden bzw. 50 Credits je 10 Sekunden; Credits werden je Generierung abgezogen. Aktuell gelistete Tarife: Ultra USD 9,99 monatlich oder USD 4,99 pro Monat bei Jahresabrechnung; Ultra Pro USD 19,99 monatlich oder USD 9,99 pro Monat bei Jahresabrechnung; Ultra Max USD 39,99 monatlich oder USD 19,99 pro Monat bei Jahresabrechnung. Die enthaltenen Meme-/Pro-Meme-Kontingente unterscheiden sich je Tarif.
- There’s An AI For That: Verzeichnis zur Suche nach weiteren KI-Tools, kein eigener Generator.

Prompts und hochgeladene Medien können an externe Anbieter übertragen werden. JARVIS löst über diese Links keine Käufe, API-Aufrufe oder Abos aus.

## 2. Weiterhin offene Punkte

### Echte Geräteabnahme auf dem Samsung S25 und Lenovo-Tablet

Ein grüner CI-Build beweist die Kompilierbarkeit, aber nicht die korrekte Laufzeit auf dem echten Gerät. Die unten aufgeführten Tests bleiben offen, bis sie auf dem Samsung S25 durchgeführt und dokumentiert wurden.

### Mikrofon-Aufnahme für lokale Audioanalyse

Die lokale Audio-Byte-Schnittstelle ist vorhanden. Es fehlen eine vom Nutzer gestartete Mikrofonaufnahme, sichtbare Aufnahme-/Abbruch-Steuerung, Audio-Formatprüfung und die Übergabe der Aufnahme an den lokalen Analysepfad. Die Aufnahme darf nicht stillschweigend im Hintergrund beginnen.

### Android-Berechtigungen

Das Manifest enthält weitreichende Berechtigungen, unter anderem Accessibility, Mikrofon, Kamera, SMS/Kontakte, Overlay, Dateizugriff und App-Abfrage. Diese Rechte müssen auf dem Gerät einzeln geprüft werden. Accessibility kann Bildschirminhalte anderer Apps lesen und Bedienhandlungen ausführen. Unbenutzte Berechtigungen sollen nach einer Code- und Geräteprüfung entfernt werden.

### Klartext-HTTP

`android:usesCleartextTraffic="true"` ist weiterhin gesetzt, damit lokale HTTP-Endpunkte wie Ollama oder Home Assistant funktionieren. Das ist breiter als nötig und sollte später auf ausdrücklich benötigte lokale Ziele eingegrenzt werden, ohne konfigurierbare Heimnetz-Endpunkte versehentlich zu beschädigen.

### Begrenzter Netzwerkscan

Der Scanner prüft ausgewählte Ziele (Gateway, eigenes Gerät, ARP-Einträge und einige häufige LAN-Adressen) und eine kleine Portliste. Er inventarisiert nicht sämtliche Geräte eines /24-Netzes und ist kein vollständiger Sicherheitstest.

### Release-Signatur und Repository-Sichtbarkeit

- Der Release-Workflow signiert den Preview-Build derzeit mit einer Debug-Signatur und dem Paket-Suffix `.preview`. Das ermöglicht parallele Tests, ist aber kein stabiler Produktions-Updatepfad.
- Vor der dauerhaften Nutzung muss ein eigener privater Release-Keystore eingerichtet und sicher als GitHub Actions Secret hinterlegt werden.
- Das Repository ist öffentlich. Vor dem Hinterlegen eines API-Keys, Telegram-Tokens, Home-Assistant-Tokens oder Release-Keystores muss der Besitzer das Repository auf **Private** umstellen.
- In diesem Arbeitszweig sind keine Zugangsdaten oder privaten Signaturschlüssel enthalten.

## 3. Noch notwendige Geräteabnahme auf dem Samsung S25 und Lenovo-Tablet

Nach einem erfolgreichen CI-Build sind mindestens folgende Punkte auf den echten Geräten zu prüfen und zu protokollieren:

1. Preview-APK parallel zur vorhandenen App installieren; prüfen, dass Paket und lokale Daten der bestehenden Installation unberührt bleiben.
2. Auf dem Galaxy S25 das E4B-Profil, multimodale GPU-Verarbeitung und CPU-Fallback testen.
3. Auf dem Lenovo-Tablet mit 4 GB RAM die automatische Auswahl von SmolLM2 360M bestätigen und prüfen, dass E2B/E4B im Menü als inkompatibel gesperrt sind.
4. Auf dem Lenovo-Tablet RAM-Verbrauch, Temperatur, Akku, UI-Reaktionszeit und App-Stabilität während mehrerer Chat-Runden prüfen. Bild-/Audioanfragen müssen beim Text-only-Modell klar abgewiesen werden.
5. Erststart, Upgrade und automatische Migration der bisherigen Zugangsdaten prüfen.
6. App-Neustart und erneutes Lesen/Speichern der getrennten API-Keys für mehrere Cloud-Anbieter prüfen.
7. Modell-Download, Fortsetzen nach Unterbrechung, Prüfsummenprüfung, Modell-Start und Speicherfreigabe testen.
8. Lokalen Textchat auf beiden Geräten ohne Internetverbindung testen.
9. „Jarvis Eye“ mit Kamera-Bild im On-device-Modus auf dem S25 und ohne Internet testen; Berechtigung und Android-Datenschutzanzeige kontrollieren.
10. GPU-Initialisierung und CPU-Fallback, Speicherverbrauch, Temperatur und Antwortzeiten auf dem S25 beobachten.
11. Audio-Clip-Schnittstelle mit einer bereitgestellten Testdatei prüfen. Eine eigene Mikrofon-Aufnahmeoberfläche ist noch nicht implementiert.
12. Kostenkarten, Free-Tier-Hinweise, getrennte API-Schlüssel und Sperre kostenpflichtiger Anfragen prüfen, ohne kostenpflichtige Anfragen versehentlich auszulösen.
13. Telegram: fremde Chat-ID wird ignoriert; nur explizit freigegebene Chat-ID kann steuern.
14. Riskante Aktionen: Dialog erscheint; Abbrechen verhindert die Aktion; bei Hintergrundbetrieb wird nicht ohne Zustimmung ausgeführt.
15. Kamera/Sentry: Android-Kameraberechtigung, System-Datenschutzanzeige, Fotoaufnahme, Telegram-Ziel und Lifecycle prüfen.
16. Display aus, Doze, Energiesparmodus, Mikrofon, Sprachausgabe, Accessibility und Overlay real testen.
17. Netzwerkscan im eigenen WLAN sowie dessen Fehlerfälle kontrollieren.

## 4. CI- und APK-Status

Die Geräteprofil- und Mediengenerator-Änderungen werden in PR #8 geprüft. Der PR muss für den neuesten Commit Abhängigkeitsauflösung, statische Analyse, automatisierte Tests, universellen Android-APK-Build und die abschließende Qualitätsschranke erfolgreich bestehen.

Eine APK aus einem älteren Commit ist nicht als aktuelle Geräteprofil-Version zu behandeln. Erst ein erfolgreicher Build des neuesten Commits darf als aktuelle Preview ausgeliefert werden.

**Wichtig:** Ein erfolgreicher CI-Build beweist die Kompilierbarkeit. Er ersetzt weder die Geräteabnahme noch die Prüfung der Android-Berechtigungen, Speicherlast, Temperatur und Hintergrundfunktionen.
