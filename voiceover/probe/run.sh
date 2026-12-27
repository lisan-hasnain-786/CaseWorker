mkdir -p /tmp/P.app/Contents/MacOS /tmp/src; cp voiceover/probe/tabs.swift /tmp/src/main.swift; cp voiceover/probe/KeyControls.swift /tmp/src/
swiftc /tmp/src/*.swift -o /tmp/P.app/Contents/MacOS/P || exit 1
printf '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.tabs</string><key>CFBundleExecutable</key><string>P</string></dict></plist>' > /tmp/P.app/Contents/Info.plist
for m in now async later plain-id; do
  MODE=$m /tmp/P.app/Contents/MacOS/P > /tmp/$m.txt 2>&1 & p=$!; sleep 5
  for i in $(seq 1 40); do osascript -e 'tell application "System Events" to key code 48'; sleep 0.3; done
  kill $p; echo "TABS $m: $(grep FOCUS /tmp/$m.txt | sed 's/FOCUS //' | tr '\n' ' ')"; echo "TABS log: $(grep want /tmp/$m.txt | sort | uniq -c | tr '\n' ';')"
done
