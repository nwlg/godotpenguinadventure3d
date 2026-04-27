#!/usr/bin/env bash
set -e

GODOT="/home/bitvision/usr/apps/godot/Godot_v4.6.1-stable_linux.x86_64"
PRESET="Quest3 Debug"
APK="builds/quest3-debug.apk"
PACKAGE="com.bitvision.penguintestvr"
ACTIVITY="com.godot.game.GodotAppLauncher"

cd "$(dirname "$0")"

# Check ADB device
echo "=== Comprobando dispositivo ADB ==="
if ! adb devices | grep -q "device$"; then
    echo "ERROR: No hay ningún dispositivo ADB autorizado."
    echo "Conecta el casco y acepta el diálogo de autorización ADB."
    exit 1
fi

# Stop running game
echo "=== Parando juego en el casco ==="
adb shell am force-stop "$PACKAGE" 2>/dev/null || true

# Export
echo "=== Exportando APK ==="
"$GODOT" --headless --export-debug "$PRESET" "$APK"

# Install
echo "=== Instalando APK ==="
adb install -r "$APK"

# Launch
echo "=== Lanzando juego ==="
adb shell am start -n "$PACKAGE/$ACTIVITY"

echo "=== Listo ==="
