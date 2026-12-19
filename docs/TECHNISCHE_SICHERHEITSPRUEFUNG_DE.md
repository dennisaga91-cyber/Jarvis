# Jarvis – technische und sicherheitsbezogene Erstprüfung

**Stand:** 19.12.2026  
**Repository:** `AbuZar-Ansarii/Jarvis` (Fork: `dennisaga91-cyber/Jarvis`)  
**App:** J.A.R.V.I.S. / PrivateAgent  
**Abgrenzung:** Dies ist ausschließlich die Prüfung der eigenständigen Jarvis-App. Sie ist nicht Bestandteil des separaten DSA Dashboard – Creative Development Hub.

## 1. Build-Blocker

Der Fehler aus Code on the Go ist nachvollziehbar:

- `android/settings.gradle.kts` liest beim Konfigurieren zwingend `android/local.properties`.
- Diese Datei fehlt im heruntergeladenen Quellarchiv. Sie muss auf das lokale Flutter SDK und Android SDK zeigen.
- Im Quellarchiv fehlen außerdem `android/gradlew`, `android/gradlew.bat` und `android/gradle/wrapper/gradle-wrapper.jar`.
- Das Projekt ist Flutter + Kotlin und benötigt daher Flutter-Tooling. Ein reiner Android/Gradle-Editor ohne Flutter SDK kann es nicht eigenständig bauen.

Die GitHub-Actions-Konfiguration erzeugt die maschinenabhängige Datei und fehlenden Wrapper-Dateien im Build-Runner. Das Original-Repository wird nicht verändert.

## 2. Sicherheits- und Funktionsbefunde aus dem tatsächlichen Quellcode

### Hoch – Telegram-Fernsteuerung und Erstkopplung

Datei: `lib/services/telegram_service.dart`

Wenn keine erlaubten Chat-IDs und keine Owner-ID eingetragen sind, wird der erste Chat, der den Bot anschreibt, automatisch als Owner gespeichert. Telegram kann danach Aufgaben an den Geräte-Agenten senden und Status/Screenshots zurückerhalten. Das ist bequem, aber keine sichere Erstkopplung. Vor Aktivierung sollte eine vom Gerätebesitzer bestätigte Kopplung oder ein einmaliger Pairing-Code vorgeschaltet werden.

### Hoch – API-Schlüssel und Bot-Token

Datei: `lib/services/settings_service.dart`

AI-API-Key, Telegram-Bot-Token und Smart-Home-Token werden in `SharedPreferences` gespeichert. Diese Ablage ist nicht als verschlüsselter Secret-Speicher ausgelegt. Vor produktivem Einsatz sollten diese Werte in Android Keystore-gestützte sichere Speicherung verschoben werden.

### Hoch – Sentry-Kamera

Dateien: `lib/services/sentry_service.dart`, `android/app/src/main/kotlin/com/privateagent/private_agent/MainActivity.kt`

Bei aktiviertem Sentry-Modus löst eine Bewegungsänderung eine stille Frontkameraaufnahme aus. Das Bild kann anschließend an die konfigurierte Telegram-Chat-ID gesendet werden. Das muss als bewusste, sichtbare Sicherheitsfunktion mit klarer Anzeige und verständlicher Einwilligung behandelt werden. Außerdem ist der Sensor-Listener an die MainActivity gebunden und wird in `onDestroy()` abgemeldet; ein zuverlässiger dauerhafter Hintergrund-Wächter ist damit nicht belegt.

### Hoch – Risikobestätigung nicht durchgängig

Dateien: `lib/services/jarvis_service.dart`, `lib/services/task_executor.dart`, `lib/main.dart`

Die Einstellung `confirmRiskyActions` wird im Jarvis-Sprachpfad geprüft. Die allgemeinen `TaskExecutor.executeTask()`-Aufrufe – unter anderem aus der Telegram- und Overlay-Anbindung – führen diese Prüfung nicht zentral aus. Die Sicherheitsprüfung gehört in eine gemeinsame Ausführungsschranke, damit kein Eingangskanal sie umgehen kann.

### Mittel – Netzwerk-Audit meldet irreführende Daten

Datei: `lib/services/network_audit_service.dart`

- Bei Fehlern wurden bisher Beispielgeräte, Beispiel-MAC-Adressen und ein scheinbarer Sicherheitswert zurückgegeben. Das ist kein reales Messergebnis.
- Die angezeigte Ping-Latenz war tatsächlich nur eine gekappte Dauer der Scanoperation.
- Es werden nur ausgewählte Adressen (Gateway, lokale Adresse, einige häufige Hostadressen und ARP-Einträge) sowie eine kleine Portliste geprüft – nicht sämtliche 254 Hosts eines /24-Netzes.
- Der errechnete Wert ist eine einfache Port-Heuristik, keine vollständige Sicherheitsbewertung.

Diese Punkte werden im aktuellen Wartungszweig korrigiert, sodass ein fehlgeschlagener Scan nicht länger als erfolgreiche Diagnose erscheint.

### Mittel – breite Android-Berechtigungen

Datei: `android/app/src/main/AndroidManifest.xml`

Deklariert sind unter anderem Accessibility-Service, Mikrofon, Kamera, SMS lesen/empfangen/senden, Kontakte lesen/schreiben, Overlay, vollständiger Dateizugriff, App-Paketabfrage, Systemänderungen und Benachrichtigungszugriff. Das passt teilweise zu den beschriebenen Funktionen, bedeutet aber erhebliche Geräteprivilegien. Die Berechtigungen sollten nur für bewusst eingeschaltete Funktionen erteilt werden. Accessibility-Zugriff kann Inhalte anderer Apps sehen und Bedienhandlungen ausführen.

### Mittel – Klartext-HTTP pauschal erlaubt

Das Manifest setzt `android:usesCleartextTraffic="true"`. Das ist für lokale Ollama-/Smart-Home-Endpunkte erklärbar, erlaubt aber grundsätzlich unverschlüsselte HTTP-Verbindungen breiter als nötig. Später sollte dies auf explizit benötigte lokale Ziele begrenzt werden.

## 3. README-Aussagen, die nicht als Geräteabnahme gelten

Die README beschreibt viele Fähigkeiten (Wake-Word-Betrieb, 3D-HUD, Radar, Netzwerkprüfung, Telegram-Steuerung, Sentry, Audio, Smart Home). Das Vorhandensein einer Dart-/Kotlin-Klasse beweist weder korrekte Funktion noch zuverlässigen Betrieb auf dem Samsung S25. Folgende Punkte benötigen echte Gerätetests:

- Always-on-Mikrofon und Verhalten bei Display aus / Doze / Energiesparmodus.
- Camera2-Sentry-Verhalten auf Android 17 einschließlich Datenschutzanzeige und Lifecycle.
- Accessibility-Steuerung über reale Apps und sichere Abbruchmöglichkeit.
- Telegram-Pairing, Remote-Befehle und Screenshots.
- Dateioperationen und Android-Speicherzugriff.
- Netzwerk-Audit-Ergebnisse im eigenen WLAN.
- Edge-TTS, Ollama und Cloud-Provider-Verbindungen.
- Shizuku-Funktionen und spezielle Berechtigungen.

Die Aussage „100% Local-First“ ist nur mit entsprechendem Betriebsmodus zutreffend: Standardanbieter ist DeepSeek, Neural Voice ist standardmäßig aktiviert, außerdem gibt es optionale Telegram- und externe Datenverbindungen. Der Local-First-Modus muss bewusst eingeschaltet und mit Ollama/offline TTS konfiguriert werden.

## 4. Reihenfolge der nächsten Arbeiten

1. GitHub Actions muss zuerst reproduzierbar Analyse, Tests und APK-Build ausführen.
2. Buildfehler aus dem echten CI-Lauf beheben, bis ein APK-Artefakt vorliegt.
3. Sicherheitsgate zentral in den Task-Ausführungspfad integrieren, einschließlich Telegram und Overlay.
4. Telegram-Erstkopplung und Secret-Speicherung absichern.
5. Sentry transparent machen und Hintergrundverhalten realistisch dokumentieren.
6. Danach Installations- und Funktionstest auf dem Samsung S25 durchführen.

## 5. Signaturstatus

Der vorhandene Release-Block verwendet derzeit die Debug-Signatur. Eine so gebaute APK ist zum Testen installierbar; für spätere Updates muss ein eigener privater Release-Keystore eingerichtet und als geschütztes GitHub-Secret eingebunden werden. Ein Keystore darf nicht in ein öffentliches Repository gelangen.
