# JARVIS – App-Updates und dauerhafte Release-Signatur

## Ziel

JARVIS soll stabile App-Updates selbst finden, herunterladen und für die Installation vorbereiten. Die App verwendet dafür öffentliche GitHub-Releases. Ein Update wird nur angeboten, wenn Paket-ID und Release-Metadaten passen und der APK-Hash vor dem Start des Android-Installationsdialogs stimmt.

Das Verfahren benötigt keinen kostenpflichtigen Update-Dienst.

## Was „Update/Patch“ auf Android bedeutet

Android erlaubt einer normalen App nicht, ihren eigenen APK-Code oder eine andere App still im Hintergrund zu überschreiben. JARVIS kann den Ablauf aber weitgehend automatisieren:

1. JARVIS fragt das neueste stabile GitHub-Release ab.
2. JARVIS vergleicht Paket-ID und numerischen Versioncode mit der installierten App.
3. JARVIS lädt die vollständige APK in den privaten App-Cache.
4. Die native Android-Seite berechnet SHA-256 erneut und vergleicht den Wert aus dem Release-Manifest.
5. Bei passendem Hash öffnet JARVIS den Android-Systemdialog.
6. Der Nutzer bestätigt die Installation. Android prüft zusätzlich die APK-Signatur und übernimmt das Update.

Android führt das Paketupdate durch; App-Daten bleiben erhalten, wenn Paket-ID und Signaturschlüssel identisch sind. Die APK wird vollständig heruntergeladen. Es ist kein Binär-Deltapatcher, der einzelne Bytes einer installierten APK umschreibt.

## Preview und stabile App sind bewusst getrennt

| Typ | Paket-ID | Signatur | Zweck |
|---|---|---|---|
| Preview | `com.privateagent.private_agent.preview` | stabiler CI-Testschlüssel | parallele Entwicklung und Vorabtests |
| Stable | `com.privateagent.private_agent` | privater, dauerhaft aufzubewahrender Release-Schlüssel | erste reguläre Installation und alle späteren In-place-Updates |

Eine bereits installierte Preview-App kann nicht durch ein Stable-Release aktualisiert werden: Die Paket-IDs unterscheiden sich. Der Nutzer kann beide während der Entwicklung nebeneinander installieren. Die erste Stable-Version ist die Basis für alle späteren Updates.

## Einmalige Release-Schlüssel-Einrichtung

Der stabile Release-Schlüssel darf niemals in das Git-Repository, in einen Chat oder in ein normales App-Artefakt hochgeladen werden. Er gehört in einen sicheren lokalen Speicher und als GitHub Actions Secrets in das Repository.

Auf dem eigenen Debian-System einen dauerhaften Keystore erzeugen (das Passwort wird direkt von `keytool` abgefragt):

```bash
keytool -genkeypair -v \
  -keystore jarvis-release.jks \
  -storetype JKS \
  -keyalg RSA -keysize 4096 \
  -validity 10000 \
  -alias jarvis-release
```

Danach Base64 für das GitHub-Secret erzeugen:

```bash
base64 -w 0 jarvis-release.jks > jarvis-release.jks.b64
```

Die Datei `jarvis-release.jks` muss zusätzlich in einem verschlüsselten Offline-Backup gesichert werden. Ein Verlust oder Austausch dieses Schlüssels verhindert normale In-place-Updates für die bereits mit ihm veröffentlichte App.

In GitHub unter **Settings → Secrets and variables → Actions** diese vier Repository-Secrets anlegen:

| Secret | Inhalt |
|---|---|
| `JARVIS_RELEASE_KEYSTORE_BASE64` | vollständiger Inhalt von `jarvis-release.jks.b64` |
| `JARVIS_RELEASE_STORE_PASSWORD` | Keystore-Passwort |
| `JARVIS_RELEASE_KEY_ALIAS` | `jarvis-release` |
| `JARVIS_RELEASE_KEY_PASSWORD` | Passwort des Schlüssels |

Passwörter oder Keystore-Dateien nicht in den Quellcode, in `key.properties`, in ein Issue oder in einen Chat kopieren. Der Release-Workflow erzeugt `android/key.properties` nur auf dem GitHub-Runner und entfernt den Keystore nach dem Build.

## Einen Stable-Release veröffentlichen

1. Die gewünschten Änderungen müssen zuerst in `master` gemergt sein.
2. In `pubspec.yaml` Version und Versioncode erhöhen, zum Beispiel `version: 1.2.1+4`.
3. Einen passenden Tag auf dem gemergten Commit erstellen, z. B. `v1.2.1`.
4. Der Workflow `.github/workflows/release-android-stable.yml` führt Analyse und Tests aus, baut die Stable-Variante mit dem privaten Schlüssel und veröffentlicht APK, `jarvis-update.json` und `SHA256SUMS als GitHub Release.

Der Tag muss genau zur Versionsangabe in `pubspec.yaml` passen. Der Workflow akzeptiert nur Commits, die bereits in `master` enthalten sind. Ohne alle vier Release-Secrets schlägt er bewusst fehl; es gibt keinen Fallback auf den Debug-Schlüssel.

## Update-Prüfung in JARVIS

Die Einstellungen enthalten den Bereich „JARVIS App Updates“. Die Prüfung nutzt `/releases/latest`, ignoriert Preview-/Draft-Versionen und verlangt:

- Paket-ID `com.privateagent.private_agent`
- einen numerisch höheren `versionCode`
- eine HTTPS-Datei aus GitHub Releases
- ein gültiges APK-Dateimuster
- einen 64-stelligen SHA-256-Wert

Die native Android-Seite kontrolliert zusätzlich, dass die APK im privaten Update-Cache liegt und dass der Datei-Hash übereinstimmt. Erst dann wird der Android-Installer geöffnet. Android prüft beim eigentlichen Installieren nochmals den Signaturschlüssel. Ein APK-Hash allein ersetzt keine Signaturprüfung.

## Android-Berechtigung

Beim ersten Update kann Android JARVIS auffordern, die Berechtigung „Unbekannte Apps installieren“ für JARVIS zu erlauben. Das wird einmalig in den Android-App-Informationen bestätigt. Die Installation jeder neuen Version muss weiterhin im Android-Systemdialog bestätigt werden.

## Noch nicht automatisch erledigt

- Die vier GitHub Secrets müssen vom Repository-Eigentümer eingerichtet werden.
- Ein Stable-Keystore muss erstellt und offline gesichert werden.
- Ein erster Stable-Release muss nach dem Merge erstellt werden.
- Ein echtes Geräteupdate auf dem Galaxy S25 muss mit zwei aufeinanderfolgenden Stable-Versionen getestet werden.

Bis diese Punkte abgeschlossen sind, sind CI-Preview-APKs weiterhin Testartefakte und kein automatischer Produktions-Updatekanal.
