#!/usr/bin/env bash
# One-off machine setup that chezmoi does not do. Safe to run again: each step
# checks the current state first. Run by hand after `chezmoi apply`.
set -euo pipefail

# Point $2 at $1. A different file or link in the way is kept as a timestamped backup.
link() {
    local source="$1" target="$2"

    if [[ -L "$target" && "$(readlink "$target")" == "$source" ]]; then
        echo "ok      $target"
        return
    fi

    mkdir -p "$(dirname "$target")"

    if [[ -e "$target" || -L "$target" ]]; then
        local backup
        backup="$target.bak.$(date +%Y%m%d%H%M%S)"
        mv "$target" "$backup"
        echo "backup  $target -> $backup"
    fi

    ln -s "$source" "$target"
    echo "linked  $target -> $source"
}

setup_agents() {
    local shared="$HOME/.config/agents/AGENTS.md"

    if [[ ! -f "$shared" ]]; then
        echo "skip    agents: $shared missing, run chezmoi apply first" >&2
        return
    fi

    link "$shared" "$HOME/.claude/CLAUDE.md"
    link "$shared" "$HOME/.codex/AGENTS.md"
    link "$shared" "$HOME/.gemini/GEMINI.md"
}

# Add a function above and list it here.
steps=(
    setup_agents
)

for step in "${steps[@]}"; do
    echo "== $step"
    "$step"
done
