#!/bin/bash
# Stop / Notification hook: macOS notification naming WHICH chat it came from.
# Title = chat name (custom-title > ai-title > repo:short-id), subtitle = repo,
# body = the notification message, or the start of Claude's last reply.

input=$(cat)
source ~/.claude/hooks/lib.sh

event=$(field .hook_event_name)
transcript=$(field .transcript_path)
repo=$(basename "$(field .cwd)")
name=$(chat_name)

if [[ "$event" == "Notification" ]]; then
  body=$(field .message)
  sound="Ping"
else
  body=$(field .last_assistant_message)
  if [[ -z "$body" && -f "$transcript" ]]; then
    body=$(tail -n 200 "$transcript" | jq -r 'select(.type=="assistant") | .message.content[]? | select(.type=="text") | .text' 2>/dev/null | tail -c 400)
  fi
  body="Finished: ${body:-done}"
  sound="Glass"
fi
body=$(tr '\n' ' ' <<<"$body" | cut -c1-180)

# argv avoids AppleScript quoting breakage on quotes/backslashes in the text.
osascript - "$name" "$repo" "$body" "$sound" <<'EOF' >/dev/null 2>&1
on run argv
  display notification (item 3 of argv) with title (item 1 of argv) subtitle (item 2 of argv) sound name (item 4 of argv)
end run
EOF
exit 0
