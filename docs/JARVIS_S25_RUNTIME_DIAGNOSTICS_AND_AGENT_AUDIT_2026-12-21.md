# J.A.R.V.I.S. – S25 Runtime-Diagnose, LiteRT-LM-Fehleranalyse und Android-Agenten-Audit

**Stand:** 21.12.2026  
**Zielgerät:** Samsung Galaxy S25 SM-S931B, Android 17 / API 37 (Geräteangaben aus dem JARVIS-Diagnosebericht)  
**JARVIS-Basiscommit:** `c97e5a4fadcd17b9a8a4afe57d6244095ca3588a`  
**Arbeitsbranch:** `assistant/runtime-diagnostics-repair-20261221`  
**Zweck:** Den erweiterten Diagnosebericht anhand der aktuellen Originalquellen präzisieren, bekannte Fehler von behobenen Fehlern unterscheiden und konkrete nächste Prüfungen für JARVIS festlegen.

---

## 1. Executive Summary

Das Hauptproblem von J.A.R.V.I.S. ist zum jetzigen Stand weiterhin nicht die Modellbeschaffung, sondern der fehlende reproduzierbare Nachweis einer erfolgreichen lokalen Inferenz auf dem echten Galaxy S25. Laut dem vorliegenden Gerätediagnosebericht ist `smollm2_360m` mit 373.719.040 Bytes installiert und integritätsgeprüft, wird aber nicht als geladen ausgewiesen. Der Zustand ist `idle`, während der letzte protokollierte Schritt `manager_attached` lautet und wiederholte native Prozessabbrüche als `CRASH_NATIVE` / `CRASH` angezeigt werden.

Der bisherige CI-Erfolg – 162 Flutter-Tests und eine gebaute Preview-APK – beweist weder das Laden der LiteRT-LM-Native-Libraries noch den Aufbau einer Engine, eine Modellinitialisierung oder auch nur ein einziges echtes Antworttoken auf dem S25.

Drei neue Erkenntnisse ändern die konkrete Diagnoseplanung:

1. **LiteRT-LM ist am 21.12.2026 bereits bei v0.21.0.** Die im vorliegenden Bericht genannte Pocket-LLM-Version 0.19.1 ist ein nachgewiesener App-Integrationsstand, nicht mehr die neueste Upstream-Runtime-Version. Pocket LLM v1.7.1 nennt ausdrücklich LiteRT-LM 0.19.1; daraus folgt nicht, dass JARVIS blind auf 0.21.0 springen sollte. Wir müssen die aktuelle Version als kontrollierten Vergleich testen.
2. **Einige genannte LiteRT-Fehler sind historisch, inzwischen behoben oder mit konkretem Workaround dokumentiert.** Besonders Issue #1860 wurde mit v0.20.0 auf einem Pixel 8 Pro erfolgreich nachgetestet, nachdem die Manifest-Einträge für native Systembibliotheken ergänzt wurden. Das Issue wurde am 20.12.2026 geschlossen. Es bleibt ein wichtiges Integrationsrisiko, ist aber kein Beleg dafür, dass der aktuelle Release denselben Fehler unverändert aufweist.
3. **Pocket LLM liefert nicht nur eine Idee, sondern eine konkrete, getestete Recovery-Implementierung.** Der Code persistiert einen Modellladeversuch vor dem Start, erkennt einen unterbrochenen nativen Ladevorgang, unterbindet den automatischen Wiederholungsversuch für dasselbe Modell, führt den Benutzer in eine Recovery-Auswahl und bewahrt die Chats. Er reduziert außerdem den Kontext nach einem erkannten Native-Crash.

Die nächste JARVIS-Änderung sollte deshalb noch keine große Runtime-Migration sein. Zuerst müssen wir die genaue Crash-Grenze beweisen, den Ladepfad mit einer persistenten Recovery absichern und einen isolierten LiteRT-LM-Test mit einer modernen, dokumentierten Konfiguration durchführen. Erst danach wird anhand desselben Testharness entschieden, ob LiteRT-LM, llama.cpp, MNN oder GenieX die beste Runtime ist.

---

## 2. Belegklassen und Grenzen

| Belegklasse | Was damit gemeint ist |
|---|---|
| A – offizielle Plattform-/Herstellerquelle | Android-/Google-/Qualcomm-/Samsung-Dokumentation oder offizielle Release-Information |
| B – konkreter physischer Gerätetest | Ein Projekt veröffentlicht einen Test mit benanntem Gerät, Modell, Runtime und Backend |
| C – Quellcode-/Testbeleg | Tatsächliche Implementierung, Testklasse, Manifest oder Buildkonfiguration liegt vor |
| D – Entwickler-/Community-Bericht | Selbstauskunft, README-Angabe oder Reddit-Erfahrung; nicht unabhängig reproduziert |
| E – JARVIS-Gerätetest offen | Muss auf unserem S25 oder Tablet selbst getestet werden |

Ein erfolgreicher Gradle-/Flutter-Build, ein Unit-Test mit Mock-MethodChannels oder ein UI-Screenshot ist kein Nachweis echter lokaler Inferenz. Auch ein grüner Modell-Downloadstatus beweist nur, dass eine Datei vorhanden bzw. gehasht wurde – nicht, dass die Runtime sie laden oder damit Tokens erzeugen konnte.

Die Gerätewerte in Abschnitt 3 stammen aus dem bereitgestellten Diagnosebericht und den darin beschriebenen Screenshots. Sie wurden in diesem Audit nicht durch eine neue S25-Verbindung oder ein neues Geräteprotokoll erhoben.

---

## 3. Konsolidierter JARVIS-Ausgangsstand

### 3.1 Repository und Upstream

GitHub bestätigt, dass `dennisaga91-cyber/Jarvis` ein Fork von `AbuZar-Ansarii/Jarvis` ist. Die API weist den Upstream ausdrücklich als `parent` und `source` aus. Die strukturelle Nähe ist damit keine bloße Code-Ähnlichkeit, sondern eine bestätigte Fork-Beziehung.

Quellen:
- https://github.com/dennisaga91-cyber/Jarvis
- https://github.com/AbuZar-Ansarii/Jarvis

Der Upstream-README beschreibt OpenAI-kompatible Modellprovider, Ollama als lokalen Endpunkt und Cloudprovider sowie Edge Neural TTS und `flutter_tts` als lokale Fallback-Ausgabe. Diese Ausgangslage erklärt die geerbte Architektur, sie beweist aber keine native, in die JARVIS-App eingebettete LLM-Runtime.

Der JARVIS-Ausgangscommit `c97e5a4fadcd17b9a8a4afe57d6244095ca3588a` verwendet im Android-Manager LiteRT-LM. MNN ist in diesem Commit nicht integriert (`mnnIntegrated = false`).

### 3.2 Build- und Arbeitsstand

Der zuletzt verifizierte erfolgreiche Android-Preview-Workflow ist:
- Run: `50774431633`
- Commit: `c97e5a4fadcd17b9a8a4afe57d6244095ca3588a`
- Branch: `feature/modular-studio-integration-preview`
- 162 Flutter-Tests bestanden
- Release-Preview-APK erstellt, ca. 133,3 MB
- Artifact: `Jarvis-Android-Preview-179`, ID `17424944939`

Die Tests mocken native MethodChannels. Die CI belegt damit Flutter-/Build-Funktion, aber keine native Modellinitialisierung oder Inferenz auf dem S25.

Die Draft-PRs #16 und #17 bleiben unverändert. Die Stabilisierungsarbeit liegt auf dem isolierten Branch `assistant/runtime-diagnostics-repair-20261221`. `master` wurde im bisherigen Arbeitsgang nicht geändert.

Der Cursor-/Bibo-Arbeitsstand mit zehn geänderten Dateien und etwa +537/-17 Zeilen bleibt ein separater, nicht vollständig gesicherter Arbeitsstand. Nur `OnDeviceAiManager.kt` wurde als neuere Datei separat bereitgestellt. Sie darf nicht ungeprüft über die GitHub-Version geschrieben werden. Die übrigen neun Dateien sind nicht als integrierter Commit nachgewiesen.

### 3.3 Vom Diagnosebericht gemeldete S25-Daten

| Merkmal | Gemeldeter Snapshot | Aussage |
|---|---:|---|
| Modell | `smollm2_360m`, 373.719.040 Bytes | Datei liegt auf dem Gerät |
| Modellstatus | `idle`, `modelLoaded = false` | Kein bestätigter Engine-/Modellladeerfolg |
| Letzte Phase | `manager_attached` | Messenger-/Manager-Anbindung; kein Modellnachweis |
| RAM gesamt | ca. 11.113 MB | Snapshot des Geräts |
| freier RAM | ca. 3.214 MB (UI ca. 3.186 MB) | Momentaufnahme, keine zugesicherte Model-Load-Kapazität |
| Speicher frei | ca. 19 GB | Downloadspeicher, nicht Laufzeit-RAM |
| Akku / Temperatur | ca. 50–51 %, 38,2–39,2 °C | Bereits erhöhte thermische Ausgangslast |
| Prozess-RSS | ca. 445–530 MiB | Momentaufnahme, kein Peak-RAM des Modells |
| native Exit-Zustände | `CRASH_NATIVE` und `CRASH` | Prozessabbruch, noch keine Einzelursache |
| letzter Flutter-Fehler | `null` | Kein Flutter-Fehler protokolliert; schließt native Fehler nicht aus |

**Wichtig:** 374 MB Modelldatei und 445–530 MiB Prozess-RSS dürfen nicht als ein und dieselbe Speichergröße interpretiert werden. Der Modellfile-Speicherplatz auf Flash, der native Heap, gemappte Gewichte, PSS und RSS sind unterschiedliche Messwerte. Für den nächsten Versuch müssen wir den Prozess vor/nach Load und während Inferenz messen, idealerweise mit Peak-/Samplingwerten statt nur einem Zeitpunktssnapshot.

### 3.4 Android-/Chip-Identität korrigieren

Samsung bestätigt für das normale Galaxy S25 SM-S931B den Prozessor **Snapdragon 8 Elite for Galaxy / SM8750**. Dasselbe SM8750 führt Samsung auch für das S25 Ultra SM-S938B auf.

In LiteRT-LM Issue #2020 steht in der Problemüberschrift bzw. Umgebung hingegen `SM8850` für das als Galaxy S25 Ultra bezeichnete Gerät. Das passt nicht zu Samsungs offizieller Gerätezuordnung. Für diesen Issue ist die gemeldete Gerätebezeichnung daher mit einem SoC-Kennungsfehler behaftet; der Fehlerbericht bleibt als LiteRT-LM-/QNN-NPU-Fehlerbild interessant, darf aber nicht mit falschen Chipdaten auf unser S25 übertragen werden.

Quellen:
- https://www.samsung.com/de/support/mobile-devices/what-are-the-differences-between-the-galaxy-s25-ultra-s25-plus-and-s25/
- https://www.qualcomm.com/smartphones/device-finder/samsung-galaxy-s250
- https://github.com/google-ai-edge/LiteRT-LM/issues/2020

---

## 4. LiteRT-LM-Fehlerbilder: Originalissue, Status und JARVIS-Relevanz

### 4.1 Issue #3891 – 16-KB-Alignment und GNU_RELRO

**Issue:** https://github.com/google-ai-edge/LiteRT-LM/issues/3891  
**Erstellt:** 08.10.2026  
**Geschlossen:** 09.10.2026

Die kurze Issue-Beschreibung begann mit `libGemmaModelConstraintProvider.so`. In den Maintainer-Kommentaren wurde der Umfang präzisiert: Betroffen waren zusätzlich die beiden TopK-Sampler, `liblitertlm_jni.so` und `libwebgpu_dawn.so`. Die GPU-Accelerator-Libraries `libLiteRtGpuAccelerator.so`, `libLiteRtOpenClAccelerator.so` und `libLiteRtWebGpuAccelerator.so` bestanden laut Maintainer bereits den Alignment-Pfad.

Die betroffenen Bibliotheken hatten zwar 16-KB-`PT_LOAD`-Alignment (`p_align = 0x4000`), waren aber mit dem Standard-`common-page-size` von 4 KB gelinkt. Dadurch war GNU_RELRO nicht auf einer 16-KB-Grenze gepolstert. Der Maintainer nannte als Fix für die betroffenen Android-Libraries:

```text
-Wl,-z,max-page-size=16384
-Wl,-z,common-page-size=16384
```

Der gleiche Fix sollte in der Prebuilt-Pipeline für Android Shared Libraries angewendet werden.

**JARVIS-Relevanz:**
- Das Problem ist real und für die Release-Kompatibilität relevant.
- Das Issue beweist nicht, dass unser aktuell installiertes S25-Modell deshalb abstürzt.
- Android 17/API 37 ist nicht automatisch der Nachweis, dass das konkrete Gerät mit 16-KB-Seitengröße bootet.
- Wir müssen die Seitengröße auf dem Gerät erfassen und die in unserer tatsächlich gebauten APK enthaltenen `.so`-Dateien auf ELF-Segment- und GNU_RELRO-Alignment prüfen.
- Der Test muss alle gebündelten nativen Bibliotheken einschließen, nicht nur `liblitertlm_jni.so`.

### 4.2 Google-Play-Frist 16 KB

Die Frist vom **1. Februar 2027** ist korrekt. Die offizielle Android-Dokumentation sagt, dass Apps, die API 35 oder höher targeten, auf 64-Bit-Geräten 16-KB-Page-Size-Unterstützung benötigen und ab diesem Datum keine inkompatiblen Updates mehr veröffentlicht werden können.

Quelle:
https://developer.android.com/guide/practices/page-sizes

**Abgrenzung:** Dies ist eine Kompatibilitäts- und Release-Anforderung. Ein 16-KB-Alignment-Defekt in einer Native Library ist nicht automatisch die Ursache für den aktuell beobachteten Absturz auf einem Gerät, dessen reale Seitengröße noch nicht erhoben wurde. Die Diagnose muss deshalb:
1. Page Size auf dem S25 protokollieren;
2. ELF-Alignment der APK-Libraries prüfen;
3. GNU_RELRO-Grenzen prüfen;
4. getrennt davon den LiteRT-LM-Load-/Inference-Crash lokalisieren.

### 4.3 Issue #3135 – fehlende OpenCL-TopK-Sampler-Symbole in v0.15.0

**Issue:** https://github.com/google-ai-edge/LiteRT-LM/issues/3135

Der v0.15.0-Prebuilt-Sampler exportierte nicht alle Symbole, die der Sampler-Loader erwartete. Dies führte zu einem fehlenden GPU-Sampler und auf bestimmten Android-/Windows-Integrationen zu Performanceverlusten bzw. zu einem fehlschlagenden GPU-Pfad. Ein Android-Beitrag vom 05.09.2026 berichtet, dass die offiziell veröffentlichte v0.16.0-Variante die Symbole bereits enthielt und auf einem Moto G100 mit Adreno 650 funktionierte. Das Issue wurde später unter anderem für Windows mit v0.17.0 als behoben bestätigt.

**Einordnung:** Historisches Versionsregressionsbeispiel. Es ist kein Beweis, dass v0.21.0 denselben Fehler hat. Für JARVIS bedeutet es: nie allein aus `Engine.initialize()` oder einem Statusflag ableiten, dass ein angeforderter GPU-Pfad bis zur echten Token-Generierung funktioniert.

### 4.4 Issue #1860 – GPU-Backend konstruiert erfolgreich, aber OpenCL-Pfad fällt später aus

**Issue:** https://github.com/google-ai-edge/LiteRT-LM/issues/1860

Ursprünglicher Bericht:
- Pixel 8 Pro / Tensor G3 / Android 15
- LiteRT-LM 0.10.0
- `Backend.GPU()` ließ sich konstruieren und initialisieren
- echte Inferenz schlug später mit „Can not find OpenCL library“ fehl

Die Kommentare lieferten zwei relevante Details:
1. Android muss die nativen Systembibliotheken gegebenenfalls explizit in der Manifest-`<application>`-Sektion anfordern:

```xml
<uses-native-library android:name="libvndksupport.so" android:required="false"/>
<uses-native-library android:name="libOpenCL.so" android:required="false"/>
```

2. Der Maintainer testete am **01.12.2026** LiteRT-LM **v0.20.0** auf demselben Pixel-8-Pro-Gerät mit Gemma 4 E2B. Mit den Manifest-Einträgen wurde der GPU-Pfad über OpenCL erfolgreich initialisiert und die erste Nachricht beantwortet. Das Issue wurde am **20.12.2026** geschlossen.

**JARVIS-Relevanz:**
- Die Manifest-Einträge sind in JARVIS gezielt zu prüfen.
- Der historische Fehler darf nicht als aktuell offenes v0.21-Problem dargestellt werden.
- Ein positives GPU-`initialize()` reicht trotzdem nicht: erster Inferenzaufruf und echte Antworttoken müssen bestätigt werden.
- Das Gerät im Issue ist Tensor G3 und nicht das Snapdragon-8-Elite-S25. Das Ergebnis ist ein Integrationsmuster, keine S25-Freigabe.

### 4.5 Issue #2020 – NPU-/QNN-Initialisierung und nativeLibraryDir

**Issue:** https://github.com/google-ai-edge/LiteRT-LM/issues/2020

Der Issue beschreibt einen SIGABRT bei `Backend.NPU()` im LiteRT-LM 0.10.2-/QNN-2.45.0-Umfeld auf einem als S25 Ultra gemeldeten Gerät. Der Stacktrace zeigt einen Fehler beim Laden bzw. Finden der Qualcomm-Dispatch-Library. Ein Maintainer-Kommentar vom 21.04.2026 nennt für die Kotlin-API die explizite Angabe:

```kotlin
Backend.NPU(
    nativeLibraryDir = context.applicationInfo.nativeLibraryDir
)
```

**Einordnung:**
- Der Hinweis ist relevant, falls wir NPU in JARVIS testen.
- NPU darf nicht vor einer sauberen CPU-/GPU-Baseline aktiviert werden.
- Das Issue ist ein älterer Runtime-/QNN-Stand; nicht als Fehlerbeweis für LiteRT-LM v0.21 übernehmen.
- Der SoC-Code `SM8850` im Issue passt nicht zu Samsungs offizieller S25-Ultra-Zuordnung `SM8750`; dies ist im Quellbericht als inkonsistente Geräteangabe zu markieren.

### 4.6 Issue #3986 – externe TFLiteWeights und OpenCL-SIGSEGV

**Issue:** https://github.com/google-ai-edge/LiteRT-LM/issues/3986

Der Bericht vom 15.10.2026 beschreibt ein reproduziertes GPU-SIGSEGV beim Laden eines `.litertlm`-Modells mit extern ausgelagertem `TFLiteWeights`-Abschnitt auf einem Pixel 8a mit Mali-GPU. Der gleiche Modellinhalt funktionierte inline und im damaligen Main-Branch; v0.18.0 und v0.18.1 hatten die Regression. Der Reporter dokumentierte außerdem, dass die zugehörigen Prebuilt-Libraries entscheidend waren.

**JARVIS-Relevanz:** Das ist kein unmittelbarer S25-Beleg, zeigt aber, wie eng Engine-Revision, Modellcontainer und Prebuilt-Native-Libraries zusammenhängen. Modellhash allein reicht nicht: Der Runtime-Build und die exakte Modellcontainerstruktur müssen in die Testidentität.

### 4.7 Issue #1859 – Tool-Calling-Native-Crash auf CPU

**Issue:** https://github.com/google-ai-edge/LiteRT-LM/issues/1859

Der Bericht vom 05.04.2026 beschreibt einen CPU-SIGSEGV in `nativeSendMessage` mit FunctionGemma 270M und einer `ConversationConfig` mit Tools auf einem Pixel 8 Pro. Reiner Textchat funktionierte in der beschriebenen Konstellation, während die Variante mit Tools crashte. Das Issue wurde mangels weiterer Rückmeldung geschlossen.

**Einordnung:** Das ist ein spezielles FunctionGemma-/Toolcalling-Fehlerbild auf LiteRT-LM 0.10.0. Es beweist nicht, dass SmolLM2 360M im normalen CPU-Textchat auf unserem S25 denselben Fehler auslöst. Es begründet aber einen getrennten Test für:
- Plain chat ohne Tools;
- denselben Modell-/Runtime-Stand mit Tools;
- unterstützte Tool-Modelle versus nicht für Tools trainierte Modelle.

---

## 5. Aktuelle LiteRT-LM-Version und Integrationshinweise

Das offizielle LiteRT-LM-Repository führt am 21.12.2026 **v0.21.0** als neuestes Release (veröffentlicht am 17.12.2026). Es enthält unter anderem API-Änderungen an der Backend-Auswahl, neue Modelle und GPU-Speicherverbesserungen für bestimmte Gemma-4-Modelle.

Quelle:
https://github.com/google-ai-edge/LiteRT-LM/releases

Die offizielle Kotlin-Anleitung auf dem v0.21.0-Tag enthält zwei besonders relevante Hinweise:
- Für den Android-GPU-Pfad sind die `uses-native-library`-Einträge für `libvndksupport.so` und `libOpenCL.so` einzutragen.
- Für NPU ist `context.applicationInfo.nativeLibraryDir` als `nativeLibraryDir` anzugeben.

Quelle:
https://github.com/google-ai-edge/LiteRT-LM/blob/v0.21.0/docs/api/kotlin/getting_started.md

**Kotlin-Metadaten:** Die aktuelle Anleitung erwähnt ausdrücklich Kotlin-Metadaten 2.4.0 für bestimmte frühere LiteRT-LM-Releases (0.17.0, 0.17.1, 0.18.0 und 0.18.1). Die pauschale Aussage „LiteRT-LM braucht Kotlin 2.2.0+ wegen Kotlin-2.3-Metadaten“ ist für die aktuellen Releases zu grob und zeitlich nicht präzise genug. Die JARVIS-Abhängigkeit muss gegen die konkrete verwendete AAR-Version und deren Metadaten geprüft werden, statt pauschal einen Kotlin-Minimalstand aus einem älteren Integrationshinweis zu übernehmen.

**Wichtig:** Pocket LLM v1.7.1 nennt LiteRT-LM 0.19.1. Das ist ein realer, konkreter App-Integrationsstand mit umfangreichen Recovery-Mechanismen. Die dortige Version ist aber nicht identisch mit der am 21.12.2026 neuesten Upstream-Version v0.21.0. Daher sollten wir beides unterscheiden:
- Pocket LLM als Code- und Recovery-Vorbild;
- LiteRT-LM v0.21.0 als aktueller Upstream-Kandidat für einen separaten Smoke-Test.

---

## 6. Native Absturzanalyse auf Android 17

### 6.1 ApplicationExitInfo ist nicht grundsätzlich auf ANR beschränkt

Die Android-API `ApplicationExitInfo.getTraceInputStream()` existiert seit API 30. Laut offizieller Referenz werden seit API 31 auch Tombstone-Traces für `REASON_CRASH_NATIVE` über einen InputStream bereitgestellt. Das Format ist ein Protobuf. Der Stream kann trotzdem `null` sein, weil die Traces in einem globalen zirkulären Puffer liegen und ältere Traces überschrieben werden können.

Quelle:
https://developer.android.com/reference/android/app/ApplicationExitInfo#getTraceInputStream()

Daraus folgt:
- JARVIS soll `getTraceInputStream()` bei `REASON_CRASH_NATIVE` tatsächlich aufrufen.
- Wenn ein Stream vorhanden ist, soll er begrenzt gelesen, geparst und redigiert exportiert werden.
- Wenn er fehlt oder nicht gelesen werden kann, soll der Bericht klar „Trace nicht verfügbar“ ausweisen.
- Die Oberfläche darf nicht behaupten, dass native Backtraces auf einem normalen Gerät generell unmöglich seien.

### 6.2 Was der Diagnosebericht mindestens sichern muss

Vor jedem kritischen nativen Übergang:
- `traceId` / `requestId`;
- `modelId`, Modellformat, Modellrevision und SHA-256;
- Runtime- und AAR-Version;
- Backend und Backendparameter;
- Beginn des Schrittes mit synchron persistiertem Zeitstempel;
- Prozessname, PID, ABI, Android-Build und Seitengröße;
- letzter sicher abgeschlossener Schritt.

Nach dem nächsten Start:
- historische Exit-Informationen für das Paket abrufen;
- `REASON_CRASH_NATIVE`, `REASON_LOW_MEMORY`, ANR, Signalstatus und RSS/PSS zuordnen;
- Trace-Stream, falls vorhanden, auslesen;
- den letzten laufenden Pre-Load-/Inference-Marker mit dem Exit-Zeitpunkt verknüpfen.

### 6.3 Synchroner Pre-Load-Marker und Recovery-Status

Die Beobachtung aus dem Bericht ist richtig: ein asynchrones `SharedPreferences.apply()` kann unmittelbar vor einem fatalen nativen Prozessabbruch ungeschriebene Marker verlieren. Die kritischen Marker müssen daher vor dem Aufruf synchron persistiert werden – beispielsweise mit `commit()` oder einem gleichwertig bestätigten atomaren Persistenzmechanismus.

**Ausführungshinweis:** Ein synchrones `commit()` darf nicht unkontrolliert auf dem Main Thread erfolgen. Die kritische Sequenz muss in einem Hintergrund-Executor laufen und erst fortfahren, wenn der Schreibvorgang erfolgreich abgeschlossen wurde.

JARVIS sollte die Zustände explizit führen:

```text
NOT_SELECTED
  -> FILE_VERIFIED
  -> PRECHECK_COMPLETE
  -> LOAD_STARTED
  -> ENGINE_INITIALIZED
  -> MODEL_READY
  -> FIRST_TOKEN_VERIFIED
  -> INFERENCE_READY

Any load-stage failure:
  -> LOAD_FAILED / INTERRUPTED
  -> RECOVERY_REQUIRED
```

`manager_attached` ist ein separater Transport-/Messengerstatus und darf nicht als Teil dieser Engine-/Modellstatusmaschine ausgegeben werden.

### 6.4 Recovery-Regel

Nach einem nativen Crash während des Ladevorgangs:
- dasselbe Modell nicht automatisch beim nächsten Start erneut laden;
- den vorherigen Ladeversuch als `INTERRUPTED` bzw. `FAILED_NATIVE` markieren;
- den Benutzer nicht zwingen, seine Chatverläufe zu löschen;
- Recovery anbieten: anderes Modell, Backend ändern, Modelldatei prüfen/löschen, manueller Retry oder ohne Modell starten;
- bei wiederholtem GPU-Crash nur den betroffenen Modell-/Runtime-/Backend-Fingerprint als unsicher markieren;
- keinen automatischen GPU->CPU->NPU->GPU-Retry-Zyklus ohne nachvollziehbare Nutzer- und Diagnoseentscheidung starten.

---

## 7. Pocket LLM: konkrete Recovery-Implementierung als Referenz

Repository:
https://github.com/dineshsoudagar/local-llms-on-android

GitHub-API-Stand zum 21.12.2026:
- MIT-Lizenz;
- 547 Stars zum Prüfzeitpunkt;
- letzte Source-Änderung 20.12.2026;
- README nennt v1.7.1 als APK-Release;
- v1.7.1 nennt LiteRT-LM 0.19.1.

### 7.1 Was am Quellcode wichtig ist

Die relevante Datei `ModelLoadRecovery.kt` implementiert:
- `ModelLoadRecord` mit `modelId`, Attempt-ID, Phase und Zeitstempel;
- `INITIALIZING`, `FAILED`, `READY`-/Abbruchzustände;
- Zuordnung des Prozessabbruchs zu `NATIVE_CRASH`, `LOW_MEMORY` oder `UNKNOWN`;
- `shouldAutoLoad(modelId)`, das bei einem fehlgeschlagenen Modell den automatischen Wiederholungsversuch blockiert;
- Speicherung in separaten Preferences;
- separate GPU-Unsicherheitsmarkierung pro Modell und Runtime-Identität;
- Zuordnung der historischen Android-Exit-Information zum Zeitpunkt des Modellladeversuchs.

Quellcode:
https://github.com/dineshsoudagar/local-llms-on-android/blob/main/pocket_llm_src/app/src/main/java/com/example/local_llm/ModelLoadRecovery.kt

Die Testdatei `ModelLoadCoordinatorTest.kt` prüft unter anderem:
- unterbrochene Initialisierung wird zum Fehler;
- automatischer Load für dasselbe Modell wird unterdrückt;
- ein anderes Modell kann weiterhin geladen werden;
- eine alte Attempt-ID darf einen neueren Modellversuch nicht versehentlich als erfolgreich markieren;
- manueller Abbruch und verspätete Fehler dürfen einen neuen Versuch nicht vergiften.

Test:
https://github.com/dineshsoudagar/local-llms-on-android/blob/main/pocket_llm_src/app/src/test/java/com/example/local_llm/ModelLoadCoordinatorTest.kt

### 7.2 Kontextgrenzen aus Pocket LLM

`ContextMemoryGuard.kt` markiert nicht nur die Modellinitialisierung, sondern auch High-Context-Generierungen. Bleibt ein Run-Marker nach einem nativen Abbruch stehen, kann die App den zuletzt verwendeten Kontextwert reduzieren. Der README-Stand nennt 8K als empfohlenen getesteten Ausgangswert und warnt vor höheren Kontexten, weil diese erheblich zusätzlichen nativen/GPU-Speicher benötigen.

Die README beschreibt einen Gemma-4-E2B-Native-Crash bei 20K Tokens auf einem getesteten Gerät. Das Gerät ist in dieser konkreten Aussage nicht als Galaxy S25 bezeichnet. Die 8K-Empfehlung ist deshalb ein konservativer Teststart, keine universelle Garantie und kein bestätigter S25-Maximalwert.

Quellen:
- https://github.com/dineshsoudagar/local-llms-on-android/blob/main/pocket_llm_src/app/src/main/java/com/example/local_llm/ContextMemoryGuard.kt
- https://github.com/dineshsoudagar/local-llms-on-android#context-length-setting
- https://github.com/dineshsoudagar/local-llms-on-android#safe-model-loading-and-recovery

### 7.3 Was wir übernehmen sollten und was nicht

**Übernehmen:**
- Pre-Load-Marker;
- Recovery nach Native-Crash;
- Schutz vor automatischer Wiederholung des gleichen Modells;
- Attempt-IDs gegen verspätete Callbacks;
- Kontextreduzierung nach einem Fehler;
- getrennte Kennzeichnung eines unsicheren GPU-Pfads.

**Nicht blind übernehmen:**
- automatische Backend-Fallbacks ohne sichtbare Statusmeldung;
- allgemeine Speicherheuristiken als harte Garantie;
- LiteRT-LM-0.19.1 als aktuelle Upstream-Version;
- Pocket-LLM-Modell- oder Kontextwerte als S25-Messwerte.

---

## 8. Audit der fünf zusätzlichen Android-Referenzprojekte

### 8.1 dineshsoudagar/local-llms-on-android – Pocket LLM

**Lizenz:** MIT.  
**Aktivität:** Source commit 20.12.2026.  
**Kern:** lokale LiteRT-/ONNX-/GGUF-Modelle, Dateiprüfung, Kontextbudget, Audio-/Bild-/Dokumenteingabe, Offline-Whisper-Diktat, LAN-Server.

**Besonders wertvoll:** ModelLoadRecovery, ContextMemoryGuard, getrennte Download-/Load-/Recovery-Zustände und echte Tests zu Recovery-Transitionen.

**Grenze:** Der README-Stand bezeichnet den nativen Agentenmodus mit Tools/Skills noch als kommende Funktion. Tool-Aufrufe über die LAN-API sind nicht dasselbe wie ein integrierter Android-System-Agent. Pocket LLM ist primär ein starker lokaler Modell-/Runtime-Client.

**Priorität für JARVIS:** Sehr hoch für Modellverwaltung, Load-Recovery und Kontextkontrolle.

### 8.2 its-hazratbilal/offline-ai-assistant

Repository:
https://github.com/its-hazratbilal/offline-ai-assistant

**Lizenz:** MIT.  
**Letzter nachgewiesener Source-Commit:** 17.08.2026.  
**Kern:** Kotlin, Jetpack Compose, MVVM, Room/DataStore, JNI und llama.cpp mit GGUF-Modellen. Das README nennt Modellwechsel ohne Neustart und eine Standard-System-Sprachaufnahme/-ausgabe.

**Stärke:** Gute Blaupause für einen zweiten Runtime-Adapter auf Basis von llama.cpp. Die Projektstruktur trennt UI, ChatViewModel, ModelSessionManager, ModelManager und LlamaCppEngine.

**Grenzen:**
- kein bestätigter Galaxy-S25-Benchmark;
- geringe Projektaktivität im Vergleich zu Pocket LLM;
- Android SpeechRecognizer und Android TextToSpeech belegen nicht automatisch Offline-Sprachdienste;
- die im README genannte Modellliste ist kein aktueller S25-Kompatibilitätsnachweis.

**Priorität für JARVIS:** Mittel – nützlich für den isolierten llama.cpp-Adapter, nicht als führende Produktarchitektur.

### 8.3 JMAN730/opendroid – OpenDroid

Repository:
https://github.com/JMAN730/opendroid

**Kern:** Kotlin/Compose, Agentenloop, Planer, Toolausführung, Accessibility, Action-Risk-Klassifizierung, Crash-Logging und Modellverwaltung. Der Code enthält außerdem Accessibility-Instrumentationstests, Crash-Recorder, AliasResolver und eine umfangreiche AgentLoop-Implementierung.

**Besonders wertvoll:**
- strukturierte Pläne und einzelne Plan-Schritte;
- Freigabe und Risiko-Klassifizierung;
- Re-Evaluierung nach Tool-Fehlern;
- Accessibility-Readiness- und Click-Accuracy-Instrumentation;
- Crash-Recorder und Redaction.

**Grenze:** Die README fordert die Konfiguration eines LLM-Providers und nennt unter anderem Ollama als Option. Das ist kein Beleg, dass eine komplette GGUF-/LiteRT-Runtime als lokale native Engine in der App gebündelt ist. Ollama-Endpunktunterstützung darf nicht mit eingebetteter lokaler Inferenz verwechselt werden. Der letzte Source-Commit des geprüften Main-Branches stammt vom 10.11.2026; die spätere Repository-Aktivitätsanzeige allein ist kein neuer Codecommit.

**Priorität für JARVIS:** Hoch für Agentenloop, Risikosteuerung, Crash-Logging und Accessibility-Tests; niedriger für die Auswahl der nativen LLM-Runtime.

### 8.4 outsidepro-arts/OAssist

Repository:
https://github.com/outsidepro-arts/OAssist

**Lizenz:** MIT.  
**Letzter nachgewiesener Source-Commit:** 16.12.2026.  
**Kern:** native Kotlin-/Compose-App, austauschbare Provider, Agentenloop, mehr als 50 Built-in-Tools, MCP, System-Assistant-Geste, Accessibility, TalkBack und mehrstufige Tool-Freigabe.

**Besonders wertvoll:**
- Integration als Android-Standardassistent über die System-Assistant-Aktion;
- getrennte Modi für Assistant, Chat und Share;
- strukturierte Tool-Registry;
- ApprovalGate und persistente Freigabepolitik;
- diagnostische Operation-IDs und Secret-Redaction;
- Accessibility-first und Rücksicht auf Screenreader.

**Grenze:** Die README listet OpenAI-kompatible APIs, Anthropic, Gemini und OpenCode als Provider. Das Manifest enthält INTERNET-Berechtigung. Das Projekt ist deshalb eine gute Android-Assistenten-/Tool-Architektur, aber kein Beleg einer vollständig lokalen LLM-Runtime. Die generische Aussage „55 On-Device-Tools“ sollte nicht als 55 offlinefähige KI-Tools oder als Nachweis eines lokal laufenden Modellgehirns missverstanden werden.

**Priorität für JARVIS:** Hoch für System-Assistant-Integration, Tool-/Permission-Gestaltung, Assistenz-/Chat-Trennung und Accessibility-Verhalten.

### 8.5 sannabotdev/sannabotapp – SannaBot

Repository:
https://github.com/sannabotdev/sannabotapp

**Kern:** React Native/TypeScript mit nativen Android-Modulen für Accessibility, Speech, TTS, Wake Word und Hintergrundaufgaben. Im Quellbaum liegen Agent-Loop, Tool Registry, Memory, Soul Store, Skill Store, Scheduler, Notification- und Accessibility-Subagents.

**Besonders wertvoll:** Architekturideen für erlernte Accessibility-Hinweise, Aufgabenjournal, Skill-Registry, langfristige Memory-Strukturen und Hintergrund-Subagents.

**Aktivitätsgrenze:** Die letzte nachgewiesene Main-Source-Revision ist vom 27.03.2026. Die spätere GitHub-Metadatenänderung vom Dezember ist kein Nachweis eines aktuellen Quellcode-Releases. Daher als Konzept-/Code-Referenz führen, nicht als aktuell besonders gepflegte Produktionsbasis.

**Priorität für JARVIS:** Mittel für Memory-/Skill-/Subagent-Konzepte, niedrig für Runtime-Auswahl.

---

## 9. Offline-Eingabe und lokale Audioausgabe

### 9.1 Android On-Device SpeechRecognizer

Android bietet ab API 31:
- `SpeechRecognizer.isOnDeviceRecognitionAvailable(context)`;
- `SpeechRecognizer.createOnDeviceSpeechRecognizer(context)`.

Quelle:
https://developer.android.com/reference/android/speech/SpeechRecognizer#createOnDeviceSpeechRecognizer(android.content.Context)

Das ist ein sinnvoller erster Offline-STT-Test auf dem S25. Aber der API-Aufruf allein beweist weder eine installierte deutsche Sprachdatei noch eine erfolgreiche Offline-Erkennung. JARVIS muss die Verfügbarkeit prüfen und anschließend eine Aufnahme mit aktiviertem Flugmodus, deaktiviertem WLAN/Mobilfunk und erzwungener deutscher Sprache testen.

Wenn dieser Pfad nicht zuverlässig funktioniert, folgt Sherpa-ONNX/Kroko Zipformer als separater lokaler STT-Adapter. Der bisherige allgemeine `SpeechRecognizer`-Pfad bleibt bis zum Offline-Nachweis als „Netzwerk-/Systemdienst nicht ausgeschlossen“ gekennzeichnet.

### 9.2 Direkte Audioeingabe in Gemma

`Content.AudioBytes` ist ein eigener Modellkanal und nicht identisch mit STT. Für jeden Versuch müssen Modell, Runtime und Audioformat zur API passen. Der vorliegende Diagnosebericht nennt WAV/PCM als erwartetes Eingabeformat. M4A/AAC/MP3 dürfen nicht ohne vorherige Dekodierung als Rohdaten weitergereicht werden.

Die Tests müssen unterscheiden:
- lokales STT -> Textprompt;
- Audio direkt an ein multimodales Modell;
- Textgenerierung;
- TTS-Audioausgabe.

### 9.3 Lokale neuronale Sprachausgabe

Die Entscheidung, Edge TTS nicht mehr als aktiven Produktionspfad zu verwenden, bleibt bestehen. Für die Übergangsphase:
- Textantwort bleibt jederzeit sichtbar;
- kein Online-TTS-Fallback;
- STT und Audioverständnis bleiben erhalten;
- lokale TTS wird separat aufgebaut und getestet;
- `flutter_tts` erst entfernen, wenn die Aufrufer vollständig auf einen eigenen SpeechOutput-Port umgestellt sind.

Piper/Sherpa-ONNX ist der erste ressourcenschonende Offline-Prototyp; Qwen3-TTS und andere größere neuronale Modelle bleiben Qualitätskandidaten, bis Latenz, Deutschqualität und RAM auf S25 und Tablet gemessen sind.

---

## 10. Korrigierte Diagnosehypothesen für `manager_attached`

Der Status `manager_attached` beweist ausschließlich, dass der Manager bzw. der MethodChannel an den Flutter-Messenger angebunden wurde. Er beweist weder:
- dass `litertlm_jni` erfolgreich geladen wurde;
- dass die Runtime einen Engine-Konstruktor aufgerufen hat;
- dass `Engine.initialize()` zurückkehrte;
- dass die Modelldatei gelesen bzw. gemappt wurde;
- dass eine Conversation erstellt wurde;
- dass ein erstes Token generiert wurde.

Der folgende Ladepfad muss granulare Marker erhalten:

```text
app_process_started
manager_created
method_channel_attached
preload_record_committed
runtime_library_load_started
runtime_library_load_succeeded
engine_constructor_started
engine_constructor_returned
engine_initialize_started
engine_initialize_returned
model_integrity_verified
model_file_opened
conversation_create_started
conversation_create_returned
first_inference_started
first_token_received
model_ready
```

Fehlende Marker nach `manager_attached` sind derzeit nicht automatisch Beleg dafür, dass die App exakt dort abgestürzt ist. Es kann bedeuten, dass der nachfolgende Code noch nicht aufgerufen wurde, dass der Marker nicht persistiert wurde oder dass der Prozess bereits vor dem Commit starb. Die neuen Marker müssen synchron und nach jedem Übergang mit Zeitstempel und Attempt-ID geschrieben werden.

### Hypothesen-Rangfolge für den nächsten Test

1. **Load-Pfad wird nicht ausgeführt oder erreicht den Engine-Aufruf nicht.** Das muss zuerst mit einem eindeutigen `runtime_library_load_started`- und `engine_initialize_started`-Marker geklärt werden.
2. **Native Library / Runtime-/AAR-Inkompatibilität.** Exakte Version, ABI, Library-Hashes und Systembibliotheken prüfen.
3. **Modellformat-/Datei-/Ladeproblem.** SHA-256, Dateigröße, Dateiformat und Runtime-Kompatibilität unabhängig prüfen.
4. **GPU-/NPU-Backendpfad.** Für den ersten reproduzierbaren Test explizit CPU erzwingen, nicht automatisch ein Accelerator-Backend wählen.
5. **Kontext-/Speicherproblem.** Start mit 4K/8K Kontext testen und RAM/PSS/Native Heap während Load und Inferenz aufzeichnen.
6. **Tool-Calling-Problem.** Erst Plain Chat erfolgreich nachweisen; Toolcalling danach separat prüfen.
7. **16-KB-Alignment.** Als eigener Release-/Native-Kompatibilitätstest prüfen, nicht ohne Seitengrößenmessung als Crash-Ursache annehmen.

---

## 11. Empfohlener konkreter S25-Testplan

### Phase A – Gerät und APK identifizieren

Vor jeder Inferenz:
- `Build.MODEL`, `Build.DEVICE`, `Build.HARDWARE`, SoC-/GPU-Informationen;
- ABI und tatsächlich gemessene Page Size;
- Android-/One-UI-Build;
- APK-SHA-256 und native Library-Liste;
- LiteRT-LM-AAR-Version und Hash der nativen Libraries;
- Modellhash, exakte Dateigröße und Containerformat;
- freier RAM, freier Speicher, Temperatur und Hintergrundlast.

### Phase B – Native Bibliotheken

1. Prüfen, ob alle für das gewählte Backend benötigten Libraries in der APK enthalten sind.
2. JNI-Bibliotheken vor dem Engine-Konstruktor isoliert laden.
3. Native Library Hash und Loadstatus protokollieren.
4. ELF-`PT_LOAD` und GNU_RELRO gegen 16 KB prüfen.
5. Android Manifest auf die dokumentierten `uses-native-library`-Einträge für GPU prüfen.
6. NPU erst nach funktionierendem CPU-Pfad und mit explizitem `nativeLibraryDir` untersuchen.

### Phase C – CPU-Smoke-Test

Erster Lauf:
- LiteRT-LM v0.21.0 isoliert als eigener Testbuild;
- `smollm2_360m` mit verifiziertem Model-Hash;
- Backend CPU explizit;
- Kontext zunächst 4K, dann 8K;
- Hintergrund-Executor, keine Initialisierung auf dem Main Thread;
- nur eine Engine und eine Conversation;
- einfacher Prompt: „Antworte ausschließlich mit dem Wort Hallo.“

Erfolg zählt erst, wenn:
1. `Engine.initialize()` erfolgreich zurückkehrt;
2. `createConversation()` erfolgreich zurückkehrt;
3. mindestens ein Token empfangen wird;
4. die Antwort abgeschlossen wird;
5. Conversation zuerst geschlossen und anschließend Engine freigegeben wird;
6. der zweite Prompt ohne erneutes Laden funktioniert.

### Phase D – Stabilität

- zehn einfache Plain-Chat-Turns;
- App in den Hintergrund und zurück;
- Bildschirm aus/an;
- Engine entladen und neu laden;
- App-Prozess gezielt beenden und neu starten;
- Crash-Recovery simulieren;
- Modell nach Crash nicht automatisch erneut laden;
- anschließend dieselbe Serie mit Tool-Calling-Modell separat ausführen.

### Phase E – Backend-Matrix

Erst nach CPU-Erfolg:
- GPU mit Manifest-Support;
- echte erste Inferenz nach GPU-Init;
- NPU mit explizitem `nativeLibraryDir`;
- CPU/GPU/NPU-Antworten auf deterministischen Referenzprompts vergleichen;
- Resultate gegen denselben Modell-/Runtime-/Device-Fingerprint protokollieren.

### Phase F – Kontext und Speicher

- 4K, 8K und anschließend schrittweise höher;
- nicht gleichzeitig zwei große Modelle laden;
- PSS, RSS, Native Heap, Java Heap und freien RAM vor/nach jeder Phase;
- thermischen Status und Laufzeit unter Dauerlast;
- bei Crash den letzten aktiven Kontext-/Modelmarker speichern.

---

## 12. Fehlende Berechtigungs- und UI-Kopplung

Der Bericht nennt einen Agent-Begrüßungsfehler, weil der Accessibility-Service als aktiviert, aber nicht verbunden erkannt wurde. Das ist eine Architekturkopplung, die aufgehoben werden muss.

Eine einfache Begrüßung oder eine normale textbasierte Frage benötigt keine Bildschirmsteuerung. Der Ablauf muss sein:

1. Anfrage empfangen.
2. Intent-/Capability-Anforderung bestimmen.
3. Nur wenn eine UI-/Bildschirmaktion benötigt wird, Accessibility-Verfügbarkeit prüfen.
4. Bei einer UI-Aktion ohne Verbindung einen verständlichen Fehler bzw. Permission-Prompt liefern.
5. Reine Chat-/Textantworten dürfen auch bei getrenntem Accessibility-Service funktionieren.

Das verhindert, dass ein optionaler Gerätesteuerungsdienst die gesamte KI-Chatfunktion blockiert.

Zusätzlich:
- UI-/Persona-Sprachen vereinheitlichen; Deutsch bleibt die Antwortsprache, sofern der Benutzer nicht wechselt.
- `SOUL.md`, `USER.md` und `AGENT.md` auf geerbte englische Systemprompts und widersprüchliche Sprachhinweise prüfen.
- Netzwerk-/Airspace-Radar auf echte Datenquelle und Mock-/Demo-Daten prüfen. Beispiel-Flugkennungen und Länderwerte dürfen nicht als aktuelle Beobachtungen angezeigt werden, wenn sie fest eingebettet sind.
- Die drei gemeldeten Layoutfehler separat als UI-Tickets erfassen. Sie sind wichtig, aber nicht Teil der Inferenz-Crash-Ursache.

---

## 13. Priorisierte Arbeitsreihenfolge

### P0 – Arbeitsstände sichern
- [ ] Zehn nicht integrierte Cursor-/Bibo-Änderungen sichern oder die nicht verfügbaren Dateien ausdrücklich markieren.
- [ ] Die separate `OnDeviceAiManager.kt` vollständig gegen GitHub diffen.
- [ ] Kein ungeprüftes Überschreiben des GitHub-Codes.
- [ ] PR #16/#17 und `master` unverändert lassen.

### P1 – Diagnoseinstrumentierung
- [ ] Granulare Marker vom Prozessstart bis zum ersten Token.
- [ ] Synchroner Pre-Load-Marker und Attempt-ID.
- [ ] Recovery-Status nach `ApplicationExitInfo`.
- [ ] `getTraceInputStream()` bei nativen Abstürzen auslesen.
- [ ] Trace- und Native-Library-Hashes speichern.

### P2 – LiteRT-LM Minimalprobe
- [ ] Manifest-Einträge für GPU-Systemlibraries prüfen.
- [ ] CPU-Test mit LiteRT-LM v0.21.0 in separatem Testbuild.
- [ ] SmolLM2 360M mit begrenztem Kontext.
- [ ] Erste echte Token nachweisen.
- [ ] Zehn Plain-Chat-Turns nachweisen.

### P3 – Crash-Isolation
- [ ] Native Inferenz als separaten Android-Prozess mit enger Binder-/AIDL-Schnittstelle entwerfen.
- [ ] UI-Prozess überlebt native Inferenzabstürze.
- [ ] Kein endloser automatischer Restart.
- [ ] Model-/Backend-/Runtime-spezifische Recovery.

### P4 – Kontrollierte Runtime-Vergleiche
- [ ] LiteRT-LM v0.21.0;
- [ ] llama.cpp als zweiter Adapter;
- [ ] MNN als dritter Adapter;
- [ ] GenieX für Snapdragon 8 Elite / S25 prüfen.
- [ ] Gleichwertige Modell-/Task-/Quantisierungsvergleiche und S25-Benchmarks.

### P5 – Agent- und Capability-Entkopplung
- [ ] Gemeinsamer Orchestrator für Chat, Agent und J.A.R.V.I.S.
- [ ] Tool Registry mit Risiko- und Berechtigungsmetadaten.
- [ ] Accessibility nur bei konkretem UI-Toolbedarf.
- [ ] Deutsch als konsistente Sprache.
- [ ] Toolresultate, Fehler und verifizierte Effekte getrennt speichern.

### P6 – Offline-Audio
- [ ] On-Device SpeechRecognizer (API 31+) als erster deutscher Offline-Test;
- [ ] Sherpa-ONNX/Kroko Zipformer als alternative lokale STT;
- [ ] WAV/PCM-Direkt-Audioeingabe separat;
- [ ] Piper/Sherpa-ONNX lokale deutsche TTS;
- [ ] Edge TTS deaktiviert halten;
- [ ] `flutter_tts` erst nach Migration aller Aufrufer entfernen.

### P7 – S25- und Tablet-Abnahme
- [ ] Gleiche Testmatrix auf normalem S25 und Tablet;
- [ ] Flugmodus-End-to-End;
- [ ] 30–60 Minuten gemischte Aufgaben;
- [ ] Thermik- und Akkuwerte;
- [ ] Crash-Recovery;
- [ ] System-Assistant-/Accessibility-/Foreground-Service-Verhalten.

---

## 14. Verbindliche Qualitätsregeln für JARVIS

1. **Datei installiert ≠ Modell geladen.**
2. **Native Library geladen ≠ Engine initialisiert.**
3. **Engine initialisiert ≠ Conversation erzeugt.**
4. **Conversation erzeugt ≠ Inferenz funktioniert.**
5. **Ein Token erhalten ≠ stabile Mehrfachturn-Inferenz.**
6. **Tool-Schema registriert ≠ Toolcalling korrekt.**
7. **Tool-Aufruf zurückgekehrt ≠ Android-Aktion erfolgreich.** Effekte müssen beobachtet/verifiziert werden, wenn möglich.
8. **SpeechRecognizer verfügbar ≠ Offline-STT.**
9. **AudioInput unterstützt ≠ Speech Output unterstützt.**
10. **GPU/NPU initialisiert ≠ GPU/NPU liefert korrekte Inferenz.**
11. **CI grün ≠ physischer Gerätetest.**
12. **S25 Ultra-Test ≠ S25-Test.** Beide Geräte sind Snapdragon 8 Elite, aber Temperatur, Speicher und thermische Grenze unterscheiden sich.
13. **Ein Kontextmaximum ≠ ein sicherer Kontextwert.**
14. **Ein Cloud-/Ollama-Endpunkt ≠ ein in die App eingebettetes lokales Modell.**
15. **Kein stiller Cloud-/PC-Fallback.** JARVIS bleibt auf S25 und Tablet eigenständig; weitere Geräte/Server nur explizit als Zusatz.

---

## 15. Quellenregister

### Android / Plattform
- Android 16-KB-Page-Size-Anforderungen: https://developer.android.com/guide/practices/page-sizes
- ApplicationExitInfo / Native Tombstone Stream: https://developer.android.com/reference/android/app/ApplicationExitInfo#getTraceInputStream()
- Android On-Device SpeechRecognizer: https://developer.android.com/reference/android/speech/SpeechRecognizer#createOnDeviceSpeechRecognizer(android.content.Context)
- Samsung S25 / S25 Ultra SoC- und Gerätemodelle: https://www.samsung.com/de/support/mobile-devices/what-are-the-differences-between-the-galaxy-s25-ultra-s25-plus-and-s25/
- Qualcomm Galaxy S25: https://www.qualcomm.com/smartphones/device-finder/samsung-galaxy-s250

### LiteRT-LM Issues und Releases
- LiteRT-LM v0.21.0 Releases: https://github.com/google-ai-edge/LiteRT-LM/releases
- #3891 16-KB-/GNU_RELRO-Problem: https://github.com/google-ai-edge/LiteRT-LM/issues/3891
- #3135 OpenCL-/TopK-Sampler-Prebuilt: https://github.com/google-ai-edge/LiteRT-LM/issues/3135
- #1860 GPU/OpenCL-Detection und Manifest: https://github.com/google-ai-edge/LiteRT-LM/issues/1860
- #2020 QNN/NPU-/nativeLibraryDir: https://github.com/google-ai-edge/LiteRT-LM/issues/2020
- #3986 TFLiteWeights-/GPU-Crash: https://github.com/google-ai-edge/LiteRT-LM/issues/3986
- #1859 FunctionGemma CPU-Toolcalling-SIGSEGV: https://github.com/google-ai-edge/LiteRT-LM/issues/1859
- LiteRT-LM v0.21.0 Kotlin Getting Started: https://github.com/google-ai-edge/LiteRT-LM/blob/v0.21.0/docs/api/kotlin/getting_started.md

### Android-Agenten und lokale LLMs
- Pocket LLM: https://github.com/dineshsoudagar/local-llms-on-android
- Offline AI Assistant: https://github.com/its-hazratbilal/offline-ai-assistant
- OpenDroid: https://github.com/JMAN730/opendroid
- OAssist: https://github.com/outsidepro-arts/OAssist
- SannaBot: https://github.com/sannabotdev/sannabotapp
- JARVIS-Upstream: https://github.com/AbuZar-Ansarii/Jarvis

---

**Leitentscheidung:** J.A.R.V.I.S. wird nicht durch die Übernahme eines einzelnen Fremdprojekts stabil. Der nächste Fortschritt ist ein kontrollierter, nachvollziehbarer CPU-Smoke-Test mit Recovery und vollständiger nativer Diagnose. Erst wenn das normale S25 eine echte lokale Antwort stabil erzeugt, werden GPU/NPU, andere Runtime-Adapter, Toolcalling und Audio Schritt für Schritt dazugeschaltet.
