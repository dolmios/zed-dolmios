#!/bin/bash
# Sets the terminal title (Zed shows it as the thread name):
#   chat waits on you -> "[𝙰𝙲𝚃𝙸𝙾𝙽] <chat>"  (Unicode monospace letters)
#   chat is working   -> "<chat>"
input=$(cat)
source ~/.claude/hooks/lib.sh

case $(field .hook_event_name) in
  Stop|Notification) prefix="[𝙰𝙲𝚃𝙸𝙾𝙽] " ;;
  *)                 prefix="" ;;
esac

# Hooks run without a controlling tty: walk up to the first ancestor that has one.
pid=$PPID
while [[ $pid -gt 1 ]]; do
  tty=$(ps -o tty= -p "$pid" | tr -d ' ')
  [[ -n "$tty" && "$tty" != "??" ]] && break
  pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
done
[[ -w "/dev/$tty" ]] && printf '\033]0;%s%s\007' "$prefix" "$(chat_name)" > "/dev/$tty"
exit 0
