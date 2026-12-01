# Spotify player for Zed's terminal

A now-playing card with controls and listening history, for a Zed terminal tab. It drives the
Spotify desktop app on macOS through AppleScript, so it needs no Spotify login or Premium.

```text
╭─ Spotify ─────────────────────────────┬──────────────────────────────────────╮
│  ▀▀ Song title                         │ Recent 1/3 · 1-5 play · ←/→ page     │
│     Artist · Album                     │  1  Earlier song · Artist      12:34 │
│                                        │  …                                   │
│   1:38  ━━━━━━━━──────────────  4:30   │                                      │
│                                        │                                      │
│   ⏮ p   ⏸ space   ⏭ n   ⇄ s   − vol + │                                      │
╰───────────────────────────────────────┴──────────────────────────────────────╯
```

## Install

```bash
./bootstrap.sh                          # builds the helper into build/ (needs swiftc)
echo 'alias spotify="$HOME/GitHub/dolmios/zed-dolmios/spotify/spotify.sh"' >> ~/.zshrc
```

Run `spotify` in a Zed terminal. Optional Zed task, in `~/.config/zed/tasks.json`:

```json
{
  "label": "Spotify",
  "command": "~/GitHub/dolmios/zed-dolmios/spotify/spotify.sh",
  "use_new_terminal": true,
  "reveal_target": "dock",
  "hide": "on_success"
}
```

## Keys

| Key | Action |
| --- | --- |
| `space` | Play or pause |
| `n` / `p` | Next / previous song |
| `s` | Shuffle on or off |
| `+` / `-` | Volume up / down |
| `1`-`5` | Play that history song again |
| `←` / `→` | History page |

Clicks on the buttons work when the terminal forwards mouse events.

## How it works

- `spotify.sh` draws the card. It reads Spotify every 3 seconds, or at once after a key, and
  counts the progress bar up between reads. It uses about 3% of one CPU core.
- `spotifyctl.swift` runs each AppleScript call. `bootstrap.sh` wraps it in an app bundle whose
  `Info.plist` sets `LSBackgroundOnly`. Plain `osascript` registers as a foreground app on each
  call, which flashes a Dock icon every second.
- `spotifyctl --art <url> <width>` draws the album cover as coloured half-block characters.
  Zed's terminal has no image protocol, so the cover is a 2×2 pixel swatch beside the title.
- History goes to `~/.config/zed/spotify-history.tsv` (override with `SPOTIFY_HISTORY`). It
  holds only songs played while the player is open, and stays out of this repo.
