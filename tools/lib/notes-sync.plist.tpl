<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Runs notes-sync every 15 minutes. Install: see "Notes vault" in README.md. -->
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.ai-setup.notes-sync</string>
  <key>ProgramArguments</key>
  <array>
    <string>@HOME@/bin/notes-sync</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin</string>
  </dict>
  <key>StartInterval</key>
  <integer>900</integer>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>@HOME@/Library/Logs/notes-sync.log</string>
  <key>StandardErrorPath</key>
  <string>@HOME@/Library/Logs/notes-sync.log</string>
</dict>
</plist>
