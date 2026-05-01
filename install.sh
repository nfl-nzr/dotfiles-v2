#!/bin/bash

set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES_DIR"

echo "Starting comprehensive dotfiles installation..."

# 1. Install Dependencies
echo "Installing dependencies..."
sudo apt update
sudo apt upgrade
sudo apt install -y tmux curl git ripgrep stow fzf bat zoxide fd-find expect

# Architecture and OS detection
OS="$(uname -s)"
ARCH="$(uname -m)"
case "$ARCH" in
    x86_64) LAZYGIT_ARCH="x86_64" ;;
    aarch64|arm64) LAZYGIT_ARCH="arm64" ;;
    *) LAZYGIT_ARCH="x86_64" ;; # Default to x86_64
esac

# Fix for bat (aliased to batcat in Ubuntu)
mkdir -p "$HOME/.local/bin"
if command -v batcat &> /dev/null; then
    ln -sf "$(which batcat)" "$HOME/.local/bin/bat"
fi
if command -v fdfind &> /dev/null; then
    ln -sf "$(which fdfind)" "$HOME/.local/bin/fd"
fi

# 2. Install Neovim (v0.9+ for AstroNvim)
is_nvim_old() {
    if ! command -v nvim &> /dev/null; then return 0; fi
    local version
    version=$(nvim --version | head -n1 | grep -Po '\d+\.\d+(\.\d+)?')
    # Check if version is less than 0.9.0
    if printf '%s\n%s' "0.9.0" "$version" | sort -V -C; then
        return 1 # version >= 0.9.0
    else
        return 0 # version < 0.9.0
    fi
}

if is_nvim_old; then
    echo "Installing Neovim 0.9.5..."
    curl -LO https://github.com/neovim/neovim/releases/download/v0.9.5/nvim-linux64.tar.gz
    tar xzf nvim-linux64.tar.gz
    sudo cp -r nvim-linux64/bin/* /usr/local/bin/
    sudo cp -r nvim-linux64/lib/* /usr/local/lib/
    sudo cp -r nvim-linux64/share/* /usr/local/share/
    rm -rf nvim-linux64 nvim-linux64.tar.gz
else
    echo "Neovim 0.9+ already installed ($(nvim --version | head -n1))."
fi

# 3. Install lazygit
if ! command -v lazygit &> /dev/null; then
    echo "Installing lazygit for $LAZYGIT_ARCH..."
    LAZYGIT_VERSION=$(curl -s "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" | grep -Po '"tag_name": "v\K[^"]*')
    curl -Lo lazygit.tar.gz "https://github.com/jesseduffield/lazygit/releases/latest/download/lazygit_${LAZYGIT_VERSION}_${OS}_${LAZYGIT_ARCH}.tar.gz"
    tar xf lazygit.tar.gz lazygit
    sudo install lazygit /usr/local/bin
    rm lazygit lazygit.tar.gz
fi

# 4. Bootstrap AstroNvim
ASTRO_CONFIG_DIR="$DOTFILES_DIR/stow/nvim/.config/nvim"
if [ ! -d "$ASTRO_CONFIG_DIR" ]; then
    echo "Bootstrapping AstroNvim into stow directory..."
    mkdir -p "$(dirname "$ASTRO_CONFIG_DIR")"
    git clone --depth 1 https://github.com/AstroNvim/template "$ASTRO_CONFIG_DIR"
    rm -rf "$ASTRO_CONFIG_DIR/.git"
else
    echo "AstroNvim config already exists in stow directory."
fi

# 5. Zsh for Humans (Unattended via Expect)
if [ ! -d "${XDG_CACHE_HOME:-$HOME/.cache}/zsh4humans/v5" ]; then
    echo "Installing Zsh for Humans (unattended)..."
    curl -fsSL https://raw.githubusercontent.com/romkatv/zsh4humans/v5/install -o z4h-install.sh
    chmod +x z4h-install.sh
    
    expect <<EOF
set timeout -1
spawn ./z4h-install.sh
expect "Keyboard type"
send "1\r"
expect "Keybinding preference"
send "1\r"
expect "Use tmux?"
send "y\r"
expect "Use direnv?"
send "y\r"
expect "Handling of existing Zsh startup files"
send "1\r"
expect eof
EOF
    rm z4h-install.sh
fi

# 6. Stow Configurations (XDG Compliance)
echo "Stowing configurations..."
mkdir -p "$HOME/.config"

# Backup existing configs if they are not symlinks
for dir in "$DOTFILES_DIR/stow"/*/; do
    pkg=$(basename "$dir")
    echo "Processing package: $pkg"
    
    # Simple backup for known conflict points (can be expanded)
    if [ "$pkg" == "tmux" ]; then
        for file in "$HOME/.config/tmux/tmux.conf" "$HOME/.config/tmux/tmux.conf.local"; do
            if [ -f "$file" ] && [ ! -L "$file" ]; then
                echo "Backing up $file to $file.bak"
                mv "$file" "$file.bak"
            fi
        done
    fi

    stow -v -R -t "$HOME" -d "$DOTFILES_DIR/stow" "$pkg"
done

# 7. Finalize Shell (z4h should have handled this, but ensuring)
if [ "$SHELL" != "$(which zsh)" ]; then
    echo "Changing shell to zsh..."
    sudo chsh -s "$(which zsh)" "$USER"
fi

echo "Installation complete! Please restart your terminal and follow any interactive prompts."
