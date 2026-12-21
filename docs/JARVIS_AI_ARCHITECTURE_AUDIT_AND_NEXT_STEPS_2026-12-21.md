# J.A.R.V.I.S. – KI-Architektur, Diagnosebefunde und nächste Arbeitsschritte

**Stand:** 21.12.2026  
**Repository:** `dennisaga91-cyber/Jarvis`  
**Ausgangscommit:** `c97e5a4fadcd17b9a8a4afe57d6244095ca3588a`  
**Arbeitsbranch für dieses Dokument:** `assistant/runtime-diagnostics-repair-20261221`  
**Status:** Arbeits- und Entscheidungsdokument; kein Produktionsfreigabedokument.

---

## 1. Zweck und übergeordnete Entscheidung

Seit dem letzten erfolgreichen Android-Workflow und den anschließenden Gerätetests sind mehrere neue technische Befunde und Architekturfragen hinzugekommen. Sie werden hier gesammelt, damit die nächsten Arbeiten nicht wieder auf verstreute Chat-Nachrichten, Screenshots und einzelne Agentenberichte angewiesen sind.

Das zentrale Problem ist nicht ein fehlendes Chat- oder Sprach-UI. Die eigentliche lokale KI-Ausführung ist bislang **nicht nachweislich funktionsfähig**. Ein installiertes Modell, eine erfolgreich gebaute APK oder bestandene Mock-Tests belegen keine erfolgreiche Inferenz auf einem realen Gerät.

### Verbindliche Betriebsanforderungen

1. J.A.R.V.I.S. muss vollständig und unabhängig auf dem **Samsung Galaxy S25** laufen.
2. J.A.R.V.I.S. muss ebenso eigenständig auf dem vorhandenen **Android-Tablet** laufen. Das konkrete Tabletmodell und seine Hardwaredaten sind noch zu erfassen.
3. Für normale KI-Unterhaltungen, Agent-Aufgaben, Spracheingabe und lokale Audioausgabe darf weder ein PC noch eine Internetverbindung zwingend erforderlich sein.
4. Eine spätere PC-Anbindung, etwa über LM Studio, darf ausschließlich eine optionale zusätzliche Leistungsquelle sein. Sie darf niemals Voraussetzung sein und keinen stillen Fallback darstellen.
5. Kein automatischer Cloud-Fallback, keine kostenpflichtigen Provider und keine kostenpflichtigen Aufrufe ohne ausdrückliche Zustimmung.
6. Chat, Agent und J.A.R.V.I.S. verwenden einen gemeinsamen zentralen KI-Orchestrator und einen nachvollziehbaren Ausführungspfad. Zusätzliche Modellinstanzen sind nur bei ausdrücklich aktivierten, begründeten Sub-Agents zulässig.
7. Jede Komponente und jede Verbindung muss einzeln diagnostizierbar und über eindeutige Request-IDs bis zur Quelle zurückverfolgbar sein.

### Neue Architekturentscheidung zu Sprache und Audio

Das bisherige Sprachsystem muss neu getrennt und geplant werden. Das Ziel ist **lokale, modellgestützte Audioausgabe**, nicht die bloße Anbindung eines weiteren Online-Vorlesedienstes.

Wichtig zur Terminologie: TTS (*Text-to-Speech*) bezeichnet allgemein die Umwandlung von Text in Sprache. Ein lokales neuronales Sprachgenerierungsmodell ist technisch ebenfalls eine TTS-/Sprachsynthese-Komponente. Was ersetzt werden soll, ist die bisherige konkrete Implementierung aus Edge-TTS-Webdienst und Android-`flutter_tts`-Fallback – nicht die Fähigkeit, Sprache aus Text zu erzeugen.

Es soll keine längere Übergangsphase geben, in der eine externe Stimme nur Textantworten vorliest. Während lokale Audioausgabe entwickelt und getestet wird, bleiben KI-Antworten sichtbar als Text. Ein externer TTS-Dienst darf nicht unbemerkt einspringen.

---

## 2. Verifizierter Ausgangsstand aus GitHub und Workflow

### 2.1 Letzter erfolgreicher Android-Build

Der letzte hier verifizierte Android-Workflow ist:

- **Workflow:** `Jarvis Android APK`
- **Run:** [50774431633](https://github.com/dennisaga91-cyber/Jarvis/actions/runs/50774431633)
- **Branch:** `feature/modular-studio-integration-preview`
- **Commit:** `c97e5a4fadcd17b9a8a4afe57d6244095ca3588a`
- **Ergebnis:** erfolgreich
- **Build:** `assemblePreviewRelease`
- **APK:** ca. 133,3 MB
- **Artifact:** `Jarvis-Android-Preview-179`
- **Artifact-ID:** `17424944939`
- **Artifact-Größe:** 67.672.141 Bytes
- **Aufbewahrung:** 14 Tage ab Upload
- **Flutter-Tests:** 162 bestanden
- **Flutter Analyze:** 17 Issues/Infos gemeldet; der Job wurde mit `--no-fatal-infos` ausgeführt.

[Artifact #179 öffnen](https://github.com/dennisaga91-cyber/Jarvis/actions/runs/50774431633/artifacts/17424944939)

**Interpretation:** Dieser Workflow beweist, dass der Stand `c97e5a4` analysiert, automatisiert getestet und als Preview-APK gebaut werden konnte. Er beweist ausdrücklich **nicht**, dass ein echtes lokales Modell auf dem S25 oder Tablet initialisiert wurde oder eine Antwort erzeugt hat. Die Flutter-Tests verwenden für KI-Aufrufe Mock-MethodChannels.

Im Testlog traten außerdem erwartbare `MissingPluginException`-Meldungen bei Flutter-Tests ohne native Plattformimplementierung auf, darunter für `path_provider`, Sicherheits- und Accessibility-Kanäle. Diese Meldungen sind von echten nativen Gerätefehlern zu unterscheiden.

### 2.2 Aktueller Repository- und PR-Kontext

- PR #17 ist als Draft vorhanden und enthält den größeren Studio-Integrationsstand.
- PR #16 ist ebenfalls als Draft vorhanden.
- `feature/modular-studio-integration-preview` stand beim Abgleich auf `c97e5a4`.
- Für die nächste Arbeit wurde zusätzlich der isolierte Branch `assistant/runtime-diagnostics-repair-20261221` von diesem Commit angelegt.
- Es darf nichts in `master` gemergt werden, solange die KI-Grundlage nicht nachweislich funktioniert.
- Vor jeder PR-Erstellung sind Head, Base, Commit-SHA und enthaltene Änderungen erneut zu prüfen. Vorhandene Draft-PRs dürfen nicht versehentlich ersetzt oder dupliziert werden.

Es gab nach dem letzten erfolgreichen Android-Run mehrere fehlgeschlagene Läufe von `.github/workflows/jarvis-stable-release.yml`. Diese sind separat zu untersuchen. Sie dürfen nicht mit dem erfolgreichen Android-APK-Build #179 gleichgesetzt werden.

### 2.3 Unvollständiger Agenten-Diff, der noch nicht vollständig in GitHub liegt

Der Cursor-/Bibo-Agent hatte vor Erreichen des Nutzungslimits folgenden Arbeitsstand angezeigt:

- 10 Dateien geändert
- ca. +537 / -17 Zeilen
- darunter `OnDeviceAiManager.kt`, `MainActivity.kt`, `task_executor.dart`, `ai_service.dart`, Crash-/Runtime-Diagnose und Tests.

Der sichtbare Agentenstand wurde nicht als neuer Commit auf `feature/modular-studio-integration-preview` nachgewiesen. Die angehängte Datei `OnDeviceAiManager.kt` wurde separat bereitgestellt und umfasst 1.498 Zeilen; die entsprechende GitHub-Datei im Commit `c97e5a4` umfasst 1.429 Zeilen.

In der bereitgestellten Datei sind unter anderem folgende zusätzliche Änderungen sichtbar:

- `commit()` für bestimmte Preferences-/Breadcrumb-Schreibvorgänge statt asynchronem `apply()`.
- Wiederherstellung des letzten gespeicherten Crash-Schritts.
- `previousCrashStep`, `nativeLibraryLoaded`, `nativeLibraryError`.
- Runtime-Diagnose-Snapshot mit 16 Schritten.
- explizite Markierungen für Runtime-Auswahl und Modellinitialisierung.
- CPU-first-Initialisierung mit `Backend.CPU(threadCount = 2)`.
- Native-Library-Probe für `litertlm_jni`.
- zusätzliche Breadcrumbs für Conversation-Erstellung und Initialisierung.

Diese Datei ist ein **nicht vollständig integrierter Arbeitsstand**. Die übrigen neun Dateien und der vollständige Diff sind noch zu sichern bzw. wiederherzustellen. Die angehängte Kotlin-Datei darf nicht blind über die GitHub-Version geschrieben werden: Im Vergleich enthält sie sowohl zusätzliche Änderungen als auch Unterschiede zur GitHub-Datei. Vor einer Übernahme ist ein strukturierter Merge erforderlich.

---

## 3. Befunde vom Samsung Galaxy S25

### 3.1 Geräte- und Speicherstatus aus der Diagnose

Gemeldete Gerätedaten:

- Samsung Galaxy S25, Modell `SM-S931B`, Gerätekennung `pa1q`
- Android 17 / API 37
- RAM gesamt: 11.113 MB
- verfügbarer RAM zum Diagnosezeitpunkt: 3.214 MB
- freier Gerätespeicher: ca. 19 GB
- Akku: ca. 50–51 %
- Akkutemperatur in der JSON-Diagnose: 38,2 °C

Diese Werte sind Momentaufnahmen. Verfügbarer RAM, Temperatur und Hintergrundlast können sich zwischen Tests erheblich ändern.

### 3.2 Tatsächlich verwendete Runtime und Modell

Die Gerätediagnose vom 21.12.2026 zeigt:

- Provider: `on_device`
- Engine/Runtime: **LiteRT-LM**
- ausgewähltes Modell: `smollm2_360m`
- Modellgröße: 373.719.040 Bytes (ca. 374 MB)
- installiert: Ja
- Integrität laut Diagnose: geprüft
- geladen: **Nein**
- Modellstatus: **idle**
- Backend: `not loaded`
- letzte erfolgreiche Phase: `manager_attached`
- letzte Fehlermeldung im Snapshot: `null`

Damit ist lediglich die installierte Modelldatei bestätigt. Das Modell war zum Diagnosezeitpunkt nicht geladen; eine erfolgreiche Inferenz ist nicht belegt.

Die Diagnose führt zusätzlich Gemma 4 E2B als installiert auf. Auch dafür liegt bislang kein bestätigter erfolgreicher Inferenznachweis auf dem realen Gerät vor. Gemma 4 E4B war in diesem Snapshot nicht installiert.

### 3.3 Prozessabbrüche

Die Diagnose enthält wiederholte Einträge:

- `CRASH_NATIVE`
- `CRASH`

Die letzten gemeldeten Prozess-RSS-Werte lagen ungefähr bei 445–530 MiB. `lastFlutterError` war `null`.

Das belegt wiederholte Prozessabbrüche auf nativer Ebene, aber noch nicht die konkrete Ursache. Die Werte allein beweisen weder einen normalen RAM-Mangel noch einen GPU-Fehler. Für eine belastbare Ursachenanalyse fehlen insbesondere nativer Signal-/Backtrace-Kontext und eine eindeutige Zuordnung zur betroffenen Bibliothek und Funktion.

**Offene Hypothesen, nicht als Ursachen behandeln:**

- Fehler in der JNI-/Native-Library-Initialisierung.
- fehlerhafte Modell-/Tokenizer-/Kontextinitialisierung.
- nicht kompatibles oder unvollständig unterstütztes Modellformat.
- GPU-Delegate-/Backend-Problem.
- Speicherfragmentierung oder kurzfristige Spitzenlast trotz ausreichendem Gesamtspeicher.
- fehlerhafte Lebensdauer oder doppelte Initialisierung von Engine-/Conversation-Objekten.
- Race Condition beim Activity-/Flutter-Engine-Lifecycle.
- Fehler in der Abbruchbehandlung oder beim Freigeben nativer Ressourcen.

Jede Hypothese benötigt einen reproduzierbaren Test und einen konkreten Beleg.

---

## 4. Runtime- und Modellstrategie: Entscheidung wieder öffnen

### 4.1 Aktueller Bestand

Der aktuelle Code im Ausgangscommit verwendet LiteRT-LM:

- Kotlin-Imports aus `com.google.ai.edge.litertlm`
- `Engine`, `EngineConfig`, `ConversationConfig`
- `Backend.CPU` bzw. `Backend.GPU`
- Statuswerte `engine = LiteRT-LM` und `activeRuntime = LiteRT-LM`
- `mnnIntegrated = false`

**MNN ist im verifizierten Ausgangscommit nicht als aktive Runtime integriert.** Die frühere Entscheidung für MNN war eine Zielrichtung, aber keine erfolgreiche Implementierung und kein Gerätetest.

### 4.2 Kein Engine-Dogma

MNN darf nicht automatisch bevorzugt werden. Ebenso darf LiteRT-LM nicht ohne Befund weiterverwendet werden. Die Runtime-Auswahl wird anhand echter Messungen auf S25 und Tablet entschieden.

Zu untersuchende Kandidaten:

- MNN
- LiteRT-LM
- llama.cpp
- MLC LLM

Für jeden Kandidaten sind getrennt zu erfassen:

- Android- und ABI-Unterstützung
- tatsächlich unterstützte Modellformate und Quantisierungen
- native Bibliotheken und JNI-/Flutter-Integrationsaufwand
- Modellstartzeit und Zeit bis zum ersten Token
- Tokens/s und Antwortlatenz
- Spitzen-RAM und native Heap-Nutzung
- Absturzrate und Wiederherstellung
- Wärme-/Akkubelastung
- deutsche Textqualität
- Audioeingabe- und Audioausgabefähigkeiten
- Wartbarkeit und Lizenzbedingungen.

Ein Kandidat gilt nicht als geeignet, nur weil ein Beispielprojekt existiert oder die Runtime auf einem anderen Smartphone läuft.

### 4.3 LM Studio richtig einordnen

LM Studio ist eine mögliche spätere PC-Option, aber keine Voraussetzung und keine Kernruntime für die aktuelle Aufgabe. Der primäre Betrieb muss direkt auf Android erfolgen. Ein lokaler PC-Server kann später als optionaler, ausdrücklich aktivierter Zusatzdienst angebunden werden.

### 4.4 Modellgrößen und Modellprofile erneut verifizieren

Im Projekt und in den bisherigen Entscheidungen stehen unterschiedliche Größenangaben für Gemma 4 E4B (u. a. frühere Planung ca. 5,54 GB und aktueller Code-/Diagnoseeintrag ca. 3,66 GB). Vor einem Download muss geklärt werden:

- exakte Modellrevision
- Dateiformat
- Quantisierung
- tatsächliche Dateigröße
- Runtime-Kompatibilität
- Lizenz/Modellkarte
- RAM- und Speicherbedarf zur Laufzeit.

Keine Modell-Datei erneut herunterladen, bevor diese Punkte belegt sind.

Das ausgewählte Modell muss nicht auf beiden Geräten identisch sein. Ein Geräteprofil darf je Gerät ein anderes lokal lauffähiges Modell wählen. Beide Geräte müssen jedoch die gleiche logische J.A.R.V.I.S.-Architektur und dieselben Funktionsverträge verwenden.

---

## 5. Sprach- und Audiokanäle sauber auseinanderhalten

Das vorhandene Projekt vermischt mehrere unterschiedliche Aufgaben unter Begriffen wie „Voice“, „Speech“ und „Audio“. Diese müssen künftig als eigenständige Kanäle dargestellt werden.

### 5.1 Spracheingabe – STT

**STT (Speech-to-Text)** wandelt gesprochene Sprache in Text um.

Im Projekt:

- `MainActivity.kt` enthält den nativen Android-`SpeechRecognizer`-Pfad.
- Der aktuelle Code verwendet `SpeechRecognizer.createSpeechRecognizer(this)`.
- Der Kommentar verweist auf Google Speech Services.

Offene Frage: Funktioniert dieser konkrete SpeechRecognizer-Pfad wirklich ohne Internet auf S25 und Tablet? Die vorhandene Implementierung ist nicht automatisch ein Offline-Nachweis. Offline-Verfügbarkeit, installierte Sprachpakete, Locale und Fallback-Verhalten müssen gezielt getestet werden.

### 5.2 Audioeingabe direkt für das Modell

Der AI-Service enthält bereits einen Pfad für Audio-Payloads:

- `audioBase64` in `lib/services/ai_service.dart`
- `Content.AudioBytes` in `OnDeviceAiManager.kt`
- Audio-Eingabe wird als Inhalt einer lokalen Conversation übergeben.

Das ist eine andere Funktion als STT. Das Modell kann – abhängig von Modell und Runtime – Audio direkt verstehen, statt dass die App zuvor nur einen Texttranskript erzeugt.

Zu prüfen ist, ob Modellformat, Runtime-Version, Audioformat, Sample Rate und die konkrete Android-Integration diesen Pfad tatsächlich unterstützen. Ein Statusfeld `supportsAudio = true` darf nicht pauschal Audioeingabe und Audioausgabe bedeuten.

Künftige Capability-Felder müssen getrennt sein, zum Beispiel:

- `supportsAudioInput`
- `supportsSpeechRecognition`
- `supportsTextGeneration`
- `supportsSpeechOutput`
- `supportsAudioGeneration`
- `supportsStreamingAudioOutput`

### 5.3 Aktuelle künstliche Sprachausgabe

Im Projekt existieren zwei getrennte Ausgabepfade:

1. `EdgeTtsService` in `lib/services/edge_tts_service.dart`: verbindet sich mit Microsofts Edge-Speech-WebSocket-Endpunkt (`speech.platform.bing.com`). Das ist netzwerkabhängig und erfüllt nicht die Offline-Anforderung.
2. `flutter_tts` in `lib/services/voice_service.dart`: nutzt eine Android-TTS-Engine. Das ist keine Ausgabe des eigentlichen J.A.R.V.I.S.-KI-Modells und hängt von der installierten Android-TTS-Engine und Sprachstimme ab.

`VoiceService.speak()` versucht derzeit bei aktivierter Neural-Voice-Einstellung zuerst Edge TTS und kann anschließend auf `flutter_tts` zurückfallen. Dadurch kann eine deutsche TTS-Stimme englischen Modelltext vorlesen. Eine solche Stimme übersetzt den Inhalt nicht.

### 5.4 Ziel: Lokale neuronale Sprachgenerierung

Die aktuelle Edge-TTS-/Flutter-TTS-Kette soll als aktive J.A.R.V.I.S.-Sprachausgabe abgelöst werden durch eine lokale Audio-/Sprachgenerierungskomponente.

Zielablauf:

1. Der zentrale KI-Service erzeugt eine Textantwort.
2. Die Audio-Ausgabeschicht erhält exakt diese Antwort mit derselben Request-ID.
3. Ein lokal ausgeführtes Sprachgenerierungsmodell erzeugt Audio.
4. Ein lokaler Decoder/Player gibt das Audio wieder.
5. Status, Dauer, Fehler und Modell-/Runtime-Zuordnung werden protokolliert.
6. Chattext bleibt als parallele, sichtbare Antwort vorhanden.

Noch offen: Welches Modell und welche Runtime für hochwertige deutsche Sprachgenerierung auf S25 und Tablet ausreichend schnell und speichersparsam sind. Die Auswahl ist Gegenstand eines eigenen Vergleichs- und Prototypentests; kein Anbieter oder Modell wird vorab festgelegt.

**Wichtig:** Das ist technisch weiterhin Text-to-Speech/Sprachsynthese, wenn Text in Sprache umgewandelt wird. Der Unterschied ist die lokale neuronale Generierung statt des bisherigen Remote-Dienstes bzw. einer separaten generischen Android-Stimme.

### 5.5 Übergangsverhalten

- Edge TTS darf für den lokalen Betriebsmodus nicht mehr verwendet werden.
- Es darf keinen stillen Wechsel auf externe Sprachdienste geben.
- Während die lokale Audioausgabe noch nicht erfolgreich integriert ist, werden Antworten sichtbar als Text angezeigt.
- Spracheingabe/STT bleibt als eigener Kanal erhalten und wird nicht zusammen mit TTS entfernt.
- Die Audioeingabe des Modells bleibt als eigener Capability-Pfad erhalten und wird separat verifiziert.
- Die bisherige `flutter_tts`-Abhängigkeit darf erst aus dem Build entfernt werden, wenn alle Verwendungen und UI-/Settings-Verknüpfungen migriert oder bewusst entfernt sind.

---

## 6. Zielarchitektur: Ein zentrales KI-System mit sichtbaren Kanälen

### 6.1 Schichtenmodell

1. **Interaktionskanäle:** Chat, Agent, J.A.R.V.I.S.-Sprachassistent.
2. **Zentraler Orchestrator:** normalisiert Eingaben, Kontext, Systemanweisung, Modus und Request-ID.
3. **Capability Router:** entscheidet anhand expliziter Modellfähigkeiten, ob Text, Bild, Audioeingabe oder Audioausgabe benötigt wird.
4. **Runtime Adapter Layer:** einheitlicher Vertrag gegenüber austauschbaren Android-Runtimes.
5. **Model Manager:** Modellkatalog, Downloadstatus, Integritätsprüfung, Laden, Entladen, Speicherfreigabe und Lebenszyklus.
6. **Modality Services:** STT, Audioverständnis, Bildverarbeitung, Sprachgenerierung, Audio-Playback.
7. **Observability Layer:** Ereignisprotokoll, Statusmaschine, Zeitmessung, Diagnoseexport und reproduzierbare Tests.

Die drei Interaktionsmodi dürfen nicht jeweils eigene, voneinander abweichende KI-Initialisierungen auslösen. Sie übergeben ihre Anfragen an denselben zentralen Ausführungspfad.

### 6.2 Einheitliche Ereigniskette

Jede Anfrage bekommt eine eindeutige `requestId` bzw. `traceId`. Mindestens diese Ereignisse werden unterscheidbar erfasst:

- `input_received`
- `input_modality_detected`
- `request_normalized`
- `request_routed`
- `ai_service_selected`
- `runtime_selected`
- `runtime_library_load_started`
- `runtime_library_loaded`
- `model_file_verified`
- `model_load_started`
- `model_load_succeeded`
- `tokenizer_ready`
- `context_created`
- `inference_started`
- `first_token_received`
- `inference_completed`
- `response_language_checked`
- `audio_generation_started`
- `first_audio_frame_received`
- `audio_generation_completed`
- `playback_started`
- `playback_completed`
- `request_failed`
- `model_unloaded`

Nicht jeder Request durchläuft alle Ereignisse. Der Trace muss daher den Modus und die angeforderte Modalität berücksichtigen.

Jeder Schritt braucht:
- eindeutigen Status: nicht geprüft, ausstehend, läuft, erfolgreich, fehlgeschlagen, nicht unterstützt;
- Zeitstempel und Dauer;
- Request-ID und Modell-/Runtime-Version;
- Fehlercode und redigierte technische Diagnose;
- klaren Ursprung: Android nativ, Flutter, Runtime, Modell, STT oder Audioausgabe.

`manager_attached` bedeutet nur, dass der Manager an einen Messenger angebunden wurde. Es ist kein Beweis für Runtime-Initialisierung, Modell-Laden oder Inferenz.

### 6.3 Modell- und Capability-Registry

Jedes Modell benötigt einen maschinenlesbaren Datensatz:

- Modell-ID und Revision
- Quelle/Download-URL und Lizenz
- Modellformat und Quantisierung
- Dateigröße und SHA-256
- Runtime-Anforderungen
- CPU-/GPU-/NPU-Anforderungen, soweit bekannt
- unterstützte Eingaben und Ausgaben getrennt
- notwendiger RAM und Speicherplatz
- getestete Gerätemodelle und Android-Versionen
- tatsächlich gemessene Startzeit, RAM-Spitze, Geschwindigkeit und Temperatur
- Status: verfügbar, installiert, Integrität geprüft, geladen, getestet, für Gerät freigegeben.

Ein einziges undifferenziertes Feld `supportsAudio` reicht nicht aus.

---

## 7. Advanced Systemdiagnose – fachliche Anforderungen

Die Diagnose muss die gesamte Kette aus Abschnitt 6 sichtbar machen.

### 7.1 Runtime-Diagnose

- echte Runtime-ID und Version
- geladene native Bibliotheken mit tatsächlichem Ladeergebnis
- ABI und Gerätetreiberinformationen, soweit verfügbar
- Modellformat-/Runtime-Kompatibilität
- ausgewähltes Backend
- CPU-/GPU-/NPU-Initialisierung
- Ladezeit und Fehlerphase
- Engine-/Conversation-Lebenszyklus
- Zahl aktiver und wartender Requests
- tatsächliches Inferenzresultat und Tokenzeiten.

### 7.2 Crash-Diagnose

- Android `ApplicationExitInfo`-Daten
- Exit-Grund und Signal, soweit vom System verfügbar
- Zeitpunkt und Prozess-RSS/PSS
- letzter synchron gespeicherter Breadcrumb
- Modell, Runtime, Backend und Request-ID
- nativer Stacktrace/Tombstone, soweit die Android-Sandbox Zugriff gestattet
- eindeutige Kennzeichnung, wenn Systemrechte den Zugriff verhindern.

Nicht versprechen, vollständige Tombstones lesen zu können, wenn Android das für eine normale App nicht erlaubt. Fehlende Daten als „nicht verfügbar“ anzeigen, nicht als Erfolg ausgeben.

### 7.3 Sprach-/Audiokanal-Diagnose

Für jede Testanfrage getrennt erfassen:

- erkannte Eingabesprache
- STT-Transkript (nur im ausdrücklich gestarteten, lokalen Diagnosetest temporär anzeigen)
- Modell-Input-Modalität
- erzeugten Antworttext (temporäre lokale Testansicht)
- erkannte Antwortsprache
- Text an den lokalen Audio-Generator
- Audio-Modell und Runtime
- Audiolänge, Sample Rate, Codec/Format
- Start-/Endzeit der Generierung
- Playback-Ergebnis.

Normale private Chats dürfen nicht standardmäßig im Diagnoseprotokoll landen. Keine API-Schlüssel, Zugangsdaten, privaten Nachrichten oder vollständigen Konversationen exportieren.

### 7.4 Diagnose darf selbst keine Abstürze erzeugen

- Persistente Breadcrumbs müssen vor kritischen nativen Übergängen zuverlässig geschrieben werden.
- Diagnosedaten dürfen nicht durch riesige Speicherabbilder oder hochfrequente Logs den Prozess belasten.
- Ringpuffer/Größenbegrenzung und redigierte Exportfunktion verwenden.
- Native Fehler dürfen nicht durch zu breite `catch(Throwable)`-Blöcke als erfolgreiche Zustände kaschiert werden.
- Ein Fehler darf nicht zu einer automatischen zweiten Modellinstanz oder einem unkontrollierten GPU-/CPU-Parallelversuch führen.

---

## 8. Konkrete Codebereiche zur Prüfung

Diese Dateien sind im Projektstand am wichtigsten:

### Lokale KI / Runtime
- `android/app/src/main/kotlin/com/privateagent/private_agent/OnDeviceAiManager.kt`
- `android/app/src/main/kotlin/com/privateagent/private_agent/OnDeviceInferenceGuard.kt`
- `android/app/src/main/kotlin/com/privateagent/private_agent/MainActivity.kt`
- `lib/services/ai_service.dart`
- `lib/services/settings_service.dart`

### Diagnostik
- `lib/services/diagnostic_report.dart`
- `lib/services/crash_diagnostics_service.dart`
- `lib/services/system_diagnostics_service.dart`
- `lib/screens/settings/system_diagnostics_screen.dart`

### Sprache / Audio
- `lib/services/voice_service.dart`
- `lib/services/edge_tts_service.dart`
- `lib/services/audio_output_coordinator.dart`
- `android/app/src/main/kotlin/com/privateagent/private_agent/MainActivity.kt` (SpeechRecognizer-/Audio-Kanal)

### Orchestrierung und UI
- `lib/services/task_executor.dart`
- `lib/services/jarvis_service.dart`
- Chat-/Agent- und J.A.R.V.I.S.-Screens.

---

## 9. Mögliche Lösungsansätze und offene technische Fragen

### A. Native Abstürze / LiteRT-LM

Mögliche Maßnahmen, die erst nach Befund umgesetzt werden dürfen:

- Engine-Initialisierung in einem isolierten, serialisierten Executor.
- CPU-only-Test als kontrollierte Vergleichsprobe, nicht als pauschale endgültige Lösung.
- native Library Load / JNI-Fehler explizit erfassen.
- Modell-/Tokenizer-/Kontext-Initialisierung einzeln messen.
- Engine bei Fehlern kontrolliert schließen und native Ressourcen verifizieren.
- Lifecycle zwischen Flutter Engine, Activity und processweiter Runtime eindeutig regeln.
- keine zweite Engine starten, bevor die erste sicher geschlossen ist.
- RAM-Spitzen und Speicherfragmentierung messen; freie RAM-Zahl allein reicht nicht.

### B. Runtime-Vergleich

Einen reproduzierbaren Testharness bauen, der dieselbe Modell-/Prompt-Konfiguration auf den Kandidaten ausführt. Vergleich nur mit tatsächlich kompatiblen Modellformaten und quantisierten Modellversionen durchführen.

### C. Deutscher Text

Eine kurze feste Testreihe für beide Geräte festlegen:
- „Hallo. Antworte bitte nur mit Hallo.“
- eine einfache Erklärung auf Deutsch
- eine mehrteilige Frage
- eine Folge von zehn Nachrichten
- längerer Antworttext mit Verlauf.

Ergebnis muss echte lokale Token-Erzeugung sein, nicht ein Mock und nicht ein statischer Fallback.

### D. Lokale Audioausgabe

Separate Machbarkeitsstudie und Prototyp für deutsche lokale Sprachgenerierung:
- Sprachqualität und Verständlichkeit
- Latenz bis zum ersten Audio
- Echtzeitfaktor
- RAM-Spitze und Modellgröße
- Streaming vs. vollständige Audiodatei
- Unterbrechung und Audio-Koordination
- Offline-Betrieb nach Installation
- Kompatibilität S25 und Tablet
- Lizenz und Modellherkunft.

Keine Entscheidung allein nach Demo-Videos oder Popularität treffen.

### E. Offline-Spracheingabe

Prüfen, ob Android SpeechRecognizer in der konkreten Konfiguration offline funktioniert. Falls nicht, eine lokale STT-Lösung als eigenständige Alternative bewerten. Speech-to-Text darf nicht mit dem Audioverständnis des LLM verwechselt werden.

---

## 10. Risiken und „Wenn und Aber“

1. **Das S25 hat 11 GB ausgewiesenen RAM, aber nur ca. 3,2 GB waren im Diagnosemoment verfügbar.** Ein großes Modell kann daher trotz Gerätekategorie am aktuellen Speicherzustand scheitern.
2. **Ein Modell mit kleiner Datei kann trotzdem hohen Laufzeitspeicher benötigen.** Dateigröße ist keine RAM-Prognose.
3. **CPU-first ist keine automatische Crash-Reparatur.** Es kann GPU-Probleme umgehen, aber die Ursache kann an anderer Stelle liegen.
4. **GPU-Beschleunigung ist nicht automatisch schneller oder stabiler.** Muss pro Gerät und Modell gemessen werden.
5. **Ein erfolgreich geladener Modellkontext ist noch keine erfolgreiche Inferenz.** Erst echte Ausgabetokens beweisen die Funktion.
6. **Ein bestandener Flutter-Test kann vollständig gemockt sein.** Tests müssen als Mock-, Emulator-, Build- oder Realgerätetest klassifiziert werden.
7. **Ein erfolgreicher APK-Build beweist keine Runtime-Kompatibilität.**
8. **„Audio unterstützt“ ist mehrdeutig.** Audioeingabe/Verstehen und Sprach-/Audioausgabe müssen getrennt modelliert werden.
9. **Ein deutscher TTS-Locale übersetzt keine englische KI-Antwort.** Antwortsprache und Audio-Generator sind getrennte Prüfpunkte.
10. **Android SpeechRecognizer kann auf Systemdienste zugreifen, die nicht offline verfügbar sind.** Offline-Fähigkeit muss nachgewiesen werden.
11. **Lokale KI-Sprachgenerierung ist ressourcenintensiv.** Das Audio-Modell darf die Text-KI nicht unkontrolliert aus dem Speicher verdrängen.
12. **S25 und Tablet können unterschiedliche Modelle benötigen.** Gleiche Produktarchitektur bedeutet nicht gleiche Modellgröße.
13. **Modellrevisionen und Quantisierungen können sich unterscheiden.** Keine pauschalen Größenangaben ohne exakte Modell-ID übernehmen.
14. **Native Crash-Traces sind durch Android-Sandbox/Debugrechte begrenzt.** Diagnose muss diese Grenzen offen anzeigen.
15. **Die alte TTS-Abhängigkeit kann noch in Settings, Tests und vielen J.A.R.V.I.S.-Aufrufen verwendet werden.** Vor Entfernen der Pakete alle Aufrufer und Einstellungen kartieren.
16. **Die ungesicherten 10-Dateien-Änderungen sind nur teilweise wiederhergestellt.** Keine Datei aus dem Upload blind überschreiben; zuerst vollständigen Diff sichern und integrieren.
17. **PR #16/#17 und Branch-Basen können auseinanderlaufen.** Vor jedem Commit oder PR die aktuelle GitHub-Referenz und den tatsächlichen Branch vergleichen.
18. **Ein späterer PC-Server darf keine Abhängigkeit erzeugen.** Die lokale Funktion muss immer erhalten bleiben und offline testbar sein.
19. **Keine Kosten durch vermeintliche Ersatzlösungen auslösen.** Modelle/Provider erst nach transparenter Kosten- und Lizenzprüfung aktivieren.
20. **Wärme und Akkubelastung sind Teil der Stabilität.** Lange Inferenz-/Audiotests müssen Temperatur und Thermal Throttling berücksichtigen.

---

## 11. Empfohlene Umsetzungsreihenfolge

### P0 – Arbeitsstand sichern und Repository konsolidieren
- [ ] Alle 10 Agenten-Änderungen wiederherstellen oder eindeutig als nicht verfügbar markieren.
- [ ] Den Upload von `OnDeviceAiManager.kt` mit der GitHub-Datei strukturiert vergleichen.
- [ ] Branch-/PR-Zuordnung und Head-SHAs dokumentieren.
- [ ] Keine Änderungen in `master`, keine PR mergen.
- [ ] Vollständige Sicherung vor jeder strukturellen Änderung.

### P1 – Bestandsaufnahme der KI-Komponenten
- [ ] Alle KI-, Runtime-, STT-, Audio- und TTS-Verwendungen im gesamten Repository inventarisieren.
- [ ] Datenflussdiagramm und Kanal-/Schnittstellenmatrix erstellen.
- [ ] Doppelte Model-Manager, parallele Engine-Initialisierung und separate KI-Pfade identifizieren.
- [ ] Capability-Felder für Text, Bild, Audioeingabe und Audioausgabe entkoppeln.

### P2 – Advanced Diagnostics / Observability
- [ ] Einheitliche Request-/Trace-ID einführen.
- [ ] Runtime-Statusmaschine korrekt implementieren; keine pauschalen Erfolgswerte.
- [ ] Native Library Probe und Ladeergebnis korrekt abbilden.
- [ ] Breadcrumbs synchron und datensparsam an kritischen Übergängen speichern.
- [ ] Android ProcessExitInfo und zugängliche Crash-Traces integrieren.
- [ ] Diagnoseexport lokal, redigiert und auf Nutzeraktion.

### P3 – Native Absturzursache finden
- [ ] Crash reproduzierbar auslösen und Trace sichern.
- [ ] Modellinitialisierung und Inferenz in getrennten Testschritten ausführen.
- [ ] CPU/GPU/Runtime-Varianten kontrolliert vergleichen.
- [ ] Fehlerursache mit Datei, Funktion, Bibliothek und Logbeleg dokumentieren.
- [ ] Erst nach Ursache gezielte Korrektur umsetzen.

### P4 – Android-Runtime-Auswahl
- [ ] Kandidaten auf Basis aktueller Android-Unterstützung prüfen.
- [ ] Dasselbe Testprotokoll auf S25 und Tablet ausführen.
- [ ] Ein Runtime-/Modellprofil je Gerät festlegen.
- [ ] Kein automatischer Download; klare Speicher- und Freigabeprüfung.

### P5 – Eine funktionierende lokale Text-KI
- [ ] Modell wird wirklich initialisiert.
- [ ] Modellzustand zeigt korrekt `loaded`.
- [ ] Inferenz erzeugt echte Tokens.
- [ ] Deutsche Antwort wird sichtbar ausgegeben.
- [ ] Zehn aufeinanderfolgende Nachrichten ohne App-Absturz.
- [ ] Dieselbe zentrale KI läuft über Chat, Agent und J.A.R.V.I.S.
- [ ] Kein Cloud- oder PC-Fallback.

### P6 – Lokale Sprach-/Audioeingabe
- [ ] SpeechRecognizer offline testen.
- [ ] STT und direkte Modell-Audioeingabe getrennt testen.
- [ ] Deutsch und Audioformat/Locale nachweisen.
- [ ] Ergebnisse im Trace sichtbar machen.

### P7 – Lokale neuronale Audioausgabe
- [ ] Modelle/Runtimes für lokale deutsche Sprachgenerierung vergleichen.
- [ ] Prototyp auf S25 und Tablet.
- [ ] Streaming, Unterbrechung, Request-ID und Audio-Playback integrieren.
- [ ] Edge-TTS-Remoteweg deaktivieren/entfernen.
- [ ] `flutter_tts` erst nach vollständiger Migration entfernen.
- [ ] Kein stiller Ersatzdienst.

### P8 – Vollständiger Geräte-Abnahmetest
- [ ] S25: Chat, Agent, J.A.R.V.I.S., STT, Audioverstehen, lokale Sprachausgabe.
- [ ] Tablet: dieselbe Testreihe mit eigenem Geräteprofil.
- [ ] Flugmodus-Test nach Installation der Modelle und Sprachpakete.
- [ ] Temperatur, RAM-Spitze, Startlatenz, Tokens/s und Audiolatenz erfassen.
- [ ] Fehler-/Abbruchtests, App-Neustart und Modell-Neuladen prüfen.

---

## 12. Abnahmekriterien – was als echter Erfolg zählt

| Bereich | Erfolg ist erst erreicht, wenn … |
|---|---|
| Runtime | die konkrete Runtime-Bibliothek nachweislich geladen ist. |
| Modell | die echte Modellinitialisierung abgeschlossen ist und Status `loaded` stimmt. |
| Inferenz | echte Antwort-Tokens auf dem Gerät erzeugt wurden. |
| Deutsch | eine sinnvolle deutsche Antwort sichtbar erzeugt wurde. |
| Chat | wiederholte Chat-Anfragen stabil funktionieren. |
| Agent | normale Fragen und definierte Agent-Aufgaben denselben lokalen KI-Service verwenden. |
| J.A.R.V.I.S. | Sprach-/Textinteraktion denselben zentralen KI-Service nutzt. |
| STT | Spracheingabe nachweislich offline auf dem Gerät funktioniert. |
| Audioverstehen | das Modell die Audioeingabe lokal verarbeitet und eine Antwort erzeugt. |
| Audioausgabe | ein lokales Sprachgenerierungsmodell tatsächlich Audiodaten erzeugt und abspielt. |
| Diagnose | jeder Schritt bis zur Modell-/Runtime-/Audio-Komponente zurückverfolgbar ist. |
| Crash | Fehlerphase und zugänglicher nativer Trace vorhanden sind oder Zugriffsgrenze klar angezeigt wird. |
| S25 und Tablet | beide Geräte unabhängig von PC und Internet die vereinbarten Tests bestehen. |

Jeder Bericht muss unterscheiden zwischen:

- **implementiert**
- **statisch geprüft**
- **automatisiert getestet (Mock)**
- **auf Emulator getestet**
- **auf echtem Gerät getestet**
- **mit echter lokaler Inferenz nachgewiesen**

---

## 13. Arbeitsregeln für die nächsten Schritte

- Kein Cursor-Agent, Bibo oder GrokBot als Voraussetzung.
- Änderungen direkt und nachvollziehbar im Repository sichern.
- Vor jedem Commit Branch und erwarteten Head-SHA prüfen.
- Kleine, überprüfbare Commits statt großer unklarer Umbauten.
- Keine PR mergen und `master` nicht verändern.
- Keine neuen Modell-Downloads ohne Freigabe.
- Kein PC-/Cloud-Fallback im Kernbetrieb.
- Keine KI-/TTS-/Runtime-Erfolge aus Mock-Tests ableiten.
- Bei jeder Komponente zuerst Vertrag, Eingabe, Ausgabe, Fehlerzustände und Diagnose definieren.
- Erst einen Kanal nach dem anderen stabilisieren; anschließend integrieren und end-to-end testen.
- Bei Problemen keine weitere Funktion darüberbauen, bevor die untere Schicht nachvollziehbar funktioniert.

---

## 14. Nächster konkreter Arbeitsschritt

Als nächstes ist **keine weitere Modellintegration** zu beginnen. Zuerst muss eine vollständige technische Landkarte des aktuellen KI-Systems erstellt werden:

1. alle KI- und Sprachdateien/Services inventarisieren;
2. alle Aufrufer und MethodChannels erfassen;
3. Chat-, Agent- und J.A.R.V.I.S.-Pfade zu einem gemeinsamen Datenfluss verbinden;
4. Runtime- und Modellstatus auf tatsächliche Zustände zurückführen;
5. STT, Modell-Audioeingabe und lokale Audioausgabe getrennt kartieren;
6. nicht gesicherte Agentenänderungen sichern und mit dem GitHub-Stand abgleichen.

Erst auf Basis dieser Landkarte wird die Umsetzung in kleine, einzeln testbare Arbeitspakete aufgeteilt.

**Leitsatz:** J.A.R.V.I.S. soll nicht nur KI-Funktionen besitzen. Wir müssen jederzeit sehen können, welches Modell über welche Runtime welche Eingabe verarbeitet, welche Ausgabe erzeugt und an welcher Stelle ein Fehler aufgetreten ist. Jeder Kanal muss einzeln prüfbar, austauschbar und nachvollziehbar bleiben.
