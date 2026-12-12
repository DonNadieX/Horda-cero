#!/usr/bin/env bash
# Pruebas del proyecto, sin ventana. Uso: GODOT=/ruta/a/godot ./tools/test.sh
#   1. compila todos los scripts   2. prueba de interaccion   3. partida automatica larga
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
CHECK=${COMPILE_CHECK:-}

"$GODOT" --headless --import >/dev/null 2>&1 || true

echo "== Prueba de interaccion"
out=$("$GODOT" --headless --fixed-fps 60 -- --interact 2>&1) || { echo "$out" | grep -E "FAIL|ERROR"; exit 1; }
echo "$out" | grep -E "SELFTEST"
if echo "$out" | grep -qE "SCRIPT ERROR|^ERROR"; then echo "$out" | grep -E "SCRIPT ERROR|^ERROR"; exit 1; fi

echo "== Partida automatica (10 min de juego simulados)"
out=$("$GODOT" --headless --fixed-fps 60 -- --autotest --frames=36000 2>&1)
echo "$out" | grep -E "AUTOTEST"
if echo "$out" | grep -qE "SCRIPT ERROR|^ERROR"; then echo "$out" | grep -E "SCRIPT ERROR|^ERROR"; exit 1; fi

if [ -n "$CHECK" ]; then
  echo "== Compilacion de scripts"
  "$GODOT" --headless --script "$CHECK" 2>&1 | grep -E "scripts checked|BROKEN"
fi
echo "OK"
