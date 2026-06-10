#!/usr/bin/env bash
# =============================================================
#  bootstrap.sh — Full WSL2/Linux dev environment setup
#  Managed by chezmoi dotfiles
#  Usage: bash bootstrap.sh [--minimal] [--no-pg] [--help]
# =============================================================
set -euo pipefail

# ── Colors ────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

info()    { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[OK]${NC}   $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $*"; }
error()   { echo -e "${RED}[ERR]${NC}  $*"; exit 1; }
header()  { echo -e "\n${BOLD}${CYAN}══ $* ══${NC}\n"; }

# ── Flags ─────────────────────────────────────────────────────
MINIMAL=0; SKIP_PG=0
for arg in "$@"; do
    case $arg in
        --minimal)  MINIMAL=1 ;;
        --no-pg)    SKIP_PG=1 ;;
        --help)
            echo "Usage: bootstrap.sh [--minimal] [--no-pg]"
            echo "  --minimal  Skip optional tools (fzf, bat, eza, delta)"
            echo "  --no-pg    Skip PostgreSQL + PostGIS install"
            exit 0 ;;
    esac
done

# ── Detect environment ────────────────────────────────────────
IS_WSL=0
IS_UBUNTU=0
grep -qi microsoft /proc/version 2>/dev/null && IS_WSL=1
[ -f /etc/os-release ] && grep -qi ubuntu /etc/os-release && IS_UBUNTU=1
ARCH=$(uname -m)
UBUNTU_VER=$(lsb_release -rs 2>/dev/null || echo "22.04")

header "Dev Environment Bootstrap"
info "WSL2: ${IS_WSL} | Ubuntu: ${IS_UBUNTU} | Arch: ${ARCH} | Ubuntu ver: ${UBUNTU_VER}"
info "Minimal: ${MINIMAL} | Skip PG: ${SKIP_PG}"

# ── Sudo check ────────────────────────────────────────────────
if [ "$EUID" -eq 0 ]; then
    error "Don't run as root. Script uses sudo internally."
fi
sudo -v
# Keep sudo alive
(while true; do sudo -n true; sleep 60; done) &
SUDO_PID=$!
trap "kill $SUDO_PID 2>/dev/null" EXIT

# ─────────────────────────────────────────────────────────────
#  1. APT BASE PACKAGES
# ─────────────────────────────────────────────────────────────
header "APT base packages"

sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends \
    build-essential curl wget git unzip zip tar \
    ca-certificates gnupg lsb-release software-properties-common \
    apt-transport-https \
    libssl-dev libffi-dev libreadline-dev libbz2-dev \
    libsqlite3-dev libncurses5-dev libncursesw5-dev \
    libxml2-dev libxmlsec1-dev zlib1g-dev liblzma-dev \
    make gcc g++ gdb cmake ninja-build \
    python3 python3-pip python3-venv python3-dev \
    fd-find \
    xclip xsel \
    openssh-client \
    jq yq \
    tmux \
    less man-db \
    bc file lsof strace htop \
    age

# Symlink fd (Ubuntu names it fdfind)
if command -v fdfind &>/dev/null && ! command -v fd &>/dev/null; then
    ln -sf "$(which fdfind)" ~/.local/bin/fd
fi

success "APT base packages installed"

# ─────────────────────────────────────────────────────────────
#  2. MODERN CLI TOOLS (fzf, ripgrep, bat, eza, delta)
# ─────────────────────────────────────────────────────────────
if [ "$MINIMAL" -eq 0 ]; then
    header "Modern CLI tools"

    # ripgrep
    if ! command -v rg &>/dev/null; then
        RG_VER=$(curl -s https://api.github.com/repos/BurntSushi/ripgrep/releases/latest \
            | jq -r '.tag_name' 2>/dev/null || echo "14.1.1")
        RG_DEB="ripgrep_${RG_VER}-1_amd64.deb"
        wget -qO /tmp/rg.deb \
            "https://github.com/BurntSushi/ripgrep/releases/download/${RG_VER}/${RG_DEB}"
        sudo dpkg -i /tmp/rg.deb && rm /tmp/rg.deb
        success "ripgrep ${RG_VER}"
    else
        success "ripgrep already installed"
    fi

    # bat
    if ! command -v bat &>/dev/null; then
        BAT_VER=$(curl -s https://api.github.com/repos/sharkdp/bat/releases/latest \
            | jq -r '.tag_name' | sed 's/v//' 2>/dev/null || echo "0.24.0")
        wget -qO /tmp/bat.deb \
            "https://github.com/sharkdp/bat/releases/download/v${BAT_VER}/bat_${BAT_VER}_amd64.deb"
        sudo dpkg -i /tmp/bat.deb && rm /tmp/bat.deb
        success "bat ${BAT_VER}"
    else
        success "bat already installed"
    fi

    # eza
    if ! command -v eza &>/dev/null; then
        sudo apt-get install -y gpg
        sudo mkdir -p /etc/apt/keyrings
        wget -qO- https://raw.githubusercontent.com/eza-community/eza/main/deb.asc \
            | sudo gpg --dearmor -o /etc/apt/keyrings/gierens.gpg
        echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/gierens.gpg] \
http://deb.gierens.de stable main" \
            | sudo tee /etc/apt/sources.list.d/gierens.list
        sudo apt-get update -qq
        sudo apt-get install -y eza
        success "eza installed"
    else
        success "eza already installed"
    fi

    # delta (better git diff)
    if ! command -v delta &>/dev/null; then
        DELTA_VER=$(curl -s https://api.github.com/repos/dandavison/delta/releases/latest \
            | jq -r '.tag_name' 2>/dev/null || echo "0.17.0")
        wget -qO /tmp/delta.deb \
            "https://github.com/dandavison/delta/releases/download/${DELTA_VER}/git-delta_${DELTA_VER}_amd64.deb"
        sudo dpkg -i /tmp/delta.deb && rm /tmp/delta.deb
        success "delta ${DELTA_VER}"
    else
        success "delta already installed"
    fi

    # fzf
    if ! command -v fzf &>/dev/null; then
        git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
        ~/.fzf/install --all --no-bash --no-zsh --no-fish
        # Re-add to bashrc properly
        ~/.fzf/install --all
        success "fzf installed"
    else
        success "fzf already installed"
    fi

    # starship prompt
    if ! command -v starship &>/dev/null; then
        curl -sS https://starship.rs/install.sh | sh -s -- -y
        success "starship installed"
    else
        success "starship already installed"
    fi
fi

# ─────────────────────────────────────────────────────────────
#  3. NVM + NODE
# ─────────────────────────────────────────────────────────────
header "nvm + Node.js"

if [ ! -d "$HOME/.nvm" ]; then
    NVM_VER=$(curl -s https://api.github.com/repos/nvm-sh/nvm/releases/latest \
        | jq -r '.tag_name' 2>/dev/null || echo "v0.40.1")
    curl -o- "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VER}/install.sh" | bash
    success "nvm ${NVM_VER} installed"
else
    success "nvm already installed"
fi

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"

if ! command -v node &>/dev/null; then
    nvm install --lts
    nvm use --lts
    nvm alias default "lts/*"
    success "Node LTS installed: $(node -v)"
else
    success "Node already installed: $(node -v)"
fi

# Global npm packages
npm install -g pnpm tsx typescript ts-node prettier @biomejs/biome 2>/dev/null || true
success "Global npm packages installed"

# ─────────────────────────────────────────────────────────────
#  4. PYENV + PYTHON
# ─────────────────────────────────────────────────────────────
header "pyenv + Python"

if [ ! -d "$HOME/.pyenv" ]; then
    curl -fsSL https://pyenv.run | bash
    success "pyenv installed"
else
    success "pyenv already installed"
fi

export PYENV_ROOT="$HOME/.pyenv"
export PATH="$PYENV_ROOT/bin:$PATH"
eval "$(pyenv init -)" 2>/dev/null

PYTHON_VER="3.12.4"
if ! pyenv versions | grep -q "$PYTHON_VER"; then
    info "Installing Python ${PYTHON_VER} (this takes a few minutes)..."
    pyenv install "$PYTHON_VER"
    pyenv global "$PYTHON_VER"
    success "Python ${PYTHON_VER} set as global"
else
    success "Python ${PYTHON_VER} already installed"
fi

# Python tools
pip install --upgrade pip uv ruff black mypy ipython 2>/dev/null || true
success "Python tools installed"

# ─────────────────────────────────────────────────────────────
#  5. MINICONDA
# ─────────────────────────────────────────────────────────────
header "Miniconda"

if [ ! -d "$HOME/miniconda3" ]; then
    CONDA_INSTALLER="/tmp/miniconda.sh"
    if [ "$ARCH" = "aarch64" ]; then
        CONDA_URL="https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-aarch64.sh"
    else
        CONDA_URL="https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh"
    fi
    wget -qO "$CONDA_INSTALLER" "$CONDA_URL"
    bash "$CONDA_INSTALLER" -b -p "$HOME/miniconda3"
    rm "$CONDA_INSTALLER"
    "$HOME/miniconda3/bin/conda" init bash
    "$HOME/miniconda3/bin/conda" config --set auto_activate_base false
    success "Miniconda installed"
else
    success "Miniconda already installed"
fi

# ─────────────────────────────────────────────────────────────
#  6. RUST
# ─────────────────────────────────────────────────────────────
header "Rust + Cargo"

if ! command -v rustup &>/dev/null; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
    source "$HOME/.cargo/env"
    rustup component add clippy rustfmt rust-analyzer
    success "Rust installed: $(rustc --version)"
else
    success "Rust already installed: $(rustc --version)"
fi

# ─────────────────────────────────────────────────────────────
#  7. EDB POSTGRESQL + POSTGIS (native)
# ─────────────────────────────────────────────────────────────
if [ "$SKIP_PG" -eq 0 ]; then
    header "EDB PostgreSQL 17 + PostGIS"

    PG_VER="17"

    if ! command -v psql &>/dev/null; then
        info "Adding EDB/PGDG APT repository..."
        sudo apt-get install -y curl ca-certificates
        sudo install -d /usr/share/postgresql-common/pgdg
        sudo curl -o /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc --fail \
            https://www.postgresql.org/media/keys/ACCC4CF8.asc

        # Try EDB repo first, fallback to PGDG
        if curl -fsSL https://apt.enterprisedb.com/edb-deb.gpg.key \
            | sudo gpg --dearmor -o /usr/share/keyrings/edb-archive-keyring.gpg 2>/dev/null; then
            OS_VER=$(lsb_release -cs)
            echo "deb [signed-by=/usr/share/keyrings/edb-archive-keyring.gpg] \
https://apt.enterprisedb.com/$(lsb_release -cs)-edb/ $(lsb_release -cs) main" \
                | sudo tee /etc/apt/sources.list.d/edb.list
            sudo apt-get update -qq
            sudo apt-get install -y edb-as${PG_VER} && PG_INSTALLED="edb" || PG_INSTALLED=""
        fi

        # Fallback: PGDG
        if [ -z "${PG_INSTALLED:-}" ]; then
            warn "EDB repo failed, falling back to PGDG"
            sudo sh -c "echo 'deb [arch=amd64,arm64 signed-by=/usr/share/postgresql-common/pgdg/apt.postgresql.org.asc] \
https://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main' \
> /etc/apt/sources.list.d/pgdg.list"
            sudo apt-get update -qq
            sudo apt-get install -y postgresql-${PG_VER} postgresql-client-${PG_VER}
        fi

        success "PostgreSQL ${PG_VER} installed"

        # Initialize and start
        sudo systemctl enable postgresql 2>/dev/null || true
        sudo service postgresql start 2>/dev/null || true
        sleep 2

        # Set postgres user password
        sudo -u postgres psql -c "ALTER USER postgres WITH PASSWORD 'postgres';" 2>/dev/null || true
        success "PostgreSQL started, user 'postgres' password set to 'postgres'"
    else
        success "PostgreSQL already installed: $(psql --version)"
    fi

    # PostGIS
    if ! sudo -u postgres psql -c "SELECT PostGIS_Version();" 2>/dev/null | grep -q "POSTGIS"; then
        info "Installing PostGIS..."
        sudo apt-get install -y postgresql-${PG_VER}-postgis-3 postgis 2>/dev/null || \
            sudo apt-get install -y postgis 2>/dev/null || \
            warn "PostGIS auto-install failed — install manually: sudo apt install postgresql-${PG_VER}-postgis-3"
        # Enable in default DB
        sudo -u postgres psql -c "CREATE EXTENSION IF NOT EXISTS postgis;" 2>/dev/null || true
        sudo -u postgres psql -c "CREATE EXTENSION IF NOT EXISTS postgis_topology;" 2>/dev/null || true
        success "PostGIS installed"
    else
        success "PostGIS already installed"
    fi
fi


# ─────────────────────────────────────────────────────────────
#  9. CHEZMOI
# ─────────────────────────────────────────────────────────────
header "chezmoi"

if ! command -v chezmoi &>/dev/null; then
    sh -c "$(curl -fsLS get.chezmoi.io)" -- -b "$HOME/.local/bin"
    success "chezmoi installed: $(chezmoi --version)"
else
    success "chezmoi already installed: $(chezmoi --version)"
fi

# ─────────────────────────────────────────────────────────────
#  10. GH CLI
# ─────────────────────────────────────────────────────────────
header "GitHub CLI"

if ! command -v gh &>/dev/null; then
    (type -p wget >/dev/null || (sudo apt update && sudo apt-get install wget -y))
    sudo mkdir -p -m 755 /etc/apt/keyrings
    out=$(mktemp) && wget -nv -O$out https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        && sudo cat $out | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg > /dev/null
    sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] \
https://cli.github.com/packages stable main" \
        | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
    sudo apt update -qq && sudo apt install gh -y
    success "gh CLI installed"
else
    success "gh already installed: $(gh --version | head -1)"
fi

# ─────────────────────────────────────────────────────────────
#  11. FONTS (JetBrains Mono Nerd Font)
# ─────────────────────────────────────────────────────────────
header "Nerd Fonts (JetBrainsMono)"

FONT_DIR="$HOME/.local/share/fonts"
mkdir -p "$FONT_DIR"

if ! fc-list | grep -qi "JetBrainsMono"; then
    JBM_VER="3.2.1"
    wget -qO /tmp/JetBrainsMono.zip \
        "https://github.com/ryanoasis/nerd-fonts/releases/download/v${JBM_VER}/JetBrainsMono.zip"
    unzip -qo /tmp/JetBrainsMono.zip -d "$FONT_DIR/JetBrainsMono" '*.ttf'
    rm /tmp/JetBrainsMono.zip
    fc-cache -fv "$FONT_DIR" &>/dev/null
    success "JetBrainsMono Nerd Font installed"
else
    success "JetBrainsMono already installed"
fi

# ─────────────────────────────────────────────────────────────
#  12. WSL2-SPECIFIC SETUP
# ─────────────────────────────────────────────────────────────
if [ "$IS_WSL" -eq 1 ]; then
    header "WSL2 specifics"

    # wsl.conf — disable Windows PATH pollution, fix interop
    if [ ! -f /etc/wsl.conf ]; then
        sudo tee /etc/wsl.conf > /dev/null << 'EOF'
[boot]
systemd = true

[automount]
enabled = true
root = /mnt
options = "metadata,umask=22,fmask=11"
mountFsTab = true

[interop]
enabled = true
appendWindowsPath = false

[network]
generateHosts = true
generateResolvConf = true
EOF
        success "/etc/wsl.conf created (restart WSL to apply)"
    else
        success "/etc/wsl.conf already exists"
    fi

    # Convenience: .wslconfig reminder
    WIN_USER=$(cmd.exe /c "echo %USERNAME%" 2>/dev/null | tr -d '\r' || echo "User")
    WSLCONFIG="/mnt/c/Users/${WIN_USER}/.wslconfig"
    if [ ! -f "$WSLCONFIG" ]; then
        warn ".wslconfig not found at ${WSLCONFIG}"
        warn "Consider creating it — see docs/wsl2-setup.md"
    fi

    info "WSL2 host IP: $(ip route show | awk '/^default/ {print $3}')"
fi

# ─────────────────────────────────────────────────────────────
#  13. APPLY DOTFILES
# ─────────────────────────────────────────────────────────────
header "Apply dotfiles via chezmoi"

DOTFILES_REPO="https://github.com/{{ .github }}/dotfiles"

if [ -d "$HOME/.local/share/chezmoi/.git" ]; then
    info "chezmoi repo already initialized, pulling latest..."
    chezmoi update
else
    info "Initializing chezmoi from ${DOTFILES_REPO}..."
    chezmoi init --apply "$DOTFILES_REPO" || \
        warn "chezmoi init failed — run manually: chezmoi init --apply <repo-url>"
fi

# ─────────────────────────────────────────────────────────────
#  DONE
# ─────────────────────────────────────────────────────────────
header "Bootstrap complete! 🎉"

echo -e "${GREEN}Installed:${NC}"
command -v node      &>/dev/null && echo "  ✓ Node      $(node -v)"
command -v python3   &>/dev/null && echo "  ✓ Python    $(python3 --version)"
command -v rg        &>/dev/null && echo "  ✓ ripgrep   $(rg --version | head -1)"
command -v fzf       &>/dev/null && echo "  ✓ fzf       $(fzf --version)"
command -v bat       &>/dev/null && echo "  ✓ bat       $(bat --version)"
command -v eza       &>/dev/null && echo "  ✓ eza       $(eza --version | head -1)"
command -v starship  &>/dev/null && echo "  ✓ starship  $(starship --version)"
command -v chezmoi   &>/dev/null && echo "  ✓ chezmoi   $(chezmoi --version)"
command -v gh        &>/dev/null && echo "  ✓ gh        $(gh --version | head -1)"
command -v psql      &>/dev/null && echo "  ✓ psql      $(psql --version)"
command -v rustc     &>/dev/null && echo "  ✓ rustc     $(rustc --version)"
command -v conda     &>/dev/null && echo "  ✓ conda     $(conda --version)"

echo ""
warn "Restart shell to apply all changes: exec bash"
[ "$IS_WSL" -eq 1 ] && warn "Restart WSL for wsl.conf to take effect: wsl --shutdown"
echo ""
info "Next steps:"
echo "  1. chezmoi init --apply https://github.com/YOUR_GITHUB/dotfiles"
echo "  2. exec bash"
echo "  3. See docs/windows-setup.md for Memurai + VS Code on Windows side"
