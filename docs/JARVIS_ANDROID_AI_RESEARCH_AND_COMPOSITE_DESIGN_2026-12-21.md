# J.A.R.V.I.S. – Android-KI-Recherche und zusammengesetzte Zielarchitektur

**Recherche-Stichtag:** 21.12.2026  
**Repository-Ausgangspunkt:** `dennisaga91-cyber/Jarvis`  
**Untersuchter JARVIS-Commit:** `c97e5a4fadcd17b9a8a4afe57d6244095ca3588a`  
**Dokument-Branch:** `assistant/runtime-diagnostics-repair-20261221`  
**Zweck:** Externe Android-/LLM-/Agent-/Audio-Projekte vergleichen und daraus eine eigene, modulare J.A.R.V.I.S.-Architektur ableiten.

---

## 1. Ergebnis in einem Satz

Die beste Richtung ist kein einzelnes Fremdprojekt und auch keine einzelne KI-Runtime. J.A.R.V.I.S. sollte einen eigenen, runtime-neutralen Agenten-Kern erhalten, der mehrere klar getrennte lokale Engines und Sprachmodule über kleine, überprüfbare Adapter nutzt – mit einer zentralen Ressourcensteuerung, Prozess-Isolation für native Inferenz und einer Diagnose, die jede Eingabe und Ausgabe bis zum tatsächlich verwendeten Modell zurückverfolgt.

**Wichtig:** Das ist eine Architektur-Empfehlung für die nächste Entwicklungsphase, noch keine endgültige Auswahl der Produktions-Runtime. Besonders GenieX, MNN und LiteRT-LM verdienen einen kontrollierten Vergleich auf dem normalen Galaxy S25 und auf dem Tablet.

---

## 2. Umfang und Aussagekraft der Recherche

Untersucht wurden öffentliche GitHub-Repositories und deren Quelltexte, Android-Builddateien, Architektur- und Diagnoseunterlagen, Testklassen, Releases sowie Reddit-Berichte und Geräteangaben. Schwerpunkt waren:

- Android und ARM64, Kotlin/Java, Flutter-/Native-Integration;
- lokale LLMs, Runtime-Adapter, GPU-/NPU-/CPU-Ausführung;
- Android-Agenten, Tool-Calling, Berechtigungen, Memory und Sitzungsverwaltung;
- STT, Wake Word, VAD, Audioverständnis, neuronale TTS-/Audioausgabe;
- native Prozessabstürze, Diagnose, Benchmarks, RAM- und Temperaturmanagement;
- konkrete Erfahrungen auf Galaxy S25 bzw. S25 Ultra und anderen Snapdragon-Flaggschiffen.

### Bewertungsmaßstab

Die Aussagen in diesem Dokument werden bewusst in unterschiedliche Belegstufen eingeteilt:

| Stufe | Bedeutung |
|---|---|
| A – offizieller Plattformbeleg | Herstellerdokumentation bestätigt Gerätesupport oder eine konkrete API-/Runtime-Funktion. |
| B – konkreter Gerätebeleg | Projekt veröffentlicht Messwerte oder Tests mit einem genau benannten physischen Gerät. |
| C – Quellcodebeleg | Architektur, Adapter, Tests oder Buildkonfiguration sind im Quellcode vorhanden; das beweist allein keine Gerätefunktion. |
| D – Entwickler-/Community-Bericht | Selbstauskunft, Reddit-Beitrag oder Projekt-README; nützlich, aber nicht unabhängig reproduziert. |
| E – noch offen | Behauptung oder Fähigkeit muss auf unseren Geräten selbst getestet werden. |

**Keine dieser externen Quellen ersetzt einen eigenen Test auf dem JARVIS-S25.** Ein README-Benchmark kann ein guter Startpunkt sein, ist aber keine kontrollierte Langzeitmessung. Ein grüner CI-Build beweist keine reale Modellinferenz. Ein auf einem S25 Ultra getestetes Projekt ist nicht automatisch auf dem normalen S25 oder auf dem Tablet bestätigt.

Es wurden die für Architektur und Funktion relevanten Dateien mehrerer Repositories gelesen – insbesondere README-/Architekturdateien, Laufzeitadapter, Agentenloops, Audioimplementierungen, Buildskripte und ausgewählte Gerätetests. Es wurde nicht jedes einzelne Quelltextfile aller untersuchten Repositories vollständig Zeile für Zeile geprüft und es wurden keine Fremd-APKs installiert oder selbst auf einem Gerät ausgeführt.

---

## 3. Galaxy S25: Was ist tatsächlich belegt?

### 3.1 Hardware-Zuordnung

Das normale Galaxy S25 (hier relevant: SM-S931B) verwendet Snapdragon 8 Elite for Galaxy / SM8750-AC mit Adreno 830 und Hexagon-NPU. Qualcomm dokumentiert Snapdragon 8 Elite / SM8750 als unterstützte Android-Plattform für GenieX. Die Qualcomm-Dokumentation weist außerdem auf eine wichtige Gerätealias-Besonderheit hin: Android meldet beim Galaxy S25 regulär `SM8750`; der spezielle AI-Hub-Alias für „Snapdragon 8 Elite for Galaxy“ ist eine separate Zuordnung und kann für bestimmte vorkompilierte AI-Hub-Assets explizit gesetzt werden.

Quellen:
- https://geniex.aihub.qualcomm.com/en/get-started/platforms
- https://github.com/qualcomm/GenieX
- https://github.com/qualcomm/ai-hub-apps/tree/release/geniex_chat_android

### 3.2 Direkter LLM-Benchmark auf einem normalen Galaxy S25

Das Repository **InquiringMinds-AI/llama-droid** veröffentlicht explizit Messwerte für ein normales Samsung Galaxy S25 mit Snapdragon 8 Elite und Adreno 830. Das Projekt baut `llama.cpp` in Termux mit OpenCL und Adreno-optimierten Kernels.

| Modell im Projekt-README | Modellgröße | Quantisierung | Prompt-Durchsatz | Generierung |
|---|---:|---|---:|---:|
| Qwen2.5-0.5B | 403 MB | Q4_0 | 388 tok/s | 63,5 tok/s |
| Qwen2.5-1.5B | 1,0 GB | Q4_0 | 379 tok/s | 34,5 tok/s |
| Llama 3.2 1B | 730 MB | Q4_0 | 331 tok/s | 37,7 tok/s |
| Llama 3.2 3B | 1,8 GB | Q4_0 | 194 tok/s | 18,5 tok/s |
| Phi-3-mini-4k | 2,3 GB | Q4_K_M | 11 tok/s | 4,1 tok/s |

Quelle: https://github.com/InquiringMinds-AI/llama-droid

**Einordnung:** Das ist der konkrete öffentliche Leistungsbeleg für das normale S25, den wir in dieser Recherche gefunden haben. Er belegt, dass ein kleiner GGUF-/llama.cpp-Pfad mit Adreno-OpenCL auf einem S25 grundsätzlich funktionieren kann. Er beweist nicht, dass die gleiche Konfiguration bereits als eingebettete native Bibliothek in JARVIS funktioniert.

Die eigenen Skripte des Projekts:
- prüfen, ob `clinfo` einen Adreno-GPU-Eintrag meldet;
- bauen `llama.cpp` mit `GGML_OPENCL`, eingebetteten OpenCL-Kernels und Adreno-Optimierung;
- verwenden eine fest gepinnte llama.cpp-Revision (`b5026`);
- stellen Modell-Download, Chat, Server und Benchmark als getrennte Shell-Skripte bereit.

**Messgrenze:** Das veröffentlichte Benchmarkskript verwendet für den Durchlauf `-r 1`. Das ist ein nützlicher Smoke-/Vergleichswert, aber keine belastbare P95- oder thermische Dauerleistungsmessung. Die Werte müssen auf unserem S25 mit identischer Modellrevision, Quantisierung und Last wiederholt werden.

### 3.3 Qualcomm GenieX: neuer Kandidat für das normale S25

GenieX ist eine Qualcomm-Runtime mit Kotlin-/Java-Android-SDK. Sie vereint zwei Backends hinter einem SDK:

- `llama_cpp`: GGUF-Modelle; CPU, Adreno-GPU und Hexagon-NPU;
- `qairt`: vorkompilierte Qualcomm-AI-Hub-Modelle; Hexagon-NPU.

Die offizielle Android-Modellliste führt unter anderem Gemma 4 2B und Gemma 4 4B Instruct (QAT Q4_0) als LLMs auf, die auf dem Hexagon-NPU ausgeführt werden. Die Plattformdokumentation nennt Snapdragon 8 Elite / SM8750 und 8 Elite Gen 5 / SM8850. Das ist für unser S25 besonders relevant.

Quellen:
- https://github.com/qualcomm/GenieX
- https://geniex.aihub.qualcomm.com/en/get-started/platforms
- https://geniex.aihub.qualcomm.com/en/run/android/api-reference
- https://qualcomm.github.io/qidk/blogs/geniex_android.html

**Wichtige Einschränkungen:**
- GenieX ist aktuell ausdrücklich Developer Preview; Schnittstellen können sich ändern.
- Das Android-Installationsdokument enthält teilweise noch ein Beispiel für Version 0.10.0, während das Repository am Recherche-Stichtag bereits Release 0.13.0 ausweist. Bei einer Integration muss die aktuelle SDK-Version aus dem Release/Artefakt und nicht blind aus einem älteren Doku-Snippet übernommen werden.
- Ein AI-Hub-`qairt`-Modell ist kein frei austauschbares GGUF. Modellformat, Kontextgröße, Quantisierung und KV-Cache-Layout sind teilweise fest im Bundle hinterlegt.
- Eine gleichnamige Gemma-4-E4B-Modellfamilie bedeutet nicht, dass unser vorhandenes MNN-/LiteRT-Modellfile direkt mit GenieX kompatibel ist. Wir müssten die für GenieX vorgesehene Modellvariante bzw. Quantisierung verwenden.

**Bewertung:** Sehr starker S25-Kandidat für einen Prototyp. Noch keine endgültige Produktionsentscheidung, da Developer Preview und Modell-/Toolcalling-Kompatibilität auf dem tatsächlichen Gerät zu prüfen sind.

### 3.4 Qualcomm AI-Hub: zusätzlicher Hardwarebeleg

Qualcomms AI-Hub veröffentlicht mehrere physische Galaxy-S25-Läufe, beispielsweise Bildklassifikation und Segmentierungsmodelle auf dem Hexagon-NPU. Die veröffentlichten Jobs nennen ausdrücklich Samsung Galaxy S25, Android 15 und Snapdragon 8 Elite for Galaxy / SM8750-AC. Die gemeldeten Inferenzzeiten dieser spezifischen CV-Modelle liegen im einstelligen bis niedrigen zweistelligen Millisekundenbereich.

Beispiele:
- https://aihub.qualcomm.com/jobs/jpvdj9ekp
- https://aihub.qualcomm.com/jobs/jg9zezq8p
- https://aihub.qualcomm.com/jobs/jgd61kyzp

**Grenze:** Das bestätigt den nutzbaren NPU-Pfad des S25 für diese Modelltypen. Es ist kein LLM- oder JARVIS-Benchmark und darf nicht als Chat-Tokenrate ausgegeben werden.

### 3.5 S25 Ultra ist nicht dasselbe wie unser normales S25

Das Projekt **Bram** zeigt einen Screenshot-/Benchmarkbeleg eines Galaxy S25 Ultra mit LFM2.5-2.6B auf CPU (README: etwa 121 tok/s Prompt und 20 tok/s Generierung). Das ist eine zusätzliche nützliche Snapdragon-8-Elite-Referenz, aber nicht derselbe Gerätetyp wie unser normales S25.

Bram kennzeichnet die Runtime-Validierung differenziert:
- llama.cpp CPU: validiert;
- Hexagon NPU: Korrektheitsvergleich validiert, aber zusätzlicher Qualcomm-Hexagon-SDK-Build nötig und nicht in den normalen Release-Artefakten;
- OpenCL/Adreno: opt-in, mit Gerätebibliothek zu bauen, Korrektheitsvergleich dokumentiert;
- Vulkan auf Adreno 830: nicht als Standard verwendet, weil ein Backend trotz gemeldetem Erfolg falsche Ergebnisse lieferte;
- LiteRT-LM: grundsätzlich lauffähig auf CPU/GPU, aber laut README noch nicht geräteübergreifend validiert.

Quellen:
- https://github.com/KuRue/bram
- https://github.com/KuRue/bram/blob/main/ARCHITECTURE.md
- https://github.com/KuRue/bram/blob/main/docs/BUILDING.md

**Lerneffekt:** Ein Backend, das „initialisiert“ oder „erfolgreich“ meldet, kann trotzdem falsche Inferenzresultate liefern. Jede Beschleunigung braucht einen deterministischen CPU-Referenzvergleich sowie eine geräte- und buildbezogene Messungsidentität.

### 3.6 Community-Berichte über Sprachassistenten

- **Faraday:** Der Entwickler meldete in einem Reddit-Beitrag Tests auf Galaxy Z Fold 6 (12 GB) und Pixel 10 Pro (16 GB), nicht auf unserem normalen S25. Er beschrieb 2–6 Sekunden für eine vollständige Offline-Sprachrunde während früher Alpha-Tests. Der spätere Projekt-README nennt ca. 2,5 Sekunden von Sprachende bis Audiowiedergabe auf einem Galaxy Z Fold 6 mit Gemma E2B. Das ist ein guter Voice-Pipeline-Vergleich, aber kein S25-Nachweis.
- **Valkyrie:** Ein Entwicklerbeitrag aus Dezember 2026 behauptet lokale Qwen3-TTS-Ausgabe auf einem Galaxy S25 Ultra. Englisch ist die einzige angebotene Stimme. Der Entwickler berichtet, dass die Ausgabe bei Erwärmung (genannt wird 40 °C Akkutemperatur) pausiert und auf Text umschaltet. Die Chatantworten stammen dort weiterhin von einem konfigurierbaren KI-Dienst. Das ist ein interessanter TTS-/Thermik-Hinweis, aber ein kleiner, nicht unabhängig reproduzierter Reddit-Bericht und kein vollständig lokaler Assistent.
- Ein älterer S25-Reddit-Bericht erwähnt ca. 8 tok/s mit einem 2B-Modell unter Termux. Er ist zeitlich und methodisch nicht mit dem neueren llama-droid-Benchmark vergleichbar.

Quellen:
- https://www.reddit.com/r/voiceagents/comments/1xhqt9q/i_built_a_fully_on_device_mobile_voice_agent/
- https://www.reddit.com/r/ShowYourApp/comments/1ynqprd/samsung_galaxy_s25_ultra_25_25_edge/
- https://www.reddit.com/r/samsunggalaxy/comments/1jcozrs/upgraded_to_s25_from_s20_for_its_AI_features/

---

## 4. Runtime- und Modellprojekte im Vergleich

### 4.1 GenieX / Qualcomm

**Wofür es interessant ist:** Snapdragon-spezifische Ausführung über CPU, Adreno-GPU und Hexagon-NPU mit einem gemeinsamen Android-SDK und Modellmanager.

**Was wir übernehmen sollten:**
- ein zentraler Runtime-Adapter mit mehreren internen Backends;
- Modellverwaltung mit progressiven Downloads und exakter Runtime-/Chipset-Zuordnung;
- Auswahl des Compute-Pfads als explizite Konfiguration;
- Fehlerstatus pro Download, Modell und Backend.

**Was wir nicht voraussetzen sollten:**
- Produktionsstabilität trotz Developer Preview;
- gleiche Modellfiles über Runtime-Grenzen hinweg;
- NPU-Unterstützung für beliebige Modelle nur aufgrund des Chipnamens.

### 4.2 MNN / MNN LLM Chat

MNN ist ein aktiver Inferenz-Stack von Alibaba. Die Android-App-Version 0.8.3 führt Gemma 4 E2B/E4B als multimodale Modelle und weitere LFM-Text-, Vision- und Audiofamilien. Der separate MNN-Kern hat eine eigene Versionsnummer; die App-Version 0.8.3 darf nicht als MNN-Runtime-Version interpretiert werden.

Quellen:
- https://github.com/alibaba/MNN
- https://github.com/alibaba/MNN/releases
- https://github.com/alibaba/MNN/blob/master/apps/Android/MnnLlmChat/README.md

Die Android-App-README enthält jedoch eine ausdrückliche Gerätewarnung: Diese Version wurde exklusiv auf OnePlus 13 und Xiaomi 14 Ultra getestet; Stabilität auf anderen Geräten wird nicht garantiert. Das ist ein wesentlicher Grund, weshalb wir MNN trotz guter Modellunterstützung nicht blind als S25-Produktionsruntime festlegen sollten.

Außerdem dokumentieren MNN-Issues konkrete frühere Gemma-4-E2B-Lade-/ANR-Probleme, die in 0.8.3 durch neuere Modellunterstützung adressiert wurden. Diese Historie ist nicht gleichbedeutend mit einem noch offenen Fehler, zeigt aber, weshalb Session-Lifecycle, Modellformat und Lock-Reihenfolge getestet werden müssen.

Beispiele:
- https://github.com/alibaba/MNN/issues/4396
- https://github.com/alibaba/MNN/issues/4641

### 4.3 LiteRT-LM

LiteRT-LM ist ein direkter Kandidat, wenn wir Gemma-Modelle und deren multimodale Eingabepfade nutzen wollen. Es hat bereits eine Rolle im bestehenden JARVIS-Code und in Faraday.

Stärken:
- direkte Gemma-/LiteRT-Modellintegration;
- Modellunterstützung für Bild- und Audioeingaben abhängig von Modellvariante und Runtime;
- geringer zusätzlicher Architekturaufwand für unseren vorhandenen Android-Code.

Risiken:
- native Engine-Probleme können den App-Prozess beenden, wenn die Engine im Hauptprozess läuft;
- das tatsächliche Geräteverhalten muss je Modell, Backend, SDK-Version und Android-Version geprüft werden;
- Audio-Eingabe-Unterstützung ist nicht automatisch Audio-Ausgabe-Unterstützung;
- die im JARVIS-Code verwendete Engine ist nicht gleichbedeutend mit einem funktionierenden Gemma-4-E4B-Inferenznachweis.

Quelle zum bestehenden Android-Projekt:
https://github.com/battlesbudz/Faraday

### 4.4 llama.cpp / llama-droid

**Wofür es interessant ist:** sehr breite GGUF-Modellauswahl; auf dem normalen S25 gibt es einen konkreten OpenCL-/Adreno-Benchmark.

**Was wir übernehmen sollten:**
- kleine kontrollierte Performance-Baselines;
- klarer CPU-/GPU-/NPU-Vergleich;
- Modellquantisierung und Modellformat als Teil der Benchmark-Identität;
- robuste native Library-Prüfung vor jeder Engine-Initialisierung.

**Was nicht übernommen werden sollte:** die Erwartung, dass ein Termux-Shell-Projekt bereits eine produktive Android-App-Integration darstellt. Für JARVIS bräuchten wir eine sauber eingebettete native Bibliothek bzw. einen unterstützten SDK-/Servicepfad. Termux kann als unabhängige Referenzmessung dienen, ist aber nicht die App-Architektur.

### 4.5 Google AI Edge Gallery

Das Projekt ist ein aktives Beispiel für lokale Android-Generative-KI und veröffentlicht fortlaufende App-Releases. Es ist nützlich als Referenz für:
- Modellkatalog und Modelldownload;
- lokale Inferenz;
- Audio-/Bild-Demos;
- Benchmarks und Laufzeitmetriken;
- Android-spezifische Beispielintegration.

Es ist jedoch keine vollständige J.A.R.V.I.S.-Telefonassistentenarchitektur mit dauerhaftem Agentenloop, kontrollierten Geräteaktionen und umfassender Session-/Tool-Verwaltung.

Quelle: https://github.com/google-ai-edge/gallery

### 4.6 PocketPal AI

PocketPal ist eine größere, aktive Open-Source-Android-App für lokale Sprachmodelle. Das Projekt ist MIT-lizenziert und hatte am Recherche-Stichtag Release 1.25.1 (02.12.2026). Es ist hilfreich als Referenz für lokalen Modellzugang, Benutzeroberfläche, Modellverwaltung und lokale Textgenerierung.

Quelle: https://github.com/a-ghorbani/pocketpal-ai

**Einordnung:** Eher ein starker lokaler Modellclient als die fertige Vorlage für einen autonomen Android-Systemassistenten.

### 4.7 Bram

Bram ist eines der technisch wertvollsten Architekturbeispiele:
- getrennte Runtime-Adapter für GGUF/llama.cpp, LiteRT-LM und OpenAI-kompatible Endpunkte;
- eigenständiger Agentenkern;
- Geräteprofil und Hardwarekalibrierung;
- Korrektheitsvergleich von Beschleunigern gegen CPU-Referenz;
- eigener nativer `:inference`-Prozess mit AIDL;
- Prozess-Neustart nach nativen Fehlern statt Neustart der gesamten UI;
- identifizierbare Modell-/Runtime-/Backend-Konfiguration.

Besonders wichtig: Die native Modelllaufzeit und ihre JNI-Bibliotheken leben im separaten Prozess `:inference`. Das UI-/Anwendungsprozessmodell bleibt erhalten, wenn der native Inferenzprozess abstürzt. Der Prozess hält native Objekte und Deskriptoren selbst und serialisiert native Operationen. Eine fehlende Native Library wird als strukturierter Fehler beantwortet, statt eine wiederholte Absturzschleife durch Binder-Aufrufe zu erzeugen.

Quellen:
- https://github.com/KuRue/bram/blob/main/ARCHITECTURE.md
- https://github.com/KuRue/bram/blob/main/runtime/llamacpp/src/main/kotlin/io/github/kurue/bram/runtime/llamacpp/inference/InferenceProcessService.kt
- https://github.com/KuRue/bram/blob/main/runtime/llamacpp/src/main/kotlin/io/github/kurue/bram/runtime/llamacpp/inference/NativeBackend.kt
- https://github.com/KuRue/bram/blob/main/app/src/androidTest/kotlin/io/github/kurue/bram/app/test/InferenceProcessSurvivalOnDeviceTest.kt

**Wichtig:** Bram ist Alpha. NPU-/OpenCL-Builds benötigen zusätzliche, lokal bereitgestellte Qualcomm- bzw. Vendor-Komponenten und sind nicht in jedem Standard-Release enthalten. Das Projekt ist ein Architekturvorbild, aber keine direkt übernehmbare fertige Runtime.

### 4.8 MNN, GenieX, LiteRT-LM und llama.cpp sollten nicht gleichzeitig alles laden

Mehrere Runtime-Adapter zu unterstützen bedeutet nicht, vier große Engines permanent in den Speicher zu laden. Die richtige Trennung ist:

- mehrere Runtime-Adapter im Code verfügbar;
- genau eine Haupt-LLM-Engine bzw. ein aktives Hauptmodell zur Laufzeit;
- kontrollierte Modell-/Runtime-Wechsel;
- separate kleinere Sprach-/Bildmodule nur dann parallel, wenn gemessener Speicher- und Temperaturspielraum vorhanden ist.

---

## 5. Agenten- und Assistentenprojekte

### 5.1 PalmClaw

PalmClaw ist ein umfangreiches Android-Agent-Framework mit:
- Agentenloop;
- Tool-Registry;
- Kontextaufbau und Kontextkürzung;
- Memory-Consolidation;
- Sessions und Subagents;
- Laufzeitüberwachung und Always-on-Gateway;
- strukturierten Berechtigungen und Bestätigungen.

Der Agentenloop und ContextBuilder sind besonders interessant, weil Tool-Aufrufe, Tool-Ergebnisse und Nachrichtenverläufe nachvollziehbar miteinander verbunden werden. Der SessionTurnCoordinator serialisiert Turns pro Session und begrenzt die gleichzeitigen Turns über eine Semaphore.

Quellen:
- https://github.com/ModalityDance/PalmClaw
- https://github.com/ModalityDance/PalmClaw/blob/main/app/src/main/java/com/palmclaw/agent/AgentLoop.kt
- https://github.com/ModalityDance/PalmClaw/blob/main/app/src/main/java/com/palmclaw/agent/ContextBuilder.kt
- https://github.com/ModalityDance/PalmClaw/blob/main/app/src/main/java/com/palmclaw/runtime/SessionTurnCoordinator.kt

**Grenze:** PalmClaw hält Agentenlogik und Tool-Verwaltung lokal, verwendet für Inferenz jedoch einen konfigurierten LLM-Provider. Es ist deshalb keine Bestätigung, dass der gesamte Assistent lokal läuft.

**Lizenz:** AGPL-3.0. Architekturideen können verglichen werden; direkte Codeübernahme muss vorher lizenzrechtlich bewertet werden.

### 5.2 MobileClaw

MobileClaw ist eine native Kotlin-/Jetpack-Compose-App mit:
- AgentRuntime und Tool-Use-Loop;
- Android-Tools und Accessibility-Service;
- PermissionManager;
- LocalInferenceEngine mit LiteRT-LM/Gemma 4;
- LocalModelManager;
- OpenAI-/Anthropic-kompatiblen Providern.

Der Code hat einen klaren Agentenloop und eine Tool-Registry. Die Architekturunterlagen benennen auch den lokalen Inferenzpfad getrennt vom Remote-Providerpfad.

Quellen:
- https://github.com/ChenKuanSun/MobileClaw
- https://github.com/ChenKuanSun/MobileClaw/blob/main/docs/architecture.md
- https://github.com/ChenKuanSun/MobileClaw/blob/main/app/src/main/java/ai/affiora/mobileclaw/agent/AgentRuntime.kt
- https://github.com/ChenKuanSun/MobileClaw/blob/main/app/src/main/java/ai/affiora/mobileclaw/agent/LocalModelManager.kt

**Was wir übernehmen sollten:** die Trennung von Tool-Registry, PermissionManager, Agentenschleife und LocalModelManager.  
**Was wir prüfen müssen:** das Projekt behauptet GPU-first mit NPU-/CPU-Fallback, aber das allein ist noch kein Beleg für korrekte oder reproduzierbare Ausführung auf unserem S25.

### 5.3 Gotcha

Gotcha ist ein Android-Agent mit vielen systemnahen Tools und Bildschirmsteuerung. Besonders interessant ist die Sicherheitsarchitektur:
- Monitor-Modus (read-only) und Operator-Modus (Aktionen);
- sensible Aktionen mit Bestätigungs-Gate;
- just-in-time-Berechtigungen statt alle Berechtigungen beim ersten Start;
- Audit-Log;
- Screen-/Accessibility-Tools;
- Termux-Integration.

Der Entwickler beschreibt außerdem ein wichtiges Prompt-Injection-Problem: Importierte Dateien und Konversationen dürfen keine Systemanweisungen einschleusen. Importierte Inhalte müssen Daten bleiben, nicht vertrauenswürdige Anweisungen.

Quelle:
- https://github.com/samosa-ai-com/Gotcha
- https://www.reddit.com/r/SideProject/comments/1xd9e1l/built_an_ai_agent_that_controls_your_phone/

Die veröffentlichte Testabdeckung nennt 126 Tools, davon 62 mit automatisierten Tests und 64 als manuelle QA. Der Testplan weist null instrumentierte Tests aus. Das ist eine hilfreiche, ehrliche Testmatrix, aber kein vollständiger Nachweis für alle realen Geräteaktionen.

### 5.4 Droy

Droy ist ein aktiver Android-Agent mit Android-Use-Tools, Voice und Companion-Oberfläche. Das Projekt zeigt, wie ein Agent als eigenständige Android-Anwendung mit Tools und Interaktionskanälen organisiert werden kann.

Quelle: https://github.com/moonoops/Droy

**Einordnung:** Vergleichsprojekt für Agentenloop und UI, nicht als Nachweis eines vollständig lokalen S25-KI-Systems gewertet.

### 5.5 Kiora

Kiora ist ein Kotlin-Agentenframework mit austauschbarem ModelPort, Tool-Registry, Sessions, Speicher, A2A und optionalen Speech-/OCR-/Embedding-Modulen.

Besonders nützlich ist der `InferenceCoordinator`: Chat, Zusammenfassung, ASR, TTS und OCR können dieselbe koordinierte Ressourcensteuerung verwenden. Die Dokumentation protokolliert Queue-/Ausführungszeit und native Heap-Zuordnung, ohne private Nutzernachrichten zu loggen.

Die echten Gerätetests sind ebenfalls lehrreich: Auf einem Vivo-Gerät mit Gemma 4 E2B gab es trotz funktionierender Runtime weiterhin fehlerhafte Toolauswahl und fehlerhafte Antworten auf Wissensfragen. Die Entwickler unterscheiden deshalb klar zwischen Runtime-Funktion, Tool-Protokolltests und echter Modellkompetenz.

Quellen:
- https://github.com/qhvssonic/kiora
- https://github.com/qhvssonic/kiora/blob/main/docs/architecture.md
- https://github.com/qhvssonic/kiora/blob/main/docs/runtime-safety.md

### 5.6 BindX

BindX trennt Android-Inferenz in einen lokalen Daemon und eine Client-SDK-/AIDL-Schnittstelle. Der Runtime-Daemon hat laut Manifest keine INTERNET-Berechtigung; der Datenverkehr für lokale Modellinferenz bleibt dadurch architektonisch von einem getrennten Manager mit optionaler Netzwerkverbindung abgegrenzt. Der Datentransport nutzt Binder-/AIDL-Pfade und shared memory.

Quellen:
- https://github.com/fasternfaster/bindx-open
- https://github.com/fasternfaster/bindx-platform

**Grenzen:** geringe öffentliche Projektverbreitung, zusätzliche installierte Komponenten und GPL-3-Lizenz auf der Plattform. Es ist kein direkter JARVIS-Baustein, aber ein Architekturbeispiel für harte Trennung von Inferenz und Netzwerkausgängen.

---

## 6. Sprache und Audio: die wichtigsten Bausteine

### 6.1 Faraday: vollständige lokale Sprachrunde

Faraday ist eines der wenigen gefundenen Android-Projekte, das die gesamte Offline-Sprachrunde ausdrücklich als Produktziel verfolgt:

- Gemma 4 über LiteRT-LM;
- Whisper als Spracheingabe-/Transkriptionspfad;
- optional direktes Audioverständnis durch Gemma;
- Piper-Sprachausgabe;
- Sherpa-ONNX als Audio-/Speech-Infrastruktur;
- Wake Word;
- Barge-in/Unterbrechen der Antwort;
- Tool-Aufrufe und Langzeit-Memory;
- Audio-/Pipeline-Benchmarks.

Quellen:
- https://github.com/battlesbudz/Faraday
- https://github.com/battlesbudz/Faraday/blob/main/docs/architecture/README.md
- https://github.com/battlesbudz/Faraday/blob/main/app/src/main/java/com/battlesbudz/jarvis/v2/voice/PiperVoiceOutput.kt
- https://github.com/battlesbudz/Faraday/blob/main/docs/verification/pipeline-benchmarks.md

Die technische Umsetzung ist besonders interessant:
- ein einziger Owner steuert die native TTS-Engine;
- Text wird in Satz-/Textpassagen aufgeteilt;
- eine begrenzte Audioqueue verhindert unbegrenztes Puffern;
- Synthese und Playback sind getrennt;
- Unterbrechung/Barge-in ist Teil der Pipeline;
- Modell-Warmup und Laufzeit werden gemessen;
- Ausgaben lassen sich anhand der Request-/Call-/Turn-Identität zurückverfolgen.

**Lizenz:** PolyForm Noncommercial. Quelltext ist daher nicht ohne vorherige Lizenzprüfung direkt in ein kommerzielles Produkt übernehmbar. Die Architektur lässt sich unabhängig nachbauen.

### 6.2 Sherpa-ONNX als modularer Speech-Baukasten

Sherpa-ONNX ist eine aktive Offline-Speech-Bibliothek mit Android-ARM64-Unterstützung. Die Bibliothek deckt unter anderem ab:
- Speech-to-Text / ASR;
- Text-to-Speech;
- VAD;
- Keyword Spotting/Wake Word;
- Speaker Identification/Diarization;
- Speech Enhancement und Audio-Verarbeitung.

Quellen:
- https://github.com/k2-fsa/sherpa-onnx
- https://github.com/k2-fsa/sherpa-onnx/tree/master/android
- https://github.com/k2-fsa/sherpa-onnx/releases

Im Modellkatalog sind deutsche Piper-Sprachmodelle aufgeführt. Außerdem existiert ein unabhängiges Android-Projekt mit deutschem Kroko-Zipformer-Streaming-ASR und optionaler Deutsch-/Englisch-Erkennung:

https://github.com/qutschwalze/meeting-transcriber-sherpa

**Wichtige Unterscheidung:** Sherpa-ONNX ist ein Toolkit und eine Laufzeitbibliothek, kein einzelnes Speech-Modell. Qualität, Latenz, Modellgröße und Sprachabdeckung ergeben sich aus dem jeweils eingesetzten Modellpaket.

### 6.3 Marmalade TTS

Marmalade TTS ist eine aktuelle Android-Sprachsynthese-App mit lokaler neuronaler Sprachausgabe. Die Version 2.0.0 nennt Pocket TTS mit Englisch, Deutsch, Französisch, Spanisch, Portugiesisch, Italienisch, Niederländisch und Japanisch. Die Sprachmodelle werden separat installiert und arbeiten nach dem Download lokal.

Quellen:
- https://github.com/maxwhipw/marmalade-tts-android
- https://f-droid.org/en/packages/app.marmalade.tts/
- https://github.com/maxwhipw/marmalade-tts-android/releases

Interessante technische Muster:
- Android-TextToSpeech-Service-Implementierung;
- separater Synthese-/Playback-Service;
- Modellresidenz und Warmup;
- Stimmenkatalog und Sprachrouting;
- kontrollierte Textsegmentierung und Audio-Pufferung;
- Playback über Foreground Service/AudioTrack;
- explizite Lizenz- und Sprecherherkunftsinformationen.

**Einschränkung:** Marmalade ist eine eigenständige System-TTS-App und nicht automatisch eine direkt einbettbare JARVIS-Bibliothek. Außerdem sind App-/Engine-Lizenzen und die konkrete Version zu prüfen; der 2.0.0-Veröffentlichungsstand enthält zusätzliche Legacy-/Native-Komponenten. Für uns ist vor allem der deutsche lokale Sprachgenerator und das Playback-/Service-Design interessant.

Ein Reddit-Nutzer im November 2026 nennt Marmalade als seine bevorzugte Android-TTS-Lösung. Das ist ein Erfahrungsbericht, kein standardisierter Sprachqualitätsvergleich:
https://www.reddit.com/r/degoogle/comments/1y22ddp/what_are_good_alternatives_to_speech_recognition/

### 6.4 Qwen3-TTS / Valkyrie

Die im Dezember 2026 veröffentlichten Reddit-Berichte zu Valkyrie zeigen, dass lokale Qwen3-TTS-Ausgabe auf einem Galaxy S25 Ultra als Beta-Prototyp bereits ausprobiert wurde. Der Entwickler berichtet allerdings:
- nur englische Stimme;
- separate lokale Stimme, aber wählbarer KI-Dienst für den Chat;
- Pause/Wechsel auf Text bei starker Erwärmung;
- ca. 884 MB Sprachdateien beim Setup.

Quelle:
https://www.reddit.com/r/ShowYourApp/comments/1ynqprd/samsung_galaxy_s25_ultra_25_25_edge/

**Bewertung:** Interessanter Kandidat für zukünftige hochwertige neuronale Sprachgenerierung. Wegen der englischen Begrenzung, thermischen Einschränkung und fehlender reproduzierbarer S25-Normalmodell-Messung nicht unser erster deutscher Produktionspfad.

### 6.5 Wake Word und VAD nicht mit STT vermischen

Faraday zeigt einen separaten MicroWakeWord-Pfad: Ein kleines Modell erkennt „Hey Jarvis“ auf Audioframes, ohne vorher eine vollständige Transkription oder das große LLM aufzurufen. Silero VAD kann wiederum erkennen, ob Sprachaktivität vorhanden ist bzw. wann eine Äußerung endet.

Damit sollten vier eigenständige Komponenten geplant werden:
1. Wake Word;
2. Voice Activity Detection / Endpointing;
3. Speech-to-Text oder direktes Audioverständnis;
4. lokale Sprachgenerierung und Playback.

Das spart unnötige LLM-Aufrufe und macht Fehler viel genauer zuordenbar.

---

## 7. Was die aktuelle JARVIS-Codebasis tatsächlich macht

**Quelle dieser Bestandsaufnahme:** GitHub-Branch `feature/modular-studio-integration-preview`, Commit `c97e5a4fadcd17b9a8a4afe57d6244095ca3588a`. Die nicht integrierten Cursor-Agenten-Dateien sind nicht automatisch Teil dieses Commits.

### 7.1 Lokale Text-KI

Aktuelle Kern-Dateien:
- `android/app/src/main/kotlin/com/privateagent/private_agent/OnDeviceAiManager.kt`
- `lib/services/ai_service.dart`
- `lib/services/settings_service.dart`

Die Kotlin-Komponente bindet LiteRT-LM direkt ein. Flutter spricht über:
- `com.privateagent/on_device_ai`
- `com.privateagent/on_device_ai/events`

Die lokale Laufzeit verwendet `Engine`, `EngineConfig`, `ConversationConfig` und `Backend`. Die Inferenz wird über einen Single-Thread-Executor serialisiert. Für das kompakte Textmodell gibt es CPU-only (zwei Threads); größere Modelle verwenden einen GPU-Startpfad mit CPU-Fallback.

**Problem:** Die Engine läuft im Prozess der App. Ein fataler JNI-/Native-Absturz kann somit die Flutter-/Android-App mitreißen. Das passt zu den im S25-Diagnoseverlauf gemeldeten `CRASH_NATIVE`-Einträgen.

**Weitere Grenze:** Im untersuchten Commit ist MNN nicht integriert. Der aktive Laufzeitstatus lautet LiteRT-LM; `mnnIntegrated` war in der Diagnose false.

### 7.2 Chat, Agent und J.A.R.V.I.S.

- Chat-Aufrufe laufen in `TaskExecutor.sendChatMessage()` über `AiService.chatStream()`.
- Agent-Aufgaben verwenden denselben `AiService`-Providerpfad, haben aber einen eigenen Task-/Action-Loop.
- J.A.R.V.I.S. verarbeitet Sprache und Aktionen über `JarvisService` und `TaskExecutor`.

Das ist bereits besser als drei vollständig unabhängige KI-Engines. Trotzdem sind die Interaktions- und Agentenpfade nicht als eine einzige transparente Laufzeit-/Request-Orchestrierung modelliert. Die StudioBridge hat zusätzlich einen eigenen Chat-Abzweig. Das erschwert es, jeden Modellaufruf in einer einzigen nachvollziehbaren Trace-Kette zu sehen.

### 7.3 Spracheingabe

`MainActivity.kt` verwendet:
- `SpeechRecognizer.createSpeechRecognizer(this)`;
- `RecognitionListener`;
- `MethodChannel("com.privateagent/speech")`.

Der Code kommentiert explizit den Einsatz des Standard-SpeechRecognizer über Googles Speech Services. Es gibt keinen Beleg dafür, dass dieser konkrete JARVIS-Eingabepfad unter allen Bedingungen offline arbeitet. Der Name „SpeechRecognizer“ ist kein Offline-Garant.

### 7.4 Direkte Audioeingabe ins Modell

`AiService` kann `audioBase64` durchreichen; `OnDeviceAiManager` nutzt `Content.AudioBytes`. Das ist ein anderer Pfad als Android-STT.

**Offen:** Modell, Audioformat, Runtime-Version und tatsächliche Geräteleistung müssen für diesen Weg getrennt nachgewiesen werden. Ein allgemeines `supportsAudio`-Flag reicht nicht.

### 7.5 Sprachausgabe

Der aktuelle `VoiceService` hat zwei getrennte Synthesepfade:
- `EdgeTtsService`: WebSocket-Verbindung zum Microsoft-Edge-Speech-Endpunkt;
- `flutter_tts`: Android-System-TTS-Engine.

Bei aktivierter Neural-Voice-Einstellung wird Edge TTS zuerst versucht, andernfalls bzw. bei Fehlern auf Android-TTS zurückgegriffen. Dieser Online-Pfad ist nicht mit lokaler Modellinferenz gleichzusetzen.

**Wichtiger Namensfund:** Die Profile `friday`, `stark`, `kip` und `cortana` in `VoiceService.initTts()` wählen überwiegend Pitch-/Speech-Rate-Parameter und gegebenenfalls eine Stimme der installierten Android-TTS-Engine. Sie sind keine eigenständigen Cortana-/FRIDAY-/KITT-Neuralmodelle. Ein Profilname ist nicht der Nachweis einer entsprechenden Stimme.

`JarvisService` ruft `_voice.speak()` an sehr vielen Stellen für Status, Begrüßungen, Bestätigungen, Ergebnisse und Fehler auf. Beim Umbau dürfen diese Aufrufer nicht versehentlich Mikrofon-, Wake-Word- oder Agentenlogik verlieren. Die Sprachausgabe muss über einen kompatiblen Adaptervertrag ersetzt werden.

### 7.6 Diagnose

Bereits vorhanden:
- Flutter-Crash-Breadcrumbs;
- native Breadcrumbs;
- Android `ApplicationExitInfo`-Auswertung;
- Prozess-RSS/PSS-/RAM-Angaben;
- Modellstatus und Runtime-Diagnose.

Noch nicht ausreichend:
- die native Inferenz läuft nicht in einem getrennten Prozess;
- der letzte native Fehler ist nicht in allen Fällen durch einen nativen Stacktrace belegt;
- `manager_attached` beweist nur die Kanal-/Manager-Anbindung;
- ein Statusfeld darf nicht pauschal „erfolgreich“ melden, wenn die Native Library oder ein echtes Modell noch nicht geladen wurde;
- es gibt noch keinen durchgängigen Request-Trace über UI, Provider, Modell, Tool, Audio und Playback.

### 7.7 Zentrale JARVIS-Baustellen

1. **Native Prozess-Isolation:** Inferenzprozess aus dem App-Prozess herauslösen.
2. **Runtime-Adapter:** LiteRT-LM, MNN und gegebenenfalls GenieX/llama.cpp über einen klaren Vertrag vergleichen, nicht über verstreute Sonderfälle.
3. **Request- und Ressourcenkoordination:** Eine zentrale Stelle muss Model Load, Chat, Agent, Audio, Vision und Embeddings verwalten.
4. **Speech-Kanäle:** STT, direktes Audioverständnis, Wake Word, VAD, TTS und Playback voneinander trennen.
5. **Offline-Nachweis:** Android SpeechRecognizer und alle Netzwerkpfade gezielt prüfen und dokumentieren.
6. **Tool-/Agentensteuerung:** Einheitliche Tool-Registry, PermissionGate und Ausführungsprotokollierung.
7. **Benchmark/Diagnose:** Echte Modellantworten und echte Audioframes nachweisen, nicht nur UI-/Mock-Status.

---

## 8. Das Beste kombinieren: vorgeschlagene eigene J.A.R.V.I.S.-Architektur

Es wird bewusst keine der fremden Apps kopiert. Die folgenden Bausteine sind aus den untersuchten Mustern abgeleitet und müssen als eigene JARVIS-Komponenten implementiert werden.

### 8.1 Schichtenmodell

```text
JARVIS UI (Flutter / Android)
        |
        v
Interaction Gateway
  Chat | Agent | Voice | Studio | Background Tasks
        |
        v
Central Assistant Orchestrator
  Conversation / Agent / Context / Memory / Tool Loop
        |
        +-----------------------------+
        |                             |
        v                             v
Capability Router               Tool Registry
  text / image / audio           Permission Gate
  audio-in / audio-out           Effect Verification
        |                             |
        v                             v
Model & Runtime Manager         Android Device Adapters
  Model Registry                 Accessibility / Apps
  Runtime Adapters               Calendar / Files / Phone
  Device Profiles                Notifications / Termux
  Resource Coordinator           User Confirmations
        |
        +-----------------------------+
        |
        v
Isolated Inference Service Process
  Runtime adapter(s)
  Model lifecycle
  Native JNI libraries
  Serialized native engine access
        |
        +-----------------------------+
        |
        v
Speech / Audio Pipeline
  Wake Word -> VAD -> STT or direct audio input
  LLM response -> local neural TTS -> PCM stream
  Audio focus / playback / barge-in
        |
        v
Observability & Evidence Store
  Request IDs / events / timing / native errors
  model & runtime identity / device fingerprint
  redacted diagnostic export
```

### 8.2 Zentraler Assistant Orchestrator

Chat, Agent und J.A.R.V.I.S. sollen unterschiedliche Interaktionsmodi bleiben, aber sie müssen eine gemeinsame Orchestrierung verwenden.

Der gemeinsame Kern verantwortet:
- Session- und Konversationsidentität;
- Kontextaufbau und Memory;
- Modellanfrage und Streaming;
- Toolauswahl und Tool-Roundtrip;
- Freigabe und Sicherheitsprüfung;
- Ergebnis-/Statusübergabe an die UI;
- vollständige Trace-ID.

Die UI darf nicht selbst den lokalen Modellprozess oder einen beliebigen Provider direkt ansprechen. Sie kommuniziert mit dem Gateway; das Gateway übergibt an den zentralen Orchestrator.

### 8.3 Runtime-Adapter

Eine einheitliche Schnittstelle sollte mindestens diese Funktionen bereitstellen:

- `probe(deviceProfile)`
- `listCompatibleModels()`
- `load(modelDescriptor, runtimeConfig)`
- `generate(request, callbacks)`
- `cancel(requestId)`
- `state()`
- `unload()`
- `close())

Zusätzlich muss der Adapter tatsächliche Fähigkeiten getrennt deklarieren:

- `supportsTextInput`
- `supportsImageInput`
- `supportsAudioInput`
- `supportsSpeechRecognition`
- `supportsTextGeneration`
- `supportsSpeechOutput`
- `supportsStreamingText`
- `supportsStreamingAudioOutput`
- `supportsToolCalling)
- `supportsStructuredOutput)

Die Fähigkeit muss vom tatsächlich geladenen Modell und Backend stammen – nicht aus dem Marketingnamen des Modells.

### 8.4 Runtime-Kandidaten für die ersten Prototypen

| Kandidat | S25-Relevanz | Hauptrolle im Vergleich | Status |
|---|---|---|---|
| GenieX / llama.cpp | sehr hoch: Snapdragon 8 Elite und S25 explizit dokumentiert | GGUF; NPU/GPU/CPU; Android SDK | Prototyp priorisieren, Developer Preview beachten |
| GenieX / QAIRT | hoch: Qualcomm-AI-Hub-NPU-Pfad | vorkompilierte, chipsetgebundene Modelle | nur mit passendem AI-Hub-Modell |
| MNN | hoch: Gemma 4 E2B/E4B und multimodale Android-App | flexibler Inferenzstack, potenzieller Android-/NPU-Kandidat | auf dem S25 noch nicht nachgewiesen |
| LiteRT-LM | hoch: bereits im JARVIS-/Gemma-Umfeld | Gemma-Modelle und Audio-/Vision-Eingabe | Stabilität und Prozess-Isolation zuerst lösen |
| llama.cpp direkt | hoch als Basis-/Vergleichspfad | breite GGUF-Unterstützung; S25 OpenCL-Baseline | Termux-Werte nicht mit Android-App-Integration verwechseln |

**Entscheidung:** Im ersten Vergleich reichen drei integrierte Prototypen: GenieX, MNN und LiteRT-LM. llama-droid/llama.cpp dient als unabhängige Referenzmessung und als vierter Kandidat nur dann, wenn GenieX nicht genügend Kontrolle bietet.

Wir sollten nicht alle vier Engines permanent in die APK laden oder gleichzeitig Modelle im RAM halten. Eine Runtime wird pro Modellprofil gewählt; andere bleiben inaktive Adapter oder separate Testbuilds, bis sie einen echten Mehrwert nachweisen.

### 8.5 Device Profile statt pauschaler Hardware-Erkennung

Pro Gerät werden gespeichert:
- SoC-/Gerätekennung;
- Android-Version und ABI;
- CPU-Features;
- verfügbare Beschleuniger;
- freier und gesamter Speicher zum Testzeitpunkt;
- thermischer Status und Akkuzustand;
- Runtime- und Modellrevision;
- getestete Backend-Konfiguration;
- tatsächliche Benchmarkwerte und Korrektheitsvergleich.

Ein Ergebnis darf nur für denselben relevanten Fingerprint automatisch wiederverwendet werden. Ein Firmware-, App-, Runtime- oder Backendwechsel macht alte Accelerator-Messungen potenziell ungültig.

### 8.6 Inference Process / Native Crash Boundary

Der native Inferenzkern sollte – nach dem Bram-Muster – in einen eigenen Android-Prozess verschoben werden, beispielsweise:

`android:process=":inference"`

Kommunikation über eine eng definierte Binder-/AIDL- oder vergleichbare Schnittstelle. Der Prozess besitzt seine Engine, JNI-Objekte, Modellhandles und native Ressourcen. Das UI-/Orchestrator-Frontend bleibt außerhalb davon.

Anforderungen:
- ein einziger Owner für jede native Engine;
- serialisierter Enginezugriff;
- sauberes Laden/Entladen;
- Prozess-Tod wird als strukturierter Fehler signalisiert;
- automatischer Rebind nur unter klarer Wiederherstellungsregel;
- nach einem nativen Crash keine unbegrenzte Neustartschleife;
- Diagnose muss Modell, Backend und letzten Schritt vor dem Absturz speichern.

**RAM-Hinweis:** Ein separater Prozess schützt die UI vor einem Teil der nativen Abstürze, senkt aber nicht automatisch den Gesamt-RAM-Verbrauch. Ein zusätzlicher Prozess ist keine kostenlose Stabilitätsmaßnahme. Deshalb darf es keine zweite parallele Kopie desselben großen Modells geben.

### 8.7 Eine zentrale Ressourcensteuerung

Kiora zeigt, wie verschiedene Inferenzaufgaben über einen gemeinsamen Coordinator laufen können. Für JARVIS sollte die Ressourcenschicht mindestens diese Prioritäten kennen:

1. laufende interaktive Chat-/Sprachrunde;
2. dringende J.A.R.V.I.S.-Aktion;
3. STT/Audio-Endpointing;
4. TTS-/Audioausgabe;
5. Vision/OCR;
6. Memory-Embedding und Hintergrundaufgaben.

Ein Modell darf nicht einfach im Hintergrund geladen werden, während eine andere große native Engine die verfügbaren Ressourcen belegt.

Default-Regel:
- nur ein großes generatives Modell gleichzeitig geladen;
- kleine Wake-Word-/VAD-Modelle dürfen separat laufen;
- ASR/TTS dürfen über einen kontrollierten Slot parallel laufen, wenn der Speicher-/Temperaturtest das bestätigt;
- sonst wird die Aufgabe seriell ausgeführt;
- jede Verdrängung/Modellfreigabe wird protokolliert.

### 8.8 Audio-Architektur

Erste sinnvolle Kombination zum Testen:

| Kanal | Kandidat | Begründung |
|---|---|---|
| Wake Word | MicroWakeWord | kleines lokales Modell, separater Kanal |
| VAD / Endpointing | Silero VAD oder Sherpa-VAD | Ende der Äußerung erkennen, ohne das große LLM zu aktivieren |
| STT Deutsch | Sherpa-ONNX / Kroko Zipformer, zusätzlich Whisper als Vergleich | konkrete deutsche Streaming-ASR-Beispiele |
| Direktes Audioverständnis | Gemma-4-Audioeingabe über kompatible Runtime | kann Transkript und Audioverstehen trennen |
| TTS Deutsch | Sherpa-ONNX Piper German als schneller Prototyp; Pocket-TTS/Marmalade als Qualitätsvergleich | lokale Sprachausgabe und bekannte Android-Implementierung |
| Playback | Android AudioTrack plus Foreground Service/AudioSession | Streaming, Audiofocus, Stoppen und Barge-in kontrollieren |

Das ist eine Testaufteilung, keine endgültige Modellentscheidung.

### 8.9 Tool- und Sicherheitsarchitektur

Übernommen werden sollen die guten Muster aus Gotcha, PalmClaw und Bram:
- Tool-Registry mit stabilen IDs und JSON-Schemas;
- separater Permission Gate;
- Aktionen nach Risikostufe;
- just-in-time-Berechtigungen;
- read-only/Monitor-Modus und Operator-Modus;
- Nutzerbestätigung für sensible Aktionen;
- Tool-Resultat mit Erfolg, Fehler oder unbekanntem Ergebnis;
- Effektverifikation, wenn möglich;
- append-only Audit-Ereignisse ohne private Nachrichteninhalte;
- Tool-Resultate sind nicht vertrauenswürdige Daten und werden nicht als Systemanweisungen behandelt;
- begrenzte Tool-Runden, Timeout, Abbruch und Wiederanlauf.

### 8.10 Trace- und Diagnosearchitektur

Jede Anfrage erhält `requestId` / `traceId`. Mindestens diese Ereignisse:

- `input_received`
- `input_modality_detected`
- `session_selected`
- `context_built`
- `capability_route_selected`
- `runtime_selected`
- `native_library_load_started`
- `native_library_loaded`
- `model_file_verified`
- `model_load_started`
- `model_load_completed`
- `inference_started`
- `first_token_received`
- `tool_call_proposed`
- `permission_requested`
- `tool_execution_started`
- `tool_effect_verified`
- `inference_completed`
- `speech_generation_started`
- `first_pcm_frame`
- `playback_started`
- `playback_completed`
- `request_cancelled` / `request_failed`
- `model_unloaded`

Jede Zeile enthält Zeit, Request-ID, Komponente, Modell, Runtime, Backend, Gerätekonfiguration und einen redigierten Fehlercode. Private Konversationen, API-Schlüssel, Mikrofon-PCM und vollständige Transkripte gehören nicht automatisch in Diagnoseexporte.

---

## 9. Konkrete Probleme und mögliche Lösungen in der jetzigen JARVIS-Implementierung

| Aktueller Befund | Mögliche Auswirkung | Sinnvoller Ansatz |
|---|---|---|
| LiteRT-LM/JNI im App-Prozess | Native SIGSEGV/SIGABRT kann gesamte App beenden | isolierter `:inference`-Prozess |
| Android SpeechRecognizer ist an Google Speech Services angebunden | Offline-Funktion nicht garantiert | Sherpa-ONNX-STT-Prototyp und Flugmodus-Test |
| EdgeTtsService ist online | Audioausgabe fällt ohne Netz aus; externer Dienstweg | deaktivieren/entfernen und lokales SpeechOutputPort integrieren |
| flutter_tts hängt von installierter Android-Stimme ab | Stimme/Qualität unterscheiden sich je Gerät | lokales Sprachmodell und eigener Playback-Adapter |
| Voice-Profile sind nur Pitch-/Rate-Einstellungen | „Cortana“/„Friday“ sind keine eigenen Neuralstimmen | echte Voice-ID und Modellkatalog statt bloßer Profilnamen |
| Chat-/Agent-/J.A.R.V.I.S.-Pfade sind nur teilweise vereinheitlicht | verstreute Trace-IDs und divergierende Fehlerbehandlung | zentraler Orchestrator |
| allgemeines `supportsAudio`-Flag | Audioeingabe und Audioausgabe werden verwechselt | getrennte Capability-Felder |
| kein zentraler Modell-/Speech-Ressourcenmanager | Memory-Spitzen, native Konkurrenz, Audio-Latenz | gemeinsamer InferenceCoordinator |
| Status „Manager attached“ kann zu früh als Erfolg erscheinen | Diagnose meldet zu viel Erfolg | Statusmaschine mit echten Lade-/Inferenznachweisen |
| fehlende native Stacktraces | Ursachen für CRASH_NATIVE bleiben offen | isolierter Inferenzprozess, native Crash-Evidence soweit Android erlaubt |
| Tests mit Mock-MethodChannels | Unit-/Flutter-Tests können native Inferenz nicht nachweisen | echte Android-Instrumentationstests mit Modellartefakt |
| GPU-/CPU-Fallback ohne Accelerator-Korrektheitsnachweis | Backend kann falsche Ergebnisse oder Crash erzeugen | Referenzvergleich gegen CPU und Gerätefingerprint |

---

## 10. Konkreter Testplan für das Galaxy S25

### 10.1 Baseline-Gerätezustand aufnehmen

Vor jeder Messung:
- exakte Modellkennung und SoC;
- Android-Version/Build;
- Akkustand und Temperatur;
- freier RAM;
- Hintergrundlast;
- freier Speicher;
- Runtime-/APK-/Modell-Hashes.

Messungen bei kaltem Start und im warmen Dauerbetrieb getrennt halten.

### 10.2 Runtime-Matrix

| Test | GenieX | MNN | LiteRT-LM |
|---|---|---|---|
| Native Library lädt | erforderlich | erforderlich | erforderlich |
| Modell wird geladen | erforderlich | erforderlich | erforderlich |
| Erste echte Antworttokens | erforderlich | erforderlich | erforderlich |
| 10 mehrteilige Dialogturns | erforderlich | erforderlich | erforderlich |
| Tool-Call-Schema | separat prüfen | separat prüfen | separat prüfen |
| CPU/GPU/NPU tatsächlicher Status | protokollieren | protokollieren | protokollieren |
| Wiederholtes Laden/Entladen | prüfen | prüfen | prüfen |
| App-UI bleibt bei Inferenzcrash verfügbar | nach Prozessisolation | nach Prozessisolation | nach Prozessisolation |
| Flugmodus nach Modellinstallation | prüfen | prüfen | prüfen |

Für faire Vergleiche müssen Modellfamilie, Sprachaufgabe, Modellformat, Quantisierung, Kontextgröße und Antwortlänge möglichst gleichwertig sein. Ist das technisch nicht möglich, werden die Resultate als separate Modell-/Runtime-Paare ausgewiesen, nicht als direkter Ein-Zahlen-Wettbewerb.

### 10.3 Voice-Matrix

1. Wake Word ohne Netzwerk;
2. deutsche STT-Eingabe;
3. direkte Audioeingabe in Gemma, soweit Modell/Runtime es unterstützt;
4. deutsche Antwortgenerierung;
5. Piper-/Sherpa-ONNX-Ausgabe;
6. Unterbrechen während der Ausgabe;
7. Folgefrage ohne erneutes Wake Word;
8. 30 gemischte Voice-Turns;
9. zehn Minuten Sprachrunden mit Temperatur- und RAM-Protokoll;
10. Flugmodus über die gesamte Runde.

### 10.4 Messgrößen

- cold model load;
- warm model load;
- time-to-first-token;
- prompt prefill tok/s;
- decode tok/s;
- Antwortzeit insgesamt;
- Tool-Call-Zuverlässigkeit;
- STT-Latenz und Erkennungsqualität;
- TTS-Latenz bis zum ersten PCM-Frame;
- Audio-Real-Time-Factor;
- Peak Java Heap;
- Peak Native Heap / PSS / RSS;
- Thermal Status und Akkutemperatur;
- Akkuverbrauch über definierte Testdauer;
- Absturzrate und Wiederherstellung.

**Nicht verwechseln:** Prompt-Prefill-Geschwindigkeit, Token-Generierung, komplette Voice-Roundtrip-Latenz und Audio-Real-Time-Factor sind unterschiedliche Messwerte.

---

## 11. Lizenz- und Übernahmerisiken

| Projekt | Lizenz laut Repository/Release | Konsequenz für JARVIS |
|---|---|---|
| MNN | Apache-2.0 | grundsätzlich permissiv; Modell-/Drittkomponenten separat prüfen |
| GenieX Repository | BSD-3-Clause; Android-SDK eigene Qualcomm-Bedingungen | SDK-Nutzungsbedingungen separat prüfen |
| llama-droid | MIT | gute Referenz; native llama.cpp-Komponenten separat beachten |
| PocketPal AI | MIT | permissiv, Third-Party-Modelle separat |
| Bram | Apache-2.0 | besonders geeignet für Architektur-/Codevergleich |
| Kiora | Apache-2.0 | Schnittstellen-/Coordinator-Muster interessant |
| PalmClaw | AGPL-3.0 | direkte Übernahme kann starke Copyleft-Pflichten auslösen |
| BindX Platform | GPL-3.0 | nicht ohne Lizenzentscheidung in JARVIS einbauen |
| Faraday | PolyForm Noncommercial | nur nach Lizenzprüfung; keine direkte kommerzielle Codeübernahme |
| Gotcha | Lizenzstatus in GitHub API nicht eindeutig ausgewiesen | keine Codeübernahme ohne Klärung |
| Marmalade TTS | App-/Engine-Paket enthält versionsabhängige Lizenzkomponenten | konkrete Release- und Modelllizenzen prüfen |
| Sherpa-ONNX | Apache-2.0 | grundsätzlich permissiv; jedes Modell-/Stimmenpaket separat prüfen |

Auch bei permissiver Software sind Modellgewichte, Voice-Datasets, Sprecherzustimmung, phonemizer, Tokenizer, native Libraries und vorgefertigte Bundles separat zu prüfen.

---

## 12. Empfohlene Reihenfolge der nächsten JARVIS-Arbeiten

### P0 – Bestandsstand schützen
- [ ] Alle nicht integrierten Agentenänderungen sichern und mit GitHub vergleichen.
- [ ] Aktuelle PRs/Branches und Heads erneut verifizieren.
- [ ] Vor größeren Runtime-Umbauten einen unveränderlichen Vergleichsstand sichern.

### P1 – vollständige KI-Komponentenkarte
- [ ] Alle KI-Service-Aufrufer finden.
- [ ] Alle MethodChannels, EventChannels und nativen Services dokumentieren.
- [ ] Chat, Agent, J.A.R.V.I.S., StudioBridge und Hintergrundaufgaben durch dieselbe Trace-ID verfolgen.
- [ ] STT, direktes Audioverständnis, TTS, Wake Word und Playback separat kartieren.

### P2 – Prozessisolation und Diagnose
- [ ] Inference Service als separaten Android-Prozess entwerfen.
- [ ] Binder-/AIDL-Vertrag definieren.
- [ ] Prozess-Survival-Test und native Library Failure-Test hinzufügen.
- [ ] Statusmaschine auf echte Beweise umstellen.
- [ ] ProcessExitInfo und zugängliche native Crash-Evidence ergänzen.

### P3 – Runtime-Prototypen
- [ ] GenieX Android SDK 0.13.0 / aktuelle API prüfen und minimalen Smoke-Test bauen.
- [ ] MNN 3.6.2/Android-App 0.8.3 Modellformat und S25-Kompatibilität prüfen.
- [ ] LiteRT-LM mit dem aktuellen Gemma-4-Modell reproduzierbar testen.
- [ ] dieselbe Benchmark-Suite auf dem normalen S25 ausführen.
- [ ] Tablet separat profilieren; keine S25-Ergebnisse übertragen.

### P4 – Audio-Prototypen
- [ ] Sherpa-ONNX-Kroko-Zipformer (Deutsch) als STT-Prototyp;
- [ ] Silero VAD / Wake Word separat;
- [ ] Piper German / Sherpa-ONNX als erste lokale TTS-Baseline;
- [ ] Pocket-TTS/Marmalade als Qualitäts- und Latenzvergleich;
- [ ] AudioTrack-Playback, Stop, Barge-in und Foreground Service testen.

### P5 – Agentenarchitektur
- [ ] ein zentraler Orchestrator;
- [ ] ein Tool Registry-/Permission-Gate;
- [ ] Kontextbudget und Memory;
- [ ] bestätigungspflichtige Aktionen;
- [ ] Resultat- und Effektverifikation;
- [ ] einheitliche Request-ID über Modell, Tools und Sprache.

### P6 – Geräteabnahme
- [ ] S25 vollständige Offline-Testserie;
- [ ] Tablet vollständige Offline-Testserie;
- [ ] Wärme-/Akku-Dauerlauf;
- [ ] App-Neustart, Modellneuladen, Prozesscrash und Wiederherstellung;
- [ ] getrennte Abnahmekriterien für Chat, Agent, STT, Audioverständnis und TTS.

---

## 13. Vorläufige Empfehlung

### Für den KI-Kern

GenieX verdient aufgrund des expliziten Snapdragon-8-Elite-/S25-Supports und der gemeinsamen GGUF-/NPU-/GPU-/CPU-Architektur einen frühen Prototyp. MNN bleibt ein ernsthafter Kandidat, vor allem wegen Gemma 4 E2B/E4B und multimodaler Modelle; aber die eigene Android-App nennt bisher OnePlus 13 und Xiaomi 14 Ultra als getestete Geräte. LiteRT-LM bleibt wichtig, weil es zum bestehenden Gemma-/Audio-Umfeld passt. Keine Runtime wird vor einem S25-Test zum alleinigen Sieger erklärt.

### Für Audio

Sherpa-ONNX ist der stärkste modulare Einstieg, weil STT, TTS, VAD und weitere Speech-Funktionen über eine Android-fähige lokale Laufzeit abgedeckt werden. Für Deutsch sollten wir zunächst Kroko Zipformer (STT) und Piper German (TTS) messen. Pocket-TTS/Marmalade und Qwen3-TTS sind Qualitätskandidaten für spätere Vergleiche.

### Für Crash-/Ressourcenarchitektur

Bram liefert das stärkste Beispiel für Prozess-Isolation und Hardware-Korrektheitsvalidierung. Kiora liefert das nützliche Prinzip eines gemeinsam genutzten InferenceCoordinators. Diese Muster sollten wir unabhängig und passend zu JARVIS nachbauen.

### Für den Agenten

PalmClaw und MobileClaw zeigen brauchbare Trennungen von Agentenloop, Kontext, Tools und Modellen. Gotcha ergänzt das Berechtigungs- und Auditmodell. JARVIS sollte diese Stärken verbinden, aber keine fremde App zum neuen monolithischen Unterbau machen.

---

## 14. Quellenregister

### Runtimes / Modelle
- Qualcomm GenieX: https://github.com/qualcomm/GenieX
- GenieX Android API: https://geniex.aihub.qualcomm.com/en/run/android/api-reference
- Qualcomm AI Hub Android Sample: https://github.com/qualcomm/ai-hub-apps/tree/release/geniex_chat_android
- MNN: https://github.com/alibaba/MNN
- MNN Android app: https://github.com/alibaba/MNN/tree/master/apps/Android/MnnLlmChat
- llama-droid: https://github.com/InquiringMinds-AI/llama-droid
- Google AI Edge Gallery: https://github.com/google-ai-edge/gallery
- PocketPal AI: https://github.com/a-ghorbani/pocketpal-ai

### Agenten / Android-Assistenten
- Bram: https://github.com/KuRue/bram
- Kiora: https://github.com/qhvssonic/kiora
- PalmClaw: https://github.com/ModalityDance/PalmClaw
- MobileClaw: https://github.com/ChenKuanSun/MobileClaw
- Gotcha: https://github.com/samosa-ai-com/Gotcha
- Droy: https://github.com/moonoops/Droy
- BindX: https://github.com/fasternfaster/bindx-platform

### Sprache / Audio
- Faraday: https://github.com/battlesbudz/Faraday
- Sherpa-ONNX: https://github.com/k2-fsa/sherpa-onnx
- Sherpa Transcript / German ASR: https://github.com/qutschwalze/meeting-transcriber-sherpa
- Marmalade TTS: https://github.com/maxwhipw/marmalade-tts-android
- Marmalade TTS F-Droid: https://f-droid.org/en/packages/app.marmalade.tts/
- VoxSherpa TTS: https://github.com/CodeBySonu95/VoxSherpa-TTS

### Community- und Geräteberichte
- Faraday Offline Voice Agent / Geräteerfahrungen: https://www.reddit.com/r/voiceagents/comments/1xhqt9q/i_built_a_fully_on_device_mobile_voice_agent/
- Valkyrie / Qwen3-TTS S25 Ultra: https://www.reddit.com/r/ShowYourApp/comments/1ynqprd/samsung_galaxy_s25_ultra_25_25_edge/
- S25 local LLM / PocketPal / Termux discussion: https://www.reddit.com/r/samsunggalaxy/comments/1jcozrs/upgraded_to_s25_from_s20_for_its_AI_features/
- Gotcha / permissions and tool safety discussion: https://www.reddit.com/r/SideProject/comments/1xd9e1l/built_an_ai_agent_that_controls_your_phone/

---

**Leitprinzip für J.A.R.V.I.S.:** Nicht die Anzahl der KI-Modelle oder Funktionen entscheidet über Qualität. Entscheidend ist, dass jeder Kanal einem klaren Besitzer, einer definierten Schnittstelle und einem überprüfbaren Lebenszyklus gehört. Wir müssen jederzeit wissen, welches Modell über welche Runtime welche Eingabe verarbeitet, welche Aktion ausgelöst und welche Ausgabe erzeugt hat – und was nach einem Fehler noch sicher weiterlaufen kann.
