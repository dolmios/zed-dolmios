#!/bin/bash
# Spotify now-playing card for Zed's terminal. Controls the desktop app with AppleScript.
# Keys: space play/pause, n next, p previous, s shuffle, +/- volume.
# History: every song the player sees goes in ~/.config/zed/spotify-history.tsv and shows beside the
# card (or under it in a narrow panel), 5 songs a page: 1-5 play, left/right arrows page.
# Mouse clicks on the buttons also work when the terminal forwards them.

# Runs AppleScript through a background-only app bundle. Plain osascript registers as a
# foreground app on each call, which flashes a second Zed icon in the Dock every second.
# bootstrap.sh builds it into build/ next to this script.
CTL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/build/SpotifyCtl.app/Contents/MacOS/spotifyctl"

sp() { "$CTL" "tell application \"Spotify\" to $1" >/dev/null 2>&1; }

state() {
  "$CTL" "$(cat <<'EOF'
if application "Spotify" is not running then return "off"
tell application "Spotify"
  if player state is stopped then return "stopped"
  set t to current track
  return (name of t) & "|" & (artist of t) & "|" & (album of t) & "|" & ((player position) as integer) & "|" & ((duration of t) div 1000) & "|" & (player state as string) & "|" & sound volume & "|" & shuffling & "|" & (id of t) & "|" & (artwork url of t)
end tell
EOF
)" 2>/dev/null
}

DIM='\033[2m'
BOLD='\033[1m'
REV='\033[7m' # buttons: the theme's colours swapped
RST='\033[0m'
PW=66         # now-playing pane width, border included
ART_W=2       # album art: 2 columns by 1 row, inline before the title
# time, track uri, name, artist. Lives outside the repo: it is personal listening data.
HIST="${SPOTIFY_HISTORY:-$HOME/.config/zed/spotify-history.tsv}"

POLL=3       # seconds between Spotify reads
last_poll=0 force_poll=1
name='' play='' pos=0 poll_pos=0 dur=0
cols=0 lines=0
resized=1     # set by SIGWINCH; the next draw re-reads the size and clears the screen
shuf=''       # last shuffle state read, so the shuffle key can set the opposite value
buttons=''    # "start:end:action" column ranges on the button row, for mouse clicks
btn_row=7
c=0           # next free column on the button row
art_url='' art=''
last_id=''
hist_count=$(cat "$HIST" 2>/dev/null | wc -l | tr -d ' ')
hist_page=0
hist_drawn='' # what the history pane shows now; it redraws only when this changes
hist_uris=()  # track uris of the listed songs, 1-based by key

mmss() { printf '%d:%02d' $(($1 / 60)) $(($1 % 60)); } # prints m:ss, no subshell needed
repeat() { local i; for ((i = 0; i < $2; i++)); do printf '%s' "$1"; done; }
at() { printf '\033[%d;%dH' "$1" "$2"; }
# span <row> <col> <width>: clears a span, then sits at its start.
span() { at "$1" "$2"; printf '%*s' "$3" ''; at "$1" "$2"; }

# button <label> <action> [style]: draws a button at column c, records its click range,
# then moves c past it. The default style is reverse video.
button() {
  at "$btn_row" "$c"; printf "${3-$REV}%s${RST}" "$1"
  buttons="$buttons $c:$((c + ${#1} - 1)):$2"
  c=$((c + ${#1} + 1))
}

# card <top row> <width> <title> [divider col]: rounded border, 8 rows high.
card() {
  local top=$1 w=$2 title=$3 div=$4 r
  at "$top" 1; printf "${DIM}╭─${RST} %s ${DIM}" "$title"; repeat '─' $((w - 5 - ${#title})); printf "╮${RST}"
  for ((r = top + 1; r < top + 7; r++)); do
    at "$r" 1; printf "${DIM}│${RST}"; at "$r" "$w"; printf "${DIM}│${RST}"
    [ -n "$div" ] && { at "$r" "$div"; printf "${DIM}│${RST}"; }
  done
  at $((top + 7)) 1; printf "${DIM}╰"; repeat '─' $((w - 2)); printf "╯${RST}"
  [ -n "$div" ] && { at "$top" "$div"; printf "${DIM}┬${RST}"; at $((top + 7)) "$div"; printf "${DIM}┴${RST}"; }
}

# log <uri> <name> <artist>: appends a song when the track changes, unless it is already
# the newest entry (the player restarted mid-song).
log() {
  [ -n "$1" ] && [ "$1" != "$last_id" ] || return
  last_id=$1
  [ "$(tail -n 1 "$HIST" 2>/dev/null | cut -f2)" = "$1" ] && return
  printf '%s\t%s\t%s\t%s\n' "$(date '+%Y-%m-%d %H:%M')" "$1" "$2" "$3" >>"$HIST"
  hist_count=$((hist_count + 1))
  if ((hist_count > 1000)); then
    tail -n 500 "$HIST" >"$HIST.tmp" && mv "$HIST.tmp" "$HIST"; hist_count=500
  fi
}

# hist_view <row> <col> <width>: page hist_page of earlier songs, 5 a page, newest first.
# The header goes on <row>, the songs on the 5 rows under it.
hist_view() {
  local row=$1 col=$2 w=$3 total pages i=0 when uri name artist item
  total=$((hist_count - 1)) # the newest entry is the current song
  ((total < 0)) && total=0
  pages=$(((total + 4) / 5)); ((pages < 1)) && pages=1
  ((hist_page >= pages)) && hist_page=$((pages - 1))
  ((hist_page < 0)) && hist_page=0
  [ "$hist_drawn" = "$row:$col:$w:$hist_count:$hist_page" ] && return
  hist_drawn="$row:$col:$w:$hist_count:$hist_page"

  hist_uris=()
  span "$row" "$col" "$w"; printf "${BOLD}Recent${RST} ${DIM}%d/%d · 1-5 play · ←/→ page${RST}" $((hist_page + 1)) "$pages"
  for ((i = 1; i <= 5; i++)); do span $((row + i)) "$col" "$w"; done
  i=0
  while IFS=$'\t' read -r when uri name artist; do
    i=$((i + 1)); hist_uris[i]=$uri
    item="$name · $artist"
    at $((row + i)) "$col"; printf "${REV} %s ${RST} %s" "$i" "${item:0:w-11}"
    at $((row + i)) $((col + w - 5)); printf "${DIM}%s${RST}" "${when:11}"
  done < <(sed '$d' "$HIST" 2>/dev/null | tail -r | sed -n "$((hist_page * 5 + 1)),$((hist_page * 5 + 5))p")
  ((i == 0)) && { at $((row + 1)) "$col"; printf "${DIM}%s${RST}" "No earlier songs yet."; }
}

# now_view <width>: title, progress and buttons inside the now-playing pane.
now_view() {
  local tw=$1 w filled sub icon
  if [ "$url" != "$art_url" ]; then art_url=$url; art=$("$CTL" --art "$url" "$ART_W" 2>/dev/null); fi
  at 2 4; printf '%s' "$art"
  span 2 $((ART_W + 5)) $((tw - ART_W - 1)); printf "${BOLD}%s${RST}" "${name:0:tw-ART_W-1}"
  sub="$artist · $album"
  span 3 $((ART_W + 5)) $((tw - ART_W - 1)); printf "${DIM}%s${RST}" "${sub:0:tw-ART_W-1}"

  w=$((tw - 14))
  filled=0; ((dur > 0)) && filled=$((pos * w / dur))
  span 5 4 "$tw"; [ "$pos" -lt 600 ] && printf ' '; mmss "$pos"; printf '  '
  repeat '━' "$filled"; printf "${DIM}"; repeat '─' $((w - filled))
  printf "${RST}  "; mmss "$dur"

  buttons=''
  span "$btn_row" 4 "$tw"
  c=4
  icon='⏸'; [ "$play" = paused ] && icon='▶'
  button ' ⏮ p ' prev
  button " $icon space " playpause
  button ' ⏭ n ' next
  if [ "$shuf" = true ]; then button ' ⇄ s ' shuffle; else button ' ⇄ s ' shuffle "$DIM"; fi
  if ((tw >= 48)); then
    c=$((c + 3))
    button ' − ' voldown
    at "$btn_row" "$c"; printf "${DIM}vol${RST} %3s" "$vol"; c=$((c + 8))
    button ' + ' volup
  fi
}

draw() {
  local s cw
  if ((resized)); then
    resized=0; cols=$(tput cols); lines=$(tput lines); hist_drawn=''; printf '\033[2J'
  fi

  # Ask Spotify every POLL seconds, or at once after a key. In between, the progress bar
  # counts up from the last poll, so the player costs one helper call per POLL seconds.
  ((SECONDS - last_poll >= POLL)) && force_poll=1
  [ "$play" = playing ] && ((dur > 0 && pos >= dur)) && force_poll=1 # song ended
  if ((force_poll)); then
    s=$(state); last_poll=$SECONDS; force_poll=0
    case "$s" in
      off) printf '\033[H Spotify is not running.\033[K\033[J'; buttons=''; hist_drawn=''; name=''; return ;;
      stopped|'') printf '\033[H Nothing playing.\033[K\033[J'; buttons=''; hist_drawn=''; name=''; return ;;
    esac
    IFS='|' read -r name artist album poll_pos dur play vol shuf id url <<<"$s"
    log "$id" "$name" "$artist"
  fi
  [ -n "$name" ] || return
  pos=$poll_pos
  [ "$play" = playing ] && pos=$((poll_pos + SECONDS - last_poll))
  ((pos > dur)) && pos=$dur

  if ((cols >= PW + 34)); then # wide: history to the right of now playing, one card
    cw=$((cols < PW + 54 ? cols : PW + 54))
    [ -n "$hist_drawn" ] || card 1 "$cw" Spotify "$PW"
    now_view $((PW - 6))
    hist_view 2 $((PW + 2)) $((cw - PW - 3))
  else # narrow: history in its own card under now playing
    cw=$((cols < PW ? cols : PW))
    [ -n "$hist_drawn" ] || { card 1 "$cw" Spotify; card 9 "$cw" History; }
    now_view $((cw - 6))
    hist_view 10 4 $((cw - 6))
  fi
}

act() {
  case "$1" in
    next) sp 'next track' ;;
    prev) sp 'previous track' ;;
    playpause) sp 'playpause' ;;
    # Set an explicit value: Spotify sometimes ignores "set shuffling to not shuffling".
    shuffle) if [ "$shuf" = true ]; then sp 'set shuffling to false'; else sp 'set shuffling to true'; fi ;;
    volup) sp 'set sound volume to (sound volume + 10)' ;;
    voldown) sp 'set sound volume to (sound volume - 10)' ;;
  esac
  force_poll=1
}

# Reads the rest of an SGR mouse report (ESC [ < b ; x ; y M) after the "<", and runs
# the clicked button.
mouse() {
  local seq='<' ch b x y r s e a
  while IFS= read -rsn1 -t 0.05 ch; do
    seq="$seq$ch"
    if [ "$ch" = M ] || [ "$ch" = m ]; then break; fi
  done
  [ "${seq: -1}" = M ] || return # button press only
  IFS=';' read -r b x y <<<"${seq:1:${#seq}-2}"
  [ "$b" = 0 ] && [ "$y" = "$btn_row" ] || return
  for r in $buttons; do
    IFS=':' read -r s e a <<<"$r"
    if ((x >= s && x <= e)); then act "$a"; return; fi
  done
}

cleanup() { printf '\033[?1000l\033[?1006l'; tput cnorm; stty sane 2>/dev/null; printf '\033[2J\033[H'; }
trap cleanup EXIT
trap 'exit 0' INT TERM
trap 'resized=1' WINCH
# Raw input for the whole run, so a key pressed during a redraw is read at once.
tput civis; stty -icanon -echo min 1 2>/dev/null
printf '\033]0;Spotify\007\033[?1000h\033[?1006h'

while :; do
  draw
  IFS= read -rsn1 -t 1 key || continue
  case "$key" in
    $'\033') # mouse report or arrow key: ESC [ then < (mouse), C (right) or D (left)
      IFS= read -rsn1 -t 0.05 key; [ "$key" = '[' ] || continue
      IFS= read -rsn1 -t 0.05 key
      case "$key" in
        '<') mouse ;;
        C) hist_page=$((hist_page + 1)) ;;
        D) hist_page=$((hist_page - 1)) ;;
      esac ;;
    ' ') act playpause ;;
    n) act next ;;
    p) act prev ;;
    s) act shuffle ;;
    +|=) act volup ;;
    -|_) act voldown ;;
    [1-5]) [ -n "${hist_uris[key]}" ] && sp "play track \"${hist_uris[key]}\"" && force_poll=1 ;;
  esac
done
