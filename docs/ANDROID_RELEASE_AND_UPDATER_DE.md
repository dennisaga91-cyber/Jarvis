# JARVIS Android – Stable Releases und In-App-Updater

## 1. Zwei getrennte App-Varianten

- **Preview:** Paket-ID `com.privateagent.private_agent.preview`; Debug-Signatur aus dem CI-Preview-Schlüssel. Für Entwicklungs- und Testbuilds.
- **Stable:** Paket-ID `com.privateagent.private_agent`; dauerhafte private Release-Signatur. Nur diese Variante ist für den offiziellen In-App-Updater freigegeben.

Eine Preview-Installation wird nicht über ein Stable-Paket aktualisiert. Android behandelt sie als eigene App. Die erste Stable-Version muss einmalig installiert werden.

## 2. Dauerhaften Release-Schlüssel erstellen

Der Release-Schlüssel wird auf deinem eigenen Debian-System erzeugt, nicht im öffentlichen Repository und nicht auf GitHub.

Falls `keytool` noch fehlt, installiere in Debian zunächst ein JDK und OpenSSL:

```bash
apt update
apt install -y default-jdk-headless openssl
```

Danach im JARVIS-Repository:

```bash
bash tool/create_release_keystore.sh
```

Das Skript legt den Keystore unter `~/.jarvis-signing/jarvis-release.jks` an. Es überschreibt keinen bereits vorhandenen Keystore und gibt weder Base64-Inhalt noch Passwörter aus. Wähle starke, getrennte Passwörter. Ohne exakt denselben privaten Schlüssel können spätere APK-Versionen nicht als Update über die bestehende Installation installiert werden.

**Den Keystore niemals committen, in ein öffentliches ZIP legen oder im Chat teilen.**

### Offline-Sicherung und Wiederherstellung

Lege nach der Erzeugung eine verschlüsselte Offline-Sicherung des Keystores an, getrennt von den Passwörtern. Bewahre mindestens eine zweite Sicherung an einem separaten sicheren Ort auf. Gib den Keystore-Inhalt nicht mit `cat`, `base64` oder ähnlichen Befehlen auf dem Terminal aus.

Zur Wiederherstellung kopiere die Offline-Sicherung zurück, ohne eine vorhandene Datei zu überschreiben:

```bash
install -d -m 700 "$HOME/.jarvis-signing"
test ! -e "$HOME/.jarvis-signing/jarvis-release.jks"
install -m 600 <OFFLINE-SICHERUNG> "$HOME/.jarvis-signing/jarvis-release.jks"
keytool -list -keystore "$HOME/.jarvis-signing/jarvis-release.jks" -alias jarvis-release
```

`keytool` fragt das Passwort verdeckt ab. Vergleiche den ausgegebenen öffentlichen Zertifikatsfingerabdruck mit dem dokumentierten Release-Fingerabdruck. Bei fehlgeschlagener Prüfung die wiederhergestellte Datei nicht für einen Release verwenden.

## 3. Geschützte GitHub-Actions-Umgebung

Richte im Repository unter **Settings → Environments** die Umgebung `jarvis-stable-release` ein. Aktiviere erforderliche Freigaben und beschränke die erlaubten Tags/Branches auf den geprüften Stable-Release-Prozess. Die Umgebung ist noch manuell einzurichten; dieses Repository enthält keine erzeugten Secrets.

Lege die folgenden **Environment-Secrets** in genau dieser Umgebung an:

| Secret | Quelle |
|---|---|
| `ANDROID_RELEASE_KEYSTORE_BASE64` | Keystore als Base64-Datenstrom, direkt an `gh secret set` übergeben |
| `ANDROID_RELEASE_STORE_PASSWORD` | verdeckt eingegebenes Keystore-Passwort |
| `ANDROID_RELEASE_KEY_ALIAS` | `jarvis-release` |
| `ANDROID_RELEASE_KEY_PASSWORD` | verdeckt eingegebenes Key-Passwort |

Verwende für den Keystore-Transfer eine bereits angemeldete, vertrauenswürdige GitHub-CLI-Sitzung. Der folgende Datenstrom zeigt den Keystore nicht im Terminal an:

```bash
base64 "$HOME/.jarvis-signing/jarvis-release.jks" |
  gh secret set ANDROID_RELEASE_KEYSTORE_BASE64 \
    --env jarvis-stable-release \
    --repo dennisaga91-cyber/Jarvis
```

Lege die Passwort-Secrets jeweils mit der verdeckten Eingabeaufforderung von `gh secret set` an; verwende kein `--body`, keine Shell-Argumente mit Passwortwerten und keine Ausgabeumleitung in Klartextdateien. Falls keine bereits autorisierte CLI-Sitzung besteht, halte an und verwende später einen vom Besitzer freigegebenen sicheren Transferweg. Der Workflow injiziert Secrets nur in die Schritte, die sie benötigen, und der Release-Job wartet auf die Freigabe der geschützten Umgebung.

## 4. Ein Stable-Release veröffentlichen

Vor einem Release muss `pubspec.yaml` eine neue Version und einen höheren Build-Code enthalten, zum Beispiel:

```yaml
version: 1.2.1+4
```

Danach müssen Änderungen auf dem vorgesehenen Branch gemergt und die Stable-Version mit einem passenden Tag versehen werden:

```bash
git tag v1.2.1
git push origin v1.2.1
```

Der Workflow `.github/workflows/jarvis-stable-release.yml`:
1. prüft Tag und `pubspec.yaml`,
2. verlangt alle vier Secrets,
3. führt Flutter-Analyse und Tests aus,
4. baut ausschließlich den Stable-Flavor,
5. erzeugt SHA-256 und Zertifikats-Fingerabdruck,
6. veröffentlicht APK und `jarvis-update.json` als GitHub Release.

Fehlt ein Secret oder stimmt der Tag nicht mit der App-Version überein, schlägt der Release absichtlich fehl.

## 5. In-App-Update

In JARVIS unter **Settings → JARVIS Software-Updates**:
1. „Nach Updates suchen“ lädt die neueste offizielle GitHub-Release-Information.
2. JARVIS prüft Paket-ID, höheren Versionscode, Release-Manifest und Signatur-Fingerabdruck.
3. „Herunterladen & installieren“ lädt die vollständige APK in den privaten Cache und prüft SHA-256.
4. Die native Android-Seite prüft die APK erneut, einschließlich Paketname, Version und Signatur.
5. Android öffnet den System-Installationsdialog. Du bestätigst die Aktualisierung dort.

Beim Update einer Stable-Version mit identischer Paket-ID und demselben Signaturschlüssel bleiben installierte App und private App-Daten erhalten. JARVIS muss nicht vorher deinstalliert werden.

## 6. Warum kein stiller Patch?

Eine normale Android-App darf ihr eigenes APK nicht heimlich überschreiben oder beliebige Binärdateien in die installierte Anwendung injizieren. Android verlangt die System-Installationsfreigabe und eine gültige Signatur.

Die Update-Datei ist deshalb eine vollständige APK, wird aber von Android **als Update über der vorhandenen App** installiert. Ein Delta-/Binary-Patch würde die Bereitstellung komplizierter machen und müsste am Ende ebenfalls ein gültiges, mit demselben Schlüssel signiertes Paket ergeben. Für JARVIS ist das vollständige Release-APK zunächst der verlässlichere Weg.

## 7. Noch nicht freigegeben

- Der Release-Workflow kann erst nach Hinterlegung des dauerhaften privaten Release-Schlüssels ein Stable-APK veröffentlichen.
- Ein Stable-Release wurde in diesem Arbeitsstand noch nicht publiziert.
- Die In-App-Update-Funktion muss nach dem ersten Stable-Release auf dem Samsung Galaxy S25 real getestet werden.
- Preview-APKs sind weiterhin Testpakete und nicht die offizielle Update-Basis.

Die Android-Plattform kann App-Updates selbst installieren, wenn Paket-ID und Signatur übereinstimmen und der Nutzer den Systemdialog bestätigt. Der Updater prüft dies vor dem Öffnen des Installers.
