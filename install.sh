#!/usr/bin/env bash
set -Eeuo pipefail

# ===========================================================
#  Dotfiles Installer
#  Works on macOS (Homebrew) and Linux/Codespaces (apt)
# ===========================================================

# --- Helpers ------------------------------------------------
info()    { printf "\033[0;34m[INFO]\033[0m  %s\n" "$1"; }
ok()      { printf "\033[0;32m[OK]\033[0m    %s\n" "$1"; }
warn()    { printf "\033[1;33m[WARN]\033[0m  %s\n" "$1"; }
err()     { printf "\033[0;31m[ERR]\033[0m   %s\n" "$1"; }

on_error() {
  err "${FUNCNAME[1]:-install.sh} failed at line $2 (exit $1): $3"
}
trap 'on_error $? $LINENO "$BASH_COMMAND"' ERR

# --- Environment Detection ---------------------------------
if [[ -d "/workspaces/.codespaces/.persistedshare/dotfiles/" ]]; then
  DOTFILES_ROOT="/workspaces/.codespaces/.persistedshare/dotfiles"
  IS_CODESPACE=true
else
  DOTFILES_ROOT="${DOTFILES_ROOT:-$HOME/.dotfiles}"
  IS_CODESPACE=false
fi
export DOTFILES_ROOT

info "Dotfiles:  $DOTFILES_ROOT"
info "OS:        $OSTYPE"
info "Codespace: $IS_CODESPACE"
echo ""

# Codespaces runs this script with a stdin pipe that never closes, so any
# prompt would wait forever. Reading from /dev/null makes prompts fail instead.
if [ ! -t 0 ]; then
  exec </dev/null
fi

# --- Homebrew ----------------------------------------------
install_homebrew() {
  if [[ "$OSTYPE" != "darwin"* ]] || [[ "$IS_CODESPACE" == true ]]; then
    return
  fi

  if command -v brew >/dev/null 2>&1; then
    ok "Homebrew already installed"
  else
    info "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    ok "Homebrew installed"
  fi

  local brew_bin
  if command -v brew >/dev/null 2>&1; then
    brew_bin="$(command -v brew)"
  elif [[ -x /opt/homebrew/bin/brew ]]; then
    brew_bin="/opt/homebrew/bin/brew"
  elif [[ -x /usr/local/bin/brew ]]; then
    brew_bin="/usr/local/bin/brew"
  else
    err "Homebrew installed, but brew was not found"
    return 1
  fi

  eval "$("$brew_bin" shellenv)"
}

# --- macOS apps --------------------------------------------
install_brewfile() {
  if [[ "$OSTYPE" != "darwin"* ]] || [[ "$IS_CODESPACE" == true ]]; then
    return
  fi

  if [[ ! -f "$DOTFILES_ROOT/Brewfile" ]]; then
    err "Brewfile not found at $DOTFILES_ROOT/Brewfile"
    return 1
  fi

  info "Installing apps from Brewfile..."
  brew bundle --no-upgrade --file="$DOTFILES_ROOT/Brewfile"
  ok "Brewfile apps installed"
}

# --- Oh-My-Zsh ---------------------------------------------
install_omz() {
  if [ -d "$HOME/.oh-my-zsh" ]; then
    ok "Oh-My-Zsh already installed"
    # Ensure current user owns the directory (may be root from prior install)
    if [ ! -w "$HOME/.oh-my-zsh/custom" ]; then
      info "Fixing Oh-My-Zsh directory permissions..."
      sudo chown -R "$(id -u):$(id -g)" "$HOME/.oh-my-zsh"
    fi
  else
    info "Installing Oh-My-Zsh..."
    RUNZSH=no KEEP_ZSHRC=yes \
      sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
    ok "Oh-My-Zsh installed"
  fi
}

# --- OMZ Plugins --------------------------------------------
install_omz_plugins() {
  local custom_dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

  local -a names urls
  names=(zsh-nvm            zsh-autosuggestions                   zsh-syntax-highlighting)
  urls=(
    "https://github.com/lukechilds/zsh-nvm"
    "https://github.com/zsh-users/zsh-autosuggestions"
    "https://github.com/zsh-users/zsh-syntax-highlighting"
  )

  for i in "${!names[@]}"; do
    local dir="$custom_dir/plugins/${names[$i]}"
    if [ -d "$dir" ]; then
      ok "${names[$i]} already installed"
    else
      info "Cloning ${names[$i]}..."
      git clone --depth 1 "${urls[$i]}" "$dir"
      ok "${names[$i]} installed"
    fi
  done
}

# --- Starship -----------------------------------------------
install_starship() {
  if command -v starship >/dev/null 2>&1; then
    ok "Starship already installed"
  else
    info "Installing Starship..."
    sh -c "$(curl -fsSL https://starship.rs/install.sh)" -- --yes
    ok "Starship installed"
  fi
}

# --- NVM ----------------------------------------------------
install_nvm() {
  if [ -d "$HOME/.nvm" ]; then
    ok "NVM already installed"
  else
    info "Installing NVM..."
    curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
    ok "NVM installed"
  fi
}

# --- fzf ----------------------------------------------------
install_fzf() {
  if command -v fzf >/dev/null 2>&1; then
    ok "fzf already installed"
  else
    info "Installing fzf..."
    if [[ "$OSTYPE" == "darwin"* ]]; then
      brew install fzf
      "$(brew --prefix)/opt/fzf/install" --key-bindings --completion --no-update-rc --no-bash --no-fish
    else
      sudo apt-get update -qq
      sudo apt-get install -y -qq fzf
    fi
    ok "fzf installed"
  fi
}

# --- eza ----------------------------------------------------
install_eza() {
  if command -v eza >/dev/null 2>&1; then
    ok "eza already installed"
  else
    info "Installing eza..."
    if [[ "$OSTYPE" == "darwin"* ]]; then
      brew install eza
    elif command -v apt-get >/dev/null 2>&1; then
      sudo mkdir -p /etc/apt/keyrings
      wget -qO- https://raw.githubusercontent.com/eza-community/eza/main/deb.asc \
        | sudo gpg --dearmor -o /etc/apt/keyrings/gierens.gpg
      echo "deb [signed-by=/etc/apt/keyrings/gierens.gpg] http://deb.gierens.de stable main" \
        | sudo tee /etc/apt/sources.list.d/gierens.list
      sudo chmod 644 /etc/apt/keyrings/gierens.gpg /etc/apt/sources.list.d/gierens.list
      sudo apt-get update -qq
      sudo apt-get install -y -qq eza
    elif command -v dnf >/dev/null 2>&1; then
      sudo dnf install -y eza
    elif command -v pacman >/dev/null 2>&1; then
      sudo pacman -S --noconfirm eza
    else
      warn "Could not install eza — unsupported package manager"
      warn "Install manually: https://eza.rocks/"
    fi
    ok "eza installed"
  fi
}

# --- zoxide -------------------------------------------------
install_zoxide() {
  if command -v zoxide >/dev/null 2>&1; then
    ok "zoxide already installed"
  else
    info "Installing zoxide..."
    curl -fsSL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh \
      | sh -s -- --bin-dir /usr/local/bin --man-dir /usr/local/share/man
    ok "zoxide installed"
  fi
}

# --- 1up MCP server -----------------------------------------
register_1up_mcp() {
  local bin_path="$1"
  local config="$HOME/.copilot/mcp-config.json"

  if ! command -v jq >/dev/null 2>&1; then
    warn "jq not found — add 1up to $config manually"
    return
  fi

  mkdir -p "$HOME/.copilot"
  [ -s "$config" ] || echo '{"mcpServers":{}}' > "$config"

  local tmp
  tmp="$(mktemp)"

  # Copilot CLI prefixes every tool with the server key, and some providers reject
  # tool names starting with a digit, so key on "oneup" and drop any legacy "1up" key.
  if jq --arg cmd "$bin_path" '
        .mcpServers //= {}
        | del(.mcpServers["1up"])
        | .mcpServers.oneup = {
            type: "local",
            command: $cmd,
            args: [],
            env: { GITHUB_TOKEN: "${GITHUB_TOKEN}" },
            tools: ["*"]
          }
      ' "$config" > "$tmp"; then
    mv "$tmp" "$config"
    ok "Registered 1up MCP server in $config"
  else
    rm -f "$tmp"
    warn "Could not update $config — add 1up manually"
  fi
}

install_1up() {
  if ! command -v go >/dev/null 2>&1; then
    warn "Go not found — skipping 1up MCP server (install from https://go.dev/dl/)"
    return
  fi

  local goprivate
  goprivate="$(go env GOPRIVATE)"
  case ",$goprivate," in
    *",github.com/github/*,"*)
      ok "GOPRIVATE already covers github.com/github/*"
      ;;
    *)
      # github/1up is private, so the module must bypass the public proxy and sum DB.
      go env -w GOPRIVATE="${goprivate:+$goprivate,}github.com/github/*"
      ok "Added github.com/github/* to GOPRIVATE"
      ;;
  esac

  local gobin
  gobin="$(go env GOBIN)"
  [ -n "$gobin" ] || gobin="$(go env GOPATH)/bin"

  info "Installing 1up..."
  if go install github.com/github/1up@latest; then
    ok "1up installed to $gobin/1up"
  else
    warn "go install github.com/github/1up@latest failed — check access to github/1up"
    return
  fi

  register_1up_mcp "$gobin/1up"
}

# --- Symlinks -----------------------------------------------
create_symlinks() {
  info "Creating symlinks..."
  mkdir -p "$HOME/.config"

  ln -sf "$DOTFILES_ROOT/.zshrc"       "$HOME/.zshrc"
  ln -sf "$DOTFILES_ROOT/starship.toml" "$HOME/.config/starship.toml"
  ln -sf "$DOTFILES_ROOT/.gitconfig"   "$HOME/.gitconfig"
  ln -sf "$DOTFILES_ROOT/.tmux.conf"   "$HOME/.tmux.conf"
  ln -sfn "$DOTFILES_ROOT/nvim"         "$HOME/.config/nvim"
  ln -sfn "$DOTFILES_ROOT/television"   "$HOME/.config/television"

  mkdir -p "$HOME/.zsh/completions"
  ln -sf "$DOTFILES_ROOT/_sesh"        "$HOME/.zsh/completions/_sesh"

  mkdir -p "$HOME/.copilot"
  ln -sf "$DOTFILES_ROOT/copilot/copilot-instructions.md" "$HOME/.copilot/copilot-instructions.md"

  mkdir -p "$HOME/.copilot/skills"
  # A renamed or deleted skill leaves a dangling link that Copilot still tries to load.
  for link in "$HOME/.copilot/skills"/*; do
    if [ -L "$link" ] && [ ! -e "$link" ]; then
      rm -f "$link"
    fi
  done
  for skill in "$DOTFILES_ROOT/copilot/skills"/*/; do
    [ -f "$skill/SKILL.md" ] || continue
    ln -sfn "${skill%/}" "$HOME/.copilot/skills/$(basename "$skill")"
  done

  ok "Linked .zshrc → ~/.zshrc"
  ok "Linked starship.toml → ~/.config/starship.toml"
  ok "Linked .gitconfig → ~/.gitconfig"
  ok "Linked .tmux.conf → ~/.tmux.conf"
  ok "Linked nvim → ~/.config/nvim"
  ok "Linked television → ~/.config/television"
  ok "Linked _sesh → ~/.zsh/completions/_sesh"
  ok "Linked copilot/copilot-instructions.md → ~/.copilot/copilot-instructions.md"
  for skill in "$DOTFILES_ROOT/copilot/skills"/*/; do
    [ -f "$skill/SKILL.md" ] || continue
    ok "Linked copilot/skills/$(basename "$skill") → ~/.copilot/skills/$(basename "$skill")"
  done
}

# --- Scripts ------------------------------------------------
setup_scripts() {
  if [ -d "$DOTFILES_ROOT/scripts" ]; then
    chmod +x "$DOTFILES_ROOT/scripts"/*
    ok "Scripts are executable"
  else
    warn "No scripts directory found"
  fi
}

# --- Default Shell ------------------------------------------
login_shell() {
  if [[ "$OSTYPE" == "darwin"* ]]; then
    dscl . -read "/Users/$1" UserShell | awk '{print $2}'
  else
    getent passwd "$1" | cut -d: -f7
  fi
}

set_default_shell() {
  local zsh_path user
  if ! zsh_path="$(command -v zsh)"; then
    err "zsh not found"
    return 1
  fi
  user="$(id -un)"

  if [ "$(login_shell "$user")" = "$zsh_path" ]; then
    ok "zsh is already the default shell"
    return
  fi

  info "Setting zsh as default shell..."
  if sudo -n true 2>/dev/null; then
    sudo -n chsh -s "$zsh_path" "$user"
  elif [ -t 0 ]; then
    chsh -s "$zsh_path"
  else
    warn "Skipping default shell: chsh needs a password and no terminal is attached"
    warn "Run manually: chsh -s $zsh_path"
    return
  fi

  if [ "$(login_shell "$user")" = "$zsh_path" ]; then
    ok "Default shell set to zsh"
  else
    err "Default shell is still $(login_shell "$user")"
    return 1
  fi
}

# --- Main ---------------------------------------------------
usage() {
  cat <<'EOF'
Usage: install.sh [--symlinks-only]

  (no options)      Full install: packages, tools, symlinks, and shell setup.
  --symlinks-only   Refresh symlinks and script permissions only. Use this to
                    pick up new or renamed files (such as a Copilot skill) in an
                    environment that is already set up, without re-running the
                    package and network steps.
  -h, --help        Show this message.
EOF
}

main() {
  case "${1:-}" in
    --symlinks-only)
      create_symlinks
      setup_scripts
      echo ""
      ok "Symlinks refreshed. Restart your Copilot session to load new skills."
      return
      ;;
    -h|--help)
      usage
      return
      ;;
    "") ;;
    *)
      err "Unknown option: $1"
      echo ""
      usage
      return 1
      ;;
  esac

  echo "==========================================================="
  echo "                  Installing dotfiles                      "
  echo "==========================================================="
  echo ""

  install_homebrew
  install_brewfile
  install_omz
  install_omz_plugins
  install_starship
  install_nvm
  install_fzf
  install_eza
  install_zoxide
  install_1up
  create_symlinks
  setup_scripts
  set_default_shell

  echo ""
  echo "==========================================================="
  echo "               Installation complete! 🎉                  "
  echo "==========================================================="
  echo "Restart your terminal or run:  source ~/.zshrc"
}

main "$@"