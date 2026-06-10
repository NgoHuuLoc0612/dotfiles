#!/usr/bin/env bash
# run_once_after_setup.sh
# chezmoi runs this exactly once after first apply
# Re-run by deleting ~/.local/share/chezmoi/.chezmoi-run-once-hash

set -euo pipefail

echo "[chezmoi] Post-apply setup..."

# Set global gitignore
git config --global core.excludesfile ~/.gitignore_global 2>/dev/null || true

# Create ~/.bashrc.local if missing (untracked local overrides)
if [ ! -f "$HOME/.bashrc.local" ]; then
    cat > "$HOME/.bashrc.local" << 'EOF'
# ~/.bashrc.local — machine-specific overrides (not tracked by chezmoi)
# Put your secrets, work-specific aliases, etc. here

# Example:
# export MY_API_KEY="..."
# alias work='cd ~/work/company'
EOF
    echo "[chezmoi] ~/.bashrc.local created"
fi

# Create ~/.gitconfig.local if missing
if [ ! -f "$HOME/.gitconfig.local" ]; then
    cat > "$HOME/.gitconfig.local" << 'EOF'
# ~/.gitconfig.local — per-machine git config (not tracked by chezmoi)
# [user]
#     signingkey = YOUR_GPG_KEY
# [commit]
#     gpgsign = true
EOF
    echo "[chezmoi] ~/.gitconfig.local created"
fi

echo "[chezmoi] Post-apply setup complete"
