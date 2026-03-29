#!/usr/bin/env bash
# =============================================================================
# Ubuntu Developer Machine Setup Script (2026 Edition)
# =============================================================================
#
# Installs and configures a complete development environment on Ubuntu 22.04+
#
# Usage:
#   chmod +x setup-ubuntu-dev.sh
#   ./setup-ubuntu-dev.sh
#
# What this installs:
#   - Essential build tools (git, curl, build-essential, etc.)
#   - Node.js 22 LTS via nvm
#   - Python 3.12 with pip, venv, and pipx
#   - Docker Engine + Docker Compose v2
#   - PostgreSQL client tools
#   - Redis tools
#   - Go 1.23
#   - Rust (via rustup)
#   - Useful CLI tools (jq, htop, ripgrep, fd, bat, lazygit, etc.)
#   - Git configuration with useful aliases
#   - Starship prompt (optional)
#
# Safe to re-run — skips already-installed components.
# =============================================================================

set -euo pipefail

# --- Colors for output ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info()    { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[OK]${NC} $*"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $*"; }

# --- Check prerequisites ---
if [[ "$(id -u)" -eq 0 ]]; then
    log_error "Do not run this script as root. It will use sudo when needed."
    exit 1
fi

if ! grep -qi 'ubuntu\|debian' /etc/os-release 2>/dev/null; then
    log_warn "This script is designed for Ubuntu/Debian. Proceed with caution."
fi

log_info "Starting developer environment setup..."
log_info "This may take 10-20 minutes depending on your connection."
echo ""

# =============================================================================
# 1. System Update & Essential Packages
# =============================================================================
log_info "Updating system packages..."
sudo apt-get update -qq
sudo apt-get upgrade -y -qq

log_info "Installing essential build tools..."
sudo apt-get install -y -qq \
    build-essential \
    curl \
    wget \
    git \
    git-lfs \
    unzip \
    zip \
    tar \
    gzip \
    software-properties-common \
    apt-transport-https \
    ca-certificates \
    gnupg \
    lsb-release \
    pkg-config \
    libssl-dev \
    libffi-dev \
    zlib1g-dev \
    libbz2-dev \
    libreadline-dev \
    libsqlite3-dev \
    libncurses5-dev \
    libgdbm-dev \
    liblzma-dev \
    tk-dev \
    uuid-dev

log_success "Essential packages installed."

# =============================================================================
# 2. Useful CLI Tools
# =============================================================================
log_info "Installing CLI tools (jq, htop, ripgrep, fd, bat, tree, etc.)..."
sudo apt-get install -y -qq \
    jq \
    htop \
    tree \
    tmux \
    neovim \
    httpie \
    net-tools \
    dnsutils \
    shellcheck

# ripgrep
if ! command -v rg &>/dev/null; then
    sudo apt-get install -y -qq ripgrep 2>/dev/null || {
        log_info "Installing ripgrep from GitHub..."
        RG_VERSION="14.1.1"
        wget -q "https://github.com/BurntSushi/ripgrep/releases/download/${RG_VERSION}/ripgrep_${RG_VERSION}-1_amd64.deb" -O /tmp/ripgrep.deb
        sudo dpkg -i /tmp/ripgrep.deb
        rm /tmp/ripgrep.deb
    }
fi

# fd-find
if ! command -v fd &>/dev/null && ! command -v fdfind &>/dev/null; then
    sudo apt-get install -y -qq fd-find 2>/dev/null || true
    # Create symlink if installed as fdfind
    if command -v fdfind &>/dev/null; then
        mkdir -p "$HOME/.local/bin"
        ln -sf "$(which fdfind)" "$HOME/.local/bin/fd"
    fi
fi

# bat (better cat)
if ! command -v bat &>/dev/null && ! command -v batcat &>/dev/null; then
    sudo apt-get install -y -qq bat 2>/dev/null || true
    if command -v batcat &>/dev/null; then
        mkdir -p "$HOME/.local/bin"
        ln -sf "$(which batcat)" "$HOME/.local/bin/bat"
    fi
fi

# lazygit
if ! command -v lazygit &>/dev/null; then
    log_info "Installing lazygit..."
    LAZYGIT_VERSION=$(curl -s "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" | jq -r '.tag_name' | tr -d 'v')
    if [[ -n "$LAZYGIT_VERSION" ]]; then
        curl -sLo /tmp/lazygit.tar.gz "https://github.com/jesseduffield/lazygit/releases/latest/download/lazygit_${LAZYGIT_VERSION}_Linux_x86_64.tar.gz"
        tar xf /tmp/lazygit.tar.gz -C /tmp lazygit
        sudo install /tmp/lazygit /usr/local/bin/
        rm /tmp/lazygit /tmp/lazygit.tar.gz
    fi
fi

log_success "CLI tools installed."

# =============================================================================
# 3. Git Configuration
# =============================================================================
log_info "Configuring Git..."

# Only set if not already configured
if [[ -z "$(git config --global user.name 2>/dev/null)" ]]; then
    read -rp "Enter your Git name: " git_name
    git config --global user.name "$git_name"
fi

if [[ -z "$(git config --global user.email 2>/dev/null)" ]]; then
    read -rp "Enter your Git email: " git_email
    git config --global user.email "$git_email"
fi

# Useful Git defaults
git config --global init.defaultBranch main
git config --global pull.rebase true
git config --global fetch.prune true
git config --global diff.colorMoved zebra
git config --global merge.conflictstyle diff3
git config --global rerere.enabled true
git config --global core.autocrlf input
git config --global push.autoSetupRemote true

# Useful Git aliases
git config --global alias.st "status -sb"
git config --global alias.co "checkout"
git config --global alias.br "branch -vv"
git config --global alias.ci "commit"
git config --global alias.undo "reset --soft HEAD~1"
git config --global alias.amend "commit --amend --no-edit"
git config --global alias.lg "log --oneline --graph --decorate -20"
git config --global alias.last "log -1 --stat"
git config --global alias.stash-all "stash save --include-untracked"
git config --global alias.wip "!git add -A && git commit -m 'WIP'"

log_success "Git configured with useful aliases."

# =============================================================================
# 4. Node.js via nvm
# =============================================================================
log_info "Installing Node.js via nvm..."

export NVM_DIR="$HOME/.nvm"
if [[ ! -d "$NVM_DIR" ]]; then
    curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
fi

# Load nvm
# shellcheck source=/dev/null
[[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"

nvm install 22 --lts
nvm alias default 22
nvm use default

# Enable corepack for pnpm/yarn
corepack enable 2>/dev/null || true

# Install global npm packages
npm install -g \
    typescript \
    tsx \
    pm2 \
    npm-check-updates

log_success "Node.js $(node --version) installed via nvm."

# =============================================================================
# 5. Python
# =============================================================================
log_info "Installing Python 3.12..."

sudo add-apt-repository -y ppa:deadsnakes/ppa 2>/dev/null || true
sudo apt-get update -qq
sudo apt-get install -y -qq \
    python3.12 \
    python3.12-venv \
    python3.12-dev \
    python3-pip

# Install pipx for global Python tools
if ! command -v pipx &>/dev/null; then
    python3.12 -m pip install --user pipx 2>/dev/null || sudo apt-get install -y -qq pipx
    python3.12 -m pipx ensurepath 2>/dev/null || pipx ensurepath
fi

# Install useful Python tools via pipx
for tool in ruff mypy httpie poetry; do
    if ! command -v "$tool" &>/dev/null; then
        pipx install "$tool" 2>/dev/null || log_warn "Failed to install $tool via pipx"
    fi
done

log_success "Python $(python3.12 --version 2>&1 | awk '{print $2}') installed."

# =============================================================================
# 6. Docker Engine
# =============================================================================
log_info "Installing Docker Engine..."

if ! command -v docker &>/dev/null; then
    # Add Docker's official GPG key
    sudo install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg 2>/dev/null || true
    sudo chmod a+r /etc/apt/keyrings/docker.gpg

    # Add the repository
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
      sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

    sudo apt-get update -qq
    sudo apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

    # Add user to docker group (no sudo needed for docker commands)
    sudo usermod -aG docker "$USER"
    log_warn "Log out and back in for Docker group membership to take effect."
else
    log_info "Docker already installed: $(docker --version)"
fi

log_success "Docker installed."

# =============================================================================
# 7. PostgreSQL Client & Redis Tools
# =============================================================================
log_info "Installing PostgreSQL client and Redis tools..."
sudo apt-get install -y -qq postgresql-client redis-tools
log_success "Database tools installed."

# =============================================================================
# 8. Go (optional — uncomment to enable)
# =============================================================================
log_info "Installing Go..."

GO_VERSION="1.23.4"
if ! command -v go &>/dev/null || [[ "$(go version 2>/dev/null)" != *"$GO_VERSION"* ]]; then
    wget -q "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz" -O /tmp/go.tar.gz
    sudo rm -rf /usr/local/go
    sudo tar -C /usr/local -xzf /tmp/go.tar.gz
    rm /tmp/go.tar.gz

    # Add to PATH if not already there
    if ! grep -q '/usr/local/go/bin' "$HOME/.bashrc"; then
        echo 'export PATH=$PATH:/usr/local/go/bin:$HOME/go/bin' >> "$HOME/.bashrc"
    fi
    export PATH=$PATH:/usr/local/go/bin:$HOME/go/bin
fi

log_success "Go $(go version 2>/dev/null | awk '{print $3}') installed."

# =============================================================================
# 9. Rust (optional — uncomment to enable)
# =============================================================================
log_info "Installing Rust..."

if ! command -v rustc &>/dev/null; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable
    # shellcheck source=/dev/null
    source "$HOME/.cargo/env"
fi

log_success "Rust $(rustc --version 2>/dev/null | awk '{print $2}') installed."

# =============================================================================
# 10. GitHub CLI
# =============================================================================
log_info "Installing GitHub CLI..."

if ! command -v gh &>/dev/null; then
    (type -p wget >/dev/null || sudo apt-get install wget -y) \
    && sudo mkdir -p -m 755 /etc/apt/keyrings \
    && wget -qO- https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg > /dev/null \
    && sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli-stable.list > /dev/null \
    && sudo apt-get update -qq \
    && sudo apt-get install -y -qq gh
fi

log_success "GitHub CLI installed."

# =============================================================================
# 11. Shell Enhancements
# =============================================================================
log_info "Setting up shell enhancements..."

# Starship prompt
if ! command -v starship &>/dev/null; then
    read -rp "Install Starship prompt? (y/N): " install_starship
    if [[ "${install_starship,,}" == "y" ]]; then
        curl -sS https://starship.rs/install.sh | sh -s -- -y
        if ! grep -q 'eval "$(starship init bash)"' "$HOME/.bashrc"; then
            echo 'eval "$(starship init bash)"' >> "$HOME/.bashrc"
        fi
        log_success "Starship prompt installed."
    fi
fi

# Add ~/.local/bin to PATH if not already there
if ! grep -q 'HOME/.local/bin' "$HOME/.bashrc"; then
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
fi

# =============================================================================
# 12. SSH Key Generation
# =============================================================================
if [[ ! -f "$HOME/.ssh/id_ed25519" ]]; then
    read -rp "Generate SSH key for GitHub? (y/N): " gen_ssh
    if [[ "${gen_ssh,,}" == "y" ]]; then
        ssh_email=$(git config --global user.email)
        ssh-keygen -t ed25519 -C "$ssh_email" -f "$HOME/.ssh/id_ed25519" -N ""
        eval "$(ssh-agent -s)"
        ssh-add "$HOME/.ssh/id_ed25519"
        echo ""
        log_info "Your public SSH key (add to GitHub > Settings > SSH Keys):"
        echo ""
        cat "$HOME/.ssh/id_ed25519.pub"
        echo ""
    fi
fi

# =============================================================================
# Summary
# =============================================================================
echo ""
echo "============================================="
echo -e "${GREEN}  Developer Environment Setup Complete!${NC}"
echo "============================================="
echo ""
echo "Installed:"
command -v git     &>/dev/null && echo "  - Git $(git --version | awk '{print $3}')"
command -v node    &>/dev/null && echo "  - Node.js $(node --version)"
command -v npm     &>/dev/null && echo "  - npm $(npm --version)"
command -v python3.12 &>/dev/null && echo "  - Python $(python3.12 --version 2>&1 | awk '{print $2}')"
command -v docker  &>/dev/null && echo "  - Docker $(docker --version 2>/dev/null | awk '{print $3}' | tr -d ',')"
command -v go      &>/dev/null && echo "  - Go $(go version | awk '{print $3}')"
command -v rustc   &>/dev/null && echo "  - Rust $(rustc --version | awk '{print $2}')"
command -v gh      &>/dev/null && echo "  - GitHub CLI $(gh --version | head -1 | awk '{print $3}')"
echo "  - CLI tools: jq, htop, ripgrep, fd, bat, lazygit, tmux, neovim"
echo ""
echo -e "${YELLOW}NOTE: Log out and back in (or run 'newgrp docker') for Docker permissions.${NC}"
echo -e "${YELLOW}NOTE: Run 'source ~/.bashrc' to reload shell configuration.${NC}"
echo ""
