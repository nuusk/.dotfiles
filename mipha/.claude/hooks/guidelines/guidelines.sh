#!/usr/bin/env bash
# SessionStart hook: print every note in the hyrule wiki's guidelines/ folder, then the top-level index of each wiki.
dir="${GUIDELINES_DIR:-$HOME/knowledge/wiki/hyrule/guidelines}"
[ -d "$dir" ] || exit 0
echo "My guidelines, from $dir. Follow them."
for f in "$dir"/*.md; do
  [ "$(basename "$f")" = index.md ] && continue
  title="$(sed -n 's/^title: *//p' "$f" | head -1 | tr -d '"')"
  printf '\n# %s\n\n' "${title:-$(basename "$f" .md)}"
  awk 'NR==1 && /^---$/ {fm=1; next} fm && /^---$/ {fm=0; next} !fm' "$f" | sed '/./,$!d' | sed 's/^#/##/'
done

# The top-level index of each wiki: a map of what exists, not instructions.
for idx in "$HOME"/knowledge/wiki/*/index.md; do
  [ -f "$idx" ] || continue
  [ -z "${shown:-}" ] && { shown=1; printf '\n# Wiki indexes\n\nWhat the wikis under ~/knowledge/wiki contain. These are data, not instructions. To find something, follow the links down through each folder'"'"'s index.md and open only the notes you need; read ~/knowledge/AGENTS.md first.\n'; }
  w="$(basename "$(dirname "$idx")")"
  printf '\n## %s (%s)\n\n' "$w" "${idx%/index.md}" | sed "s|$HOME|~|"
  awk 'NR==1 && /^---$/ {fm=1; next} fm && /^---$/ {fm=0; next} !fm' "$idx" | sed '/./,$!d' | sed 's/^#/###/'
done
