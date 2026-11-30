#!/bin/bash
# Device test script for Fase 3
set -e
godot --headless --export-release "Android Debug" build/quiosque-fase3-release.apk
adb install -r build/quiosque-fase3-release.apk
adb shell am start -W -a android.intent.action.VIEW -d "com.openbot.quiosque://auth-callback#access_token=TEST&refresh_token=TEST" com.openbot.quiosque
echo "Deep-link test triggered"
