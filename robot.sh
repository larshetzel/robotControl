#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
PARENT="$(cd "$DIR/.." && pwd)"
FAIRINO_DIR="$PARENT/fairinoControl"
LEROBOT_DIR="$PARENT/lerobot"

if [[ -x "$FAIRINO_DIR/.env/bin/python" ]]; then
  PY="$FAIRINO_DIR/.env/bin/python"
elif [[ -x "$LEROBOT_DIR/.env/bin/python" ]]; then
  PY="$LEROBOT_DIR/.env/bin/python"
else
  PY="$(command -v python3)"
fi

setup_all() {
  echo "==> Checking companion backend repositories in $PARENT"
  if [[ ! -d "$FAIRINO_DIR" ]]; then
    git clone https://github.com/larshetzel/FairinoDualarm_Mycobot320piControl.git "$FAIRINO_DIR"
  else
    echo "  OK: $FAIRINO_DIR already exists"
  fi

  if [[ ! -d "$LEROBOT_DIR" ]]; then
    git clone https://github.com/larshetzel/lerobot_platform.git "$LEROBOT_DIR"
  else
    echo "  OK: $LEROBOT_DIR already exists"
  fi

  if [[ ! -x "$LEROBOT_DIR/.env/bin/python" ]]; then
    echo "==> Creating Python virtual environment in $LEROBOT_DIR/.env"
    PY_BIN="$(command -v python3.10 || command -v python3)"
    "$PY_BIN" -m venv "$LEROBOT_DIR/.env"
    "$LEROBOT_DIR/.env/bin/pip" install --upgrade pip
    "$LEROBOT_DIR/.env/bin/pip" install numpy opencv-python-headless mujoco "lerobot==0.4.4"
  else
    echo "  OK: Python environment $LEROBOT_DIR/.env already exists"
  fi

  echo "==> Building robotControl.app"
  "$DIR/mac_app/build.sh"
  echo "Done! Launch with: ./robot.sh app"
}

case "${1:-app}" in
  setup)
    setup_all
    ;;
  app-build)
    exec "$DIR/mac_app/build.sh"
    ;;
  app)
    [[ -d "$DIR/dist/robotControl.app" ]] || "$DIR/mac_app/build.sh"
    open "$DIR/dist/robotControl.app"
    ;;
  check)
    echo "Python: $PY ($($PY --version 2>&1))"
    for d in "$FAIRINO_DIR" "$LEROBOT_DIR"; do
      if [[ -f "$d/gui.py" ]]; then
        echo "  OK : $d/gui.py"
      else
        echo "  ERR: missing $d/gui.py (run ./robot.sh setup)"
      fi
    done
    "$PY" -c "
for mod in ('numpy', 'cv2', 'fairino', 'pymycobot', 'lerobot', 'mujoco'):
    try:
        __import__(mod)
        print('  OK :', mod)
    except Exception:
        print('  ---:', mod, '(optional)')
"
    echo "USB serial devices:"
    ls -1 /dev/tty.usb* /dev/cu.usb* 2>/dev/null || echo "  (none)"
    ;;
  *)
    echo "Usage: ./robot.sh {setup|app|app-build|check}"
    exit 1
    ;;
esac
