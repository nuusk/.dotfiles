#!/usr/bin/env bash
# Compare a host snapshot with this machine and report what needs syncing.
# Read-only: it copies and commits nothing, and prints file names, never file contents.
#
# usage: scripts/drift.sh <host>     run from anywhere inside the repo
#
# Categories:
#   CHANGED    tracked file differs from the live one (says which side is newer)
#   MISSING    tracked in the snapshot, gone from this machine
#   NEW        live file next to tracked ones, or a script in ~/.local/bin, that nothing tracks
#   BUNDLE     live file differs from the theme bundle copy that apply.sh installs
#   LEAK       a tracked file anywhere in the repo contains a personal value
#   SANITIZED  differs only by the sanitizing that a rule declares
#   IGNORED    untracked file that matched an ignore rule (counted, not listed)
# Exit status: 0 when only SANITIZED and IGNORED remain, 1 when something needs review, 2 on bad usage.
#
# Rules live in <host>/.drift-rules (this machine), green_static/.drift-rules (the theme bundle, for
# every host) and ~/.config/dotfiles-drift.local (private, never committed). Paths are live paths
# relative to $HOME; patterns are shell globs where * also matches /.
#   ignore <glob>              don't report this untracked path as NEW or BUNDLE; tracked files are always compared
#   sanitize-home <path>       repo copy writes $HOME or ~ where the live file may have the real home path
#   sanitize-hooks <path>      repo copy is the .hooks part of the live JSON file, home path written as above
#   bundle-skip <path>         live file differs from the bundle on purpose (theme state, host-specific)
#   secret <text>              private file only: report any tracked file that contains <text>

set -uo pipefail

host="${1:-}"
[ -n "$host" ] || { echo "usage: $0 <host>" >&2; exit 2; }
repo="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "drift: run inside the dotfiles repo" >&2; exit 2; }
cd "$repo" || exit 2
[ -d "$host" ] || { echo "drift: no snapshot directory: $host" >&2; exit 2; }

bundle=green_static
private="$HOME/.config/dotfiles-drift.local"
declare -a ignores=() secrets=()
declare -A sanitize bundle_skip tracked_live

load_rules() {
  local kind arg
  [ -f "$1" ] || return 0
  while read -r kind arg _; do
    case "$kind" in
      ''|'#'*) ;;
      ignore) ignores+=("$arg") ;;
      sanitize-home|sanitize-hooks) sanitize[$arg]="$kind" ;;
      bundle-skip) bundle_skip[$arg]=1 ;;
      secret) [ "$1" = "$private" ] && secrets+=("$arg") ;;
      *) echo "drift: unknown rule '$kind' in $1" >&2 ;;
    esac
  done <"$1"
}
load_rules "$host/.drift-rules"
load_rules "$bundle/.drift-rules"
load_rules "$private"

is_ignored() {
  local g
  for g in ${ignores[@]+"${ignores[@]}"}; do
    # shellcheck disable=SC2254
    case "$1" in $g) return 0 ;; esac
  done
  return 1
}

say() { printf '%-9s %s%s\n' "$1" "$2" "${3:+  ($3)}"; }

# Same mapping as the table in AGENTS.md.
live_path() {
  case "$1" in
    .claude/settings.hooks.json) echo .claude/settings.json ;;
    .config/*|.local/*|.claude/*) echo "$1" ;;
    *) echo ".config/$1" ;;
  esac
}

# Write the home directory one way, so "~/x", "$HOME/x" and the real path compare equal.
normalize_home() { sed -e "s|$HOME/|\$HOME/|g" -e 's|~/|$HOME/|g' "$@"; }

# Whether the repo copy equals the live file once both are normalized the way a rule says.
sanitized_equal() {
  local repo_file="$1" live="$HOME/$2"
  case "${sanitize[$2]}" in
    sanitize-home)
      cmp -s <(normalize_home "$repo_file") <(normalize_home "$live") ;;
    sanitize-hooks)
      cmp -s <(normalize_home "$repo_file" | jq -S .hooks 2>/dev/null) <(normalize_home "$live" | jq -S .hooks 2>/dev/null) ;;
  esac
}

# Which side changed since the file was last committed.
newer_side() {
  local repo_file="$1" live="$2" committed live_time dirty=""
  live_time="$(stat -c %Y "$live")"
  committed="$(git log -1 --format=%ct -- "$repo_file")"
  git diff --quiet HEAD -- "$repo_file" 2>/dev/null || dirty=1
  if [ "${live_time:-0}" -gt "${committed:-0}" ]; then
    [ -n "$dirty" ] && echo "both changed since the last commit" || echo "live newer"
  else
    [ -n "$dirty" ] && echo "repo newer, uncommitted" || echo "repo newer"
  fi
}

report() {
local f r l c d p b src dst n new
new="$(mktemp)"
# 1. Tracked files. Only the snapshot's top-level README.md is not installed.
while IFS= read -r f; do
  r="${f#"$host"/}"
  case "$r" in README.md|.drift-rules) continue ;; esac
  l="$(live_path "$r")"
  tracked_live[$l]=1
  if [ ! -e "$HOME/$l" ]; then say MISSING "$l"; continue; fi
  if [ -n "${sanitize[$l]:-}" ]; then
    if sanitized_equal "$f" "$l"; then say SANITIZED "$l"; else say CHANGED "$l" "sanitized, $(newer_side "$f" "$HOME/$l")"; fi
    continue
  fi
  cmp -s "$f" "$HOME/$l" || say CHANGED "$l" "$(newer_side "$f" "$HOME/$l")"
done < <(git ls-files -- "$host")

# 2. New live files: recursively inside each tracked ~/.config/<component>, and directly beside
# tracked files under ~/.local and ~/.claude, plus every text script in ~/.local/bin.
local -A scan_tree scan_dir bundle_live
for l in "${!tracked_live[@]}"; do
  case "$l" in
    .config/*/*) c="${l#.config/}"; scan_tree[.config/${c%%/*}]=1 ;;
    .local/*/*|.claude/*/*) scan_dir[$(dirname "$l")]=1 ;;
  esac
done
scan_dir[.local/bin]=1
{
  for d in "${!scan_tree[@]}"; do [ -d "$HOME/$d" ] && find "$HOME/$d" -type f; done
  for d in "${!scan_dir[@]}"; do [ -d "$HOME/$d" ] && find "$HOME/$d" -maxdepth 1 -type f; done
} | sort -u | while IFS= read -r p; do
  l="${p#"$HOME"/}"
  [ -z "${tracked_live[$l]:-}" ] || continue
  case "$l" in .local/bin/*) grep -Iq . "$p" 2>/dev/null || continue ;; esac
  if is_ignored "$l"; then echo "IGNORED"; else echo "$l"; fi
done >"$new"

# 3. Theme bundle: the components apply.sh copies whole, and its literal copy_file lines.
# Not checked: Firefox profiles and the optional extras, which apply.sh installs conditionally.
if [ -f "$bundle/apply.sh" ]; then
  for c in $(sed -n 's/^for component in \(.*\); do$/\1/p' "$bundle/apply.sh"); do
    [ -d "$bundle/$c" ] || continue
    while IFS= read -r b; do bundle_live[.config/$c/${b#"$bundle/$c/"}]="$b"; done < <(git ls-files -- "$bundle/$c")
  done
  while IFS=$'\t' read -r src dst; do
    bundle_live[$dst]="$bundle/$src"
  done < <(sed -n 's|^copy_file "\$bundle_root/\([^"$]*\)" "\$target_home/\([^"$]*\)"$|\1\t\2|p' "$bundle/apply.sh")
fi

n=0
while IFS= read -r l; do
  if [ "$l" = IGNORED ]; then n=$((n + 1)); continue; fi
  [ -n "${bundle_live[$l]:-}" ] && continue   # reported under BUNDLE instead
  say NEW "$l"
done <"$new"
[ "$n" -eq 0 ] || say IGNORED "$n untracked files"
rm -f "$new"

for l in "${!bundle_live[@]}"; do
  b="${bundle_live[$l]}"
  [ -e "$HOME/$l" ] || continue                # not installed on this machine
  is_ignored "$l" && continue
  [ -z "${bundle_skip[$l]:-}" ] || continue
  cmp -s "$b" "$HOME/$l" || say BUNDLE "$l" "differs from $b"
done | sort

# 4. Leaks anywhere in the repo, not only in this host's snapshot.
leak_check() {
  local label="$1" needle="$2" f
  [ -n "$needle" ] || return 0
  while IFS= read -r f; do say LEAK "$f" "$label"; done < <(git grep -lIF -e "$needle" -- . ':!scripts/drift.sh')
}
{
  leak_check "home path" "$HOME"
  leak_check "hostname" "$(cat /etc/hostname 2>/dev/null)"
  leak_check "git email" "$(git config user.email)"
  i=0
  for s in ${secrets[@]+"${secrets[@]}"}; do i=$((i + 1)); leak_check "private list entry $i" "$s"; done
} | sort

}

out="$(report)"
[ -z "$out" ] || printf '%s\n' "$out"
n="$(grep -cvE '^(SANITIZED|IGNORED) ' <<<"$out")"
if [ "$n" -eq 0 ]; then echo "drift: clean"; exit 0; fi
echo "drift: $n to review"
exit 1
