# robotControl

Einheitliche native macOS-App für **Fairino FR3 Dual-Arm**, **myCobot 320 Pi** und **LeRobot SO-101** im LarsHetzelLabs-Design.

`robotControl.app` fasst `fairinoControl` (Port `8010`) und `lerobotControl` (Port `8000`) in einem einzigen Fenster zusammen:

- **Sofortiger Wechsel ohne Neuladen** zwischen `FR3 Dual-Arm`, `myCobot 320 Pi` und `SO-101` (`Cmd+1`, `Cmd+2`, `Cmd+3`)
- **Split View (`Cmd+4` / `Split`)** – FR3/myCobot links und SO-101 rechts im 50/50-Layout mit ziehbarer Trennlinie
- **Zwei persistente WebViews** – Kameras, 3D-WebGL-Ansichten und laufende Simulationen bleiben beim Wechseln aktiv
- **Zentraler NOT-STOPP (`STOP ALL`)** per Button, `Space` oder `Cmd + .` – stoppt beide Backends gleichzeitig
- **Live-Statusindikatoren** für beide Backends (`2/2 READY`)
- **Direktzugriff** auf `Show`, `Kinematics` und `Quest` des jeweils aktiven Roboters
- **Kein Code-Duplikat**: Nutzt direkt `~/Developer/fairinoControl` und `~/Developer/lerobot` sowie deren gemeinsame Python-Umgebung (`.env`)

## Bauen & Starten

```bash
cd ~/Developer/robotControl
./robot.sh app-build   # Baut dist/robotControl.app und installiert nach /Applications/robotControl.app
./robot.sh app         # Startet die App
./robot.sh check       # Prüft Python-Umgebung, Pfade, SDKs und USB-Ports
```

## Tastenkürzel

| Kürzel | Aktion |
| :--- | :--- |
| `Cmd + 1` | Fairino FR3 Dual-Arm |
| `Cmd + 2` | myCobot 320 Pi |
| `Cmd + 3` | LeRobot SO-101 |
| `Cmd + 4` | Split View ein/aus (FR3/myCobot \| SO-101) |
| `Cmd + .` oder `Space` | **STOP ALL** (beide Backends) |
| `Cmd + R` | Aktive Ansicht neu laden |
