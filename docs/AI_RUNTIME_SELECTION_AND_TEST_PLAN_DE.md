# Modulare lokale KI-Laufzeiten in JARVIS

**Stand: 20.12.2026**  
**Status: Architekturentscheidung vorbereitet – MNN-Integration noch nicht implementiert oder auf Geräten validiert.**

## 1. Ziel

JARVIS soll mehrere lokale KI-Laufzeiten parallel unterstützen. Der Benutzer wählt in den Einstellungen die aktive Laufzeit und das dazugehörige Modell. Ein späterer Wechsel darf weder das bisherige Modell löschen noch die andere Laufzeit überschreiben.

Die Auswahl der Laufzeit ist von der Auswahl des Modells zu trennen:

- **Modell:** die trainierten Gewichte und das Sprach-/Multimodal-Verhalten, beispielsweise Gemma 4 E4B.
- **Laufzeit / Engine:** die Software, die das Modell lädt und Inferenz ausführt, beispielsweise LiteRT-LM oder MNN.
- **Hardware-Backend:** CPU, GPU oder – sofern Modell, Laufzeit und Gerät es unterstützen – NPU.
- **Agenten-Werkzeuge:** JARVIS-Funktionen, die ein Modell vorschlagen kann. Die Laufzeit darf sensible Aktionen nicht eigenmächtig ausführen.

## 2. Bestätigter Ist-Stand

### LiteRT-LM – bereits in JARVIS integriert

- Aktuelle Projekt-Abhängigkeit: `com.google.ai.edge.litertlm:litertlm-android:0.21.0`.
- Android-Integration über Kotlin und `OnDeviceAiManager.kt`.
- Das Modell wird als `.litertlm`-Paket geladen.
- JARVIS enthält bereits Gerätespeicher-Erkennung, Modellwahl, Download mit Fortsetzungslogik, SHA-256-Prüfung, Speicherung im App-private-Verzeichnis sowie CPU-/GPU-Auswahl mit CPU-Ausweichweg.
- Gemma 4 E2B/E4B und ein kleines text-only-Profil sind im derzeitigen Modellkatalog hinterlegt.
- Bild- und Audioeingaben sind in JARVIS bereits über die lokale Modellbrücke verdrahtet; die aktuelle App akzeptiert je Anfrage höchstens ein Bild und einen Audio-Clip.
- Die native Tool-Calling-Funktion von LiteRT-LM ist in JARVIS derzeit noch nicht als kontrollierte Agenten-Werkzeugübergabe integriert. Die bestehende UI-Automatisierung bleibt deshalb separat und muss weiter durch JARVIS-Sicherheitsprüfungen laufen.

### MNN – noch nicht in JARVIS integriert

- MNN ist ein eigenständiges Open-Source-Inferenz-Framework von Alibaba unter Apache 2.0.
- Das aktuelle MNN-Framework-Release ist 3.6.2.
- Die offizielle MNN-Chat-Android-App 0.8.3 führt Gemma-4-E2B/E4B-Modellvarianten und multimodale Funktionen.
- MNN-Gemma-Modelle sind keine `.litertlm`-Dateien. Das E4B-Paket verwendet eine eigene Modellstruktur, unter anderem `llm.mnn`, `llm.mnn.weight`, Tokenizer-, Audio- und Visual-Komponenten.
- Die offizielle Android-App bindet MNN über C++/JNI ein. Ein einfacher Kotlin-Import oder ein bloßer Gradle-Eintrag reicht für die JARVIS-Integration nicht aus.
- Die MNN-Android-README fordert für den vollständigen multimodalen Build unter anderem `MNN_BUILD_LLM`, Transformer-Fusion, OpenCL, Vision- und Audio-Build-Optionen und ein passendes Android-NDK.
- Die offizielle MNN-Chat-App nennt OnePlus 13 und Xiaomi 14 Ultra als getestete Geräte. Eine stabile Funktion auf dem Galaxy S25 oder Lenovo darf daraus nicht abgeleitet werden.

## 3. Kosten, Modelle und Speicher

Beide Laufzeitprojekte sind Open Source und kostenlos nutzbar; MNN und LiteRT-LM stehen unter Apache 2.0. Das bedeutet nicht, dass jedes Modell automatisch unter derselben Lizenz steht. Für jedes herunterladbare Modell ist die Lizenz des Ursprungsmodells gesondert zu prüfen.

Die Engine-Bibliotheken lösen keine Cloud-Abrechnung aus. Es können dennoch Datenvolumen, Speicherverbrauch, Stromverbrauch und Entwicklungs-/Wartungsaufwand entstehen.

Die Modellpakete müssen je Engine getrennt gespeichert werden. Als aktueller Größenvergleich:

| Laufzeit | Gemma-4-E4B-Artefakt | Format |
|---|---:|---|
| LiteRT-LM | ca. 3,66 GB | `.litertlm` |
| MNN | ca. 5,54 GB | MNN-Modellordner mit mehreren Dateien |

Diese Paketgrößen sind die jeweils veröffentlichten Artefakte, kein kontrollierter Qualitäts- oder Leistungsbenchmark. Unterschiede können aus Export, Quantisierung und zusätzlichen Komponenten entstehen. Es ist nicht zulässig, ein Engine-Artefakt als Modell für die andere Engine wiederzuverwenden.

Regeln:

1. Keine Modellgewichte in die APK einbetten.
2. Jedes Modell nur nach ausdrücklicher Download-Aktion des Benutzers laden.
3. Pro Engine und Modell eine eigene Verzeichnisstruktur, Versionskennung und SHA-256-Prüfung führen.
4. Eine Laufzeit beim Wechsel sauber entladen, bevor die andere initialisiert wird.
5. Andere installierte Engine-Modelle niemals beim Wechsel löschen.
6. Speicherbedarf vor dem Download anhand des tatsächlichen Pakets und eines Sicherheitsabstands anzeigen.
7. Keine automatische Cloud-Ausweichverarbeitung, wenn ein lokales Modell oder eine lokale Engine fehlschlägt.

## 4. Zielarchitektur

JARVIS bekommt eine gemeinsame Laufzeit-Schnittstelle mit getrennten Implementierungen:

- `LocalAiRuntime`: gemeinsamer Vertrag für Status, Fähigkeiten, Laden, Entladen, Textgenerierung, Medienverarbeitung, Streaming, Fehler und Messwerte.
- `LiteRtRuntimeAdapter`: kapselt den bestehenden LiteRT-LM-Manager, ohne die vorhandene funktionierende Implementierung unnötig umzuschreiben.
- `MnnRuntimeAdapter`: eigener Android-/JNI-Adapter für MNN. Native Bibliotheken und MNN-Modellpakete werden separat gebaut, versioniert und geprüft.
- `LocalAiRuntimeRegistry`: meldet verfügbare Engines und ihre nachgewiesenen Fähigkeiten.
- `LocalAiRuntimeSettings`: speichert die ausgewählte Engine getrennt von der Modell-ID.
- `LocalAiModelStore`: verwaltet Downloads, Prüfsummen, Speicherbedarf und Installationszustand je Engine.
- `RuntimeComparisonHarness`: führt denselben Testsatz gegen beide Engines aus und speichert vergleichbare Messdaten.

Die Modellverwaltung darf keine globale Modell-ID mehr annehmen, ohne die Engine zu berücksichtigen. Ein Modell wird eindeutig über `runtimeId + modelId + artifactRevision` identifiziert.

## 5. Gemeinsame Sicherheitsregeln

- Das Modell darf Werkzeugaufrufe vorschlagen, aber nicht selbstständig sensible Aktionen ausführen.
- JARVIS bleibt alleiniger Besitzer der Aktionsfreigabe. Kontakte, SMS, Nachrichtenversand, Käufe, Einstellungen, Accessibility-Aktionen, Kamera, Mikrofon und Datei-Löschungen behalten die bestehende sichtbare Bestätigung.
- Kein automatischer Wechsel zu kostenpflichtigen Cloud-Anbietern.
- Ein Fehler einer lokalen Engine darf nicht stillschweigend Prompts oder Medien an einen Cloud-Dienst übertragen.
- Modell-/Engine-Wechsel müssen laufende Generierung beenden oder sicher abschließen und den Engine-Zustand sauber freigeben.
- Alle Engine-Aufrufe müssen serialisiert und abbrechbar sein; native Ressourcen dürfen nicht während einer aktiven Inferenz freigegeben werden.
- Pro Engine werden Bibliotheksversion, Modellrevision, Quantisierung, Backend und Konfiguration im Diagnosebericht erfasst.

## 6. Vergleichstest – gleiche Aufgaben, nachvollziehbare Resultate

Die Bewertung darf nicht nur Tokens pro Sekunde messen. Für jede Engine werden getrennt erfasst:

1. **Antwortqualität:** Fakten, Logik, Konsistenz und Relevanz.
2. **Reasoning:** mehrstufige Aufgaben, Rechenwege und Schlussfolgerungen.
3. **Programmierung:** Fehlerdiagnose, Codeänderungen und Erklärungen.
4. **Deutsch:** Verständnis, Grammatik, Stiltreue und lange Texte.
5. **Kontext:** Mehrfachdialog, Beibehaltung von Anweisungen und lange Konversationen.
6. **Multimodal:** identische Bild- und Audio-Testfälle.
7. **Strukturierte Ausgaben:** gültiges JSON und genaues Schema.
8. **Werkzeugauswahl:** richtiger JARVIS-Befehl, korrekte Parameter, keine erfundenen Aktionen.
9. **Zuverlässigkeit:** Abstürze, leere Antworten, Timeouts und reproduzierbare Ergebnisse.
10. **Leistung:** Kaltstart, Zeit bis zum ersten Token, Tokens/s, RAM-Spitze, Speicherbedarf, Temperaturverlauf und Akkuverbrauch.

### Fairnessbedingungen

- Möglichst dieselbe Gemma-4-Basisversion und derselbe Tokenizer/Chat-Template-Stand.
- Quantisierungsformat und Bitbreite werden dokumentiert; ungleiche Artefakte werden nicht als identischer Quantisierungstest ausgegeben.
- Gleiche Testprompts, gleiche Systemanweisung, gleiche Kontextlänge und vergleichbare Sampling-Einstellungen.
- Für reproduzierbare Qualitätstests Temperatur auf 0 setzen, soweit das jeweilige Modell dies unterstützt; Abweichungen protokollieren.
- Mindestens drei Wiederholungen für Laufzeitmessungen; Median und Streuung berichten.
- Qualität wird anhand erwarteter Kriterien bewertet, nicht nur durch subjektiven Eindruck.
- Der Testbericht trennt automatisch gemessene Werte, menschliche Qualitätsbewertung und nicht getestete Eigenschaften.

### Teststufen

- **Stufe A – CI:** Gradle-/NDK-Build, Kotlin-/C++-Build, Dart-Analyse, Unit-Tests, Paket- und Lizenzprüfung.
- **Stufe B – Geräte-Smoke-Test:** Laden, Entladen, Textdialog, Abbruch, Speicherfreigabe und Wechsel auf dem Samsung S25.
- **Stufe C – Funktionsvergleich:** Text, Reasoning, Code, Deutsch, Bild, Audio und strukturierte Ausgaben.
- **Stufe D – Dauerlast:** längere Dialoge, Temperatur, Akku, Speicherdruck und Wiederaufnahme nach App-Neustart.
- **Stufe E – Lenovo:** separates RAM-Profil und Funktionsumfang entsprechend dem tatsächlich erkannten Gerät; keine E4B-Ausführung auf einem 4-GB-Profil erzwingen.

## 7. Geplante Benutzeroberfläche

Unter **Einstellungen → AI Intelligence Engine → Lokale KI**:

- Auswahl der Laufzeit: LiteRT-LM oder MNN.
- Status jeder Laufzeit: verfügbar, nicht installiert, inkompatibel, Fehler oder geladen.
- Modellliste pro Engine mit Größe, Fähigkeiten, Quantisierung und freiem Speicher.
- Download, Pause/Fortsetzen, Integritätsprüfung, Entladen und Löschen je Modell.
- Aktive Hardware-Backend-Anzeige.
- Vergleichsansicht für gespeicherte Benchmark-Runs.
- Hinweis, ob eine Funktion für die ausgewählte Engine/Modell-Kombination tatsächlich verfügbar ist.

Nicht verfügbare oder nicht getestete Funktionen werden als solche angezeigt. Die Oberfläche darf keine nicht implementierten Fähigkeiten als aktiv darstellen.

## 8. Umsetzung in Releases

1. **Stabilität:** bestehende LiteRT-LM-Implementierung, sichere Modellauswahl und Downloadprozess erhalten.
2. **Abstraktion:** gemeinsame Laufzeit-Schnittstelle einführen und LiteRT dahinter kapseln.
3. **MNN-native Integration:** MNN 3.6.2 ARM64-Build mit CMake/NDK, JNI-Brücke, eigener Modellstore und verifizierter E4B-Download.
4. **Gleichwertige Funktionen:** Text, Verlauf, Streaming, Bild und Audio implementieren und testen. MNN bleibt experimentell, bis diese Tests bestanden sind.
5. **Auswahl und Vergleich:** Engine-Umschaltung, Benchmark-Harness und Ergebnisansicht freischalten.
6. **Gerätefreigabe:** S25 und später Lenovo separat testen. Eine CI-grüne APK gilt nicht als Gerätetest.

## 9. Quellen

- MNN Framework: https://github.com/alibaba/MNN
- MNN Android Chat 0.8.3: https://github.com/alibaba/MNN/tree/master/apps/Android/MnnLlmChat
- MNN Gemma 4 E4B Export: https://huggingface.co/taobao-mnn/gemma-4-E4B-it-MNN
- LiteRT-LM: https://github.com/google-ai-edge/LiteRT-LM
- LiteRT-LM Releases: https://github.com/google-ai-edge/LiteRT-LM/releases
- Gemma 4 mit LiteRT-LM: https://developers.google.com/edge/litert-lm/models/gemma-4

---

**Wichtige Einordnung:** Dieses Dokument beschreibt die Zielarchitektur und den Implementierungsplan. MNN ist damit noch nicht in JARVIS eingebaut. Erst nach echter Android-Integration, CI und S25-Gerätetests darf die MNN-Auswahl in der App als verfügbar erscheinen.
