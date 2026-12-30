# robotControl (macOS)

Unified native macOS control workstation for **Fairino FR3 Dual-Arm**, **Elephant Robotics myCobot 320 Pi**, and **LeRobot SO-101**.

`robotControl.app` runs both robot backends (`fairinoControl` on port `8010` and `lerobotControl` on port `8000`) inside a single native Swift/WKWebView window:

- **Zero-reload switching** between `FR3 Dual-Arm` (`Cmd+1`), `myCobot 320 Pi` (`Cmd+2`), and `SO-101` (`Cmd+3`)
- **Side-by-side Split View (`Cmd+4` / `Split`)** with draggable 50/50 divider (FR3/myCobot left, SO-101 right)
- **Persistent WebViews** — 3D MuJoCo/WebGL simulations, live cameras, and telemetry stay active while switching
- **Global Emergency Stop (`STOP ALL`)** via button, `Space`, or `Cmd + .` — halts both backends immediately
- **Quick browser views** for `Show`, `Kinematics`, and `Quest` WebXR of the active station

## Requirements

- macOS 13+ (Apple Silicon recommended)
- Xcode Command Line Tools (`xcode-select --install`)
- Python 3.10+

## Quick Start

```bash
mkdir -p ~/Developer && cd ~/Developer
git clone https://github.com/larshetzel/robotControl.git
cd robotControl
./robot.sh setup
./robot.sh app
```

`./robot.sh setup` automatically:
1. Clones the two companion backend repositories into `~/Developer/fairinoControl` and `~/Developer/lerobot`
2. Creates a shared Python virtual environment (`../lerobot/.env`) with `numpy`, `opencv-python-headless`, `mujoco`, and `lerobot`
3. Compiles and signs `dist/robotControl.app` (and installs it to `/Applications/robotControl.app` if writable)

*(Optional hardware packages: `../lerobot/.env/bin/pip install pymycobot` for myCobot 320 Pi hardware, or Fairino's SDK — FR3 also works out-of-the-box via stdlib XML-RPC and offline MuJoCo simulation.)*

## Commands

```bash
./robot.sh setup       # Clone backends, create Python .env, and build robotControl.app
./robot.sh app-build   # Rebuild dist/robotControl.app
./robot.sh app         # Launch robotControl.app
./robot.sh check       # Verify Python environment, backend paths, SDKs, and USB ports
```

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Cmd + 1` | Fairino FR3 Dual-Arm |
| `Cmd + 2` | myCobot 320 Pi |
| `Cmd + 3` | LeRobot SO-101 |
| `Cmd + 4` | Toggle Split View (FR3/myCobot \| SO-101) |
| `Cmd + .` or `Space` | **STOP ALL** (halts all connected robots & simulations) |
| `Cmd + R` | Reload active view |
