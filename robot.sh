#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
FAIRINO_DIR="$DIR/../fairinoControl"
LEROBOT_DIR="$DIR/../lerobot"

if [[ -x "$FAIRINO_DIR/.env/bin/python" ]]; then
  PY="$FAIRINO_DIR/.env/bin/python"
elif [[ -x "$LEROBOT_DIR/.env/bin/python" ]]; then
  PY="$LEROBOT_DIR/.env/bin/python"
else
  PY="$(command -v python3)"
fi

case "${1:-app}" in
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
        echo "  ERR: missing $d/gui.py"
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
    echo "Usage: ./robot.sh {app|app-build|check}"
    exit 1
    ;;
esac
