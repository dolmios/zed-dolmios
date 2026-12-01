# Shared helpers for personal hooks. Source after reading the hook JSON into $input.
field() { jq -r "$1 // empty" <<<"$input"; }

# Chat name: custom-title > ai-title > repo:short-id.
chat_name() {
  local transcript cwd session name t
  transcript=$(field .transcript_path); cwd=$(field .cwd); session=$(field .session_id)
  if [[ -f "$transcript" ]]; then
    for t in custom-title ai-title; do
      name=$(grep "\"type\":\"$t\"" "$transcript" | tail -1 \
        | jq -r '.customTitle // .aiTitle // empty' 2>/dev/null)
      [[ -n "$name" ]] && break
    done
  fi
  echo "${name:-$(basename "${cwd:-$PWD}"):${session:0:8}}"
}
