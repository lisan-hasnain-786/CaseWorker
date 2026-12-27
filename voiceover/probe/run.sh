mkdir -p /tmp/P.app/Contents/MacOS; cp voiceover/probe/tabs.swift /tmp/main.swift
swiftc /tmp/main.swift -o /tmp/P.app/Contents/MacOS/P || exit 1
printf '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.tabs</string><key>CFBundleExecutable</key><string>P</string></dict></plist>' > /tmp/P.app/Contents/Info.plist
for m in controls controls-fka scroll scroll-fka noclip section follow manual hosted; do
  MODE=$m /tmp/P.app/Contents/MacOS/P > /tmp/$m.txt 2>&1 & p=$!; sleep 5
  for i in $(seq 1 20); do osascript -e 'tell application "System Events" to key code 48'; sleep 0.25; done
  pgrep -x P >/dev/null || head -5 /tmp/$m.txt
  kill $p; echo "TABS $m: $(grep FOCUS /tmp/$m.txt | sed 's/FOCUS //' | tr '\n' ' ')"
done
