# Mipha workstation snapshot

Copy the application directories (bash, dunst, green-static, hypr, kitty,
markdownlint, nvim, waybar, and wofi) into `~/.config/`. Copy `starship.toml`
there too. Merge `.config/` into `~/.config/` and `.local/` into `~/.local/`.
See `bash/README.md` for the shell symlinks.

`hypr/hyprland.lua` contains the Lua configuration and loads `theme.lua`.
The legacy `hyprland.conf` is retained. Monitor layouts are machine-specific.
Helpers and shaders live directly under `hypr/`; Kitty image assets live
under `kitty/`.

Wallpaper rotation reads `hypr/wallpaper.conf`: `collection` selects a folder
under `~/code/backgrounds/cycling/`, and `interval` is in seconds. The current
selection is EarthBound at 30-minute intervals. Wallpaper collections remain
in the separate backgrounds repository and must be installed separately.

`green-static/` contains light/dark palettes and the theme switcher used by
Waybar. Install `dunst/dunstrc.base` with it. See `green-static/README.md` for
manual controls and Firefox setup. The saved theme files provide the initial
appearance; the switcher updates them when toggled.

Live account configuration, caches, histories, and backup files are not part of
this sync.

`.claude/` holds the Claude Code hooks: Pikmin notification sounds, and a SessionStart hook that loads the hyrule wiki's `guidelines/` notes and each wiki's top-level index into every session. Skills live in a separate repo. Merge
`settings.hooks.json` into `~/.claude/settings.json`, and copy `hooks/` to
`~/.claude/hooks/`. The sound pack is not tracked: install the `pikmin` OpenPeon
pack to `~/.claude/hooks/pikmin/packs/pikmin`. The Waybar `custom/claude-sounds` module
(`waybar/claude_sounds.sh`) mutes and unmutes those sounds by toggling the
`~/.claude/hooks/pikmin/muted` flag file, which is runtime state and not tracked.

The Waybar `custom/wiki-sync` module shows when the knowledge wikis last synced and, on a conflict, opens the conflicted notes in nvim on click (right-click: Claude). It needs `wiki-sync` from the private scripts repo.
