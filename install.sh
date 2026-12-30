#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

C_RESET=$(tput sgr0)
C_BOLD=$(tput bold)
C_BLUE=$(tput setaf 4)
C_GREEN=$(tput setaf 2)
C_YELLOW=$(tput setaf 3)
C_RED=$(tput setaf 1)

declare -A log_types=(
    [INFO]="$C_BLUE"
    [WARN]="$C_YELLOW"
    [SUCCESS]="$C_GREEN"
    [FINISH]="$C_GREEN"
    [ERROR]="$C_RED"
) 

bold() { printf "%s%s%s" "$C_BOLD" "$*" "$C_RESET"; }
print_log() { printf "%s%s %s\n" "${log_types[$1]}" "$(bold "[$1]:")" "${*:2}"; }

echo "---- Starting installation -----"

print_log "INFO" "Checking for pacman..."
if ! command -v pacman >/dev/null 2>&1; then
    print_log "ERROR" "Pacman is not installed. Only Arch Linux systems are supported."
    exit 1
fi

# config pacman
print_log "INFO" "Configuring $(bold "/etc/pacman.conf")..."
sudo ln -sf "$SCRIPT_DIR/pacman/pacman.conf" "/etc/pacman.conf"
print_log "SUCCESS" "Configuration installed."

print_log "WARN" "Refresh and upgrade packages..."
sudo pacman -Suy --noconfirm

print_log "INFO" "Checking packages..."
pkgs=(
    base-devel diffutils git man-db
    man-pages neovim bat fastfetch
    tmux bash-completion starship fd
    vivid ripgrep git-delta bat-extras
    fzf eza zoxide lua-language-server
    zip unzip ttf-firacode-nerd alacritty
    xdg-utils polkit-kde-agent go docker-buildx
    docker docker-compose noto-fonts-cjk
    dnsmasq bind php php-fpm php-gd php-sqlite
    php-pgsql composer nodejs npm stylua go-task
    jq python python-pip uv noto-fonts-emoji
    tree bash-language-server tree-sitter-cli
    gopls
)
missing_pkgs=()
for pkg in "${pkgs[@]}"; do
    if ! pacman -Q "$pkg" >/dev/null 2>&1; then
        missing_pkgs+=("$pkg")
        print_log "WARN" "$pkg is missing."
    else
        print_log "SUCCESS" "$pkg found."
    fi
done
if ((${#missing_pkgs[@]})); then
    print_log "INFO" "Installing missing packages..."
    sudo pacman -S --noconfirm "${missing_pkgs[@]}"
    print_log "SUCCESS" "All missing packages installed."
else
    print_log "SUCCESS" "All packages are already installed."
fi

declare -A configs=(
    [".gitconfig"]="git/gitconfig"
    ["gitwork.inc"]="git/gitwork.inc"
    [".inputrc"]="readline/inputrc"
    # [".bashrc"]="bash/bashrc.bash"
    [".config/tmux"]="tmux/"
    [".ripgreprc"]="ripgrep/ripgreprc"
    [".config/fastfetch"]="fastfetch/"
    [".config/starship.toml"]="starship/starship.toml"
    [".config/nvim"]="nvim/"
    [".config/alacritty"]="alacritty"
    [".config/mako"]="mako"
)
for config in "${!configs[@]}"; do
    print_log "INFO" "Configuring $(bold "~/$config")..."
    if [[ ! -e "$HOME/$config" ]]; then
        mkdir -p "$(dirname "$HOME/$config")"
        ln -s "$SCRIPT_DIR/${configs[$config]}" "$HOME/$config"
        print_log "SUCCESS" "Configuration installed."
    else
        print_log "WARN" "$(bold "~/$config") already exists."
    fi
done

# install rust
install_rs() {
    local tmp_dir=$1
    
    if ! curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs -o "$tmp_dir/rs_install.sh"; then
        print_log "ERROR" "$(bold "rust") not downloaded."
        return 0
    fi

    bat "$tmp_dir/rs_install.sh"
    read -r -p "Continue installation? [y/N] " answer
    if [[ ! "$answer" =~ ^[yY]|[yY][eE][sS]$ ]]; then
        print_log "WARN" "$(bold "rust") installation canceled."
        return 0
    fi

    sh "$tmp_dir/rs_install.sh"
    if [[ $? == 0 ]]; then
        print_log "SUCCESS" "$(bold "rust") installed."
    else
        print_log "ERROR" "$(bold "rust") not installed."
    fi

    return 0
}

print_log "INFO" "Installing $(bold "rust")..."
tmp_dir=$(mktemp -d)
install_rs "$tmp_dir"
rm -rf "$tmp_dir"

# reload mako
# print_log "INFO" "Reload $(bold "mako")..."
# if command -v makoctl >/dev/null 2>&1; then
#     makoctl reload
#     print_log "SUCCESS" "Mako realoaded."
# else
#     print_log "WARN" "$(bold "makoctl") no available!"
# fi

# create .env
if [[ ! -f "$SCRIPT_DIR/.env" ]]; then
    cp "$SCRIPT_DIR/.env.example" "$SCRIPT_DIR/.env"
    print_log "SUCCESS" "Created $(bold ".env") using $(bold .env.example)"
fi

# create user-local bin directory
mkdir -pv "$HOME/.local/bin"

# docker
print_log "INFO" "Checking $(bold "docker") group..."
if getent group docker >/dev/null; then
    print_log "WARN" "Group $(bold "docker") already exists."
else
    sudo groupadd docker
    print_log "INFO" "Group created."
fi
print_log "INFO" "Check user group..."
usr="$(id -un)"
if id -nG "$usr" | grep -qw docker; then
    print_log "WARN" "User added to the $(bold "docker") group."
    print_log "WARN" "Log out and log back in for the change to take effect."
else
    sudo usermod -aG docker "$usr"
    print_log "INFO" "$usr added to $(bold "docker") group."
fi
print_log "INFO" "Enable $(bold "docker.service")..."
sudo systemctl enable docker.service
print_log "INFO" "Enable $(bold "containerd.service")..."
sudo systemctl enable containerd.service

# install phpantom_lsp
print_log "INFO" "Installing $(bold "phpantom_lsp")..."
if command -v cargo >/dev/null 2>&1; then
    cargo install phpantom_lsp --locked
    print_log "SUCCESS" "$(bold "phpantom_lsp") installed."
else
    print_log "WARN" "$(bold "cargo") not installed."
fi

# install sqls
print_log "INFO" "Installing $(bold "sqls")..."
if command -v go >/dev/null 2>&1; then
    go install github.com/sqls-server/sqls@latest
    print_log "SUCCESS" "$(bold "sqls") installed."
else
    print_log "WARN" "$(bold "go") not installed."
fi

# install yaml-language-server
print_log "INFO" "Installing $(bold "yaml-language-server")..."
if command -v npm >/dev/null 2>&1; then
    sudo npm install -g yaml-language-server
    print_log "SUCCESS" "$(bold "yaml-language-server") installed."
else
    print_log "WARN" "$(bold "npm") not installed."
fi

# install basedpyright
print_log "INFO" "Installing $(bold "basedpyright")..."
if command -v uv >/dev/null 2>&1; then
    uv tool install basedpyright
    print_log "SUCCESS" "$(bold "basedpyright") installed."
else
    print_log "WARN" "$(bold "uv") not installed."
fi

# install ruff
print_log "INFO" "Installing $(bold "ruff")..."
if command -v uv >/dev/null 2>&1; then
    uv tool install ruff
    print_log "SUCCESS" "$(bold "ruff") installed."
else
    print_log "WARN" "$(bold "uv") not installed."
fi

# install typescript and typescript-language-server
print_log "INFO" "Installing $(bold "typescript and typescript-language-server")..."
if command -v npm >/dev/null 2>&1; then
    sudo npm install -g typescript-language-server typescript@6
    print_log "SUCCESS" "$(bold "typescript and typescript-language-server") installed."
else
    print_log "WARN" "$(bold "npm") not installed."
fi

print_log "FINISH" "Installation completed. Restart your terminal."
