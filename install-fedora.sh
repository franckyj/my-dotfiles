#!/usr/bin/env bash
#
# Fedora 44 + Hyprland + Noctalia v5 post-install setup
#
# Based on:
# https://codeberg.org/justaguylinux/oxwm-setup/src/branch/main/install.sh
#

set -Eeuo pipefail


# ─────────────────────────────────────────────────────────────────────────────
# Configuration
# ─────────────────────────────────────────────────────────────────────────────

readonly FEDORA_VERSION="44"
readonly DOTFILES_DIR="$HOME/dev/github/franckyj/my-dotfiles"
readonly LOG_FILE="$HOME/fedora-install.log"

# Log everything to a file as well
exec > >(tee -a "$LOG_FILE") 2>&1


# ─────────────────────────────────────────────────────────────────────────────
# Colors
# ─────────────────────────────────────────────────────────────────────────────

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
NC='\033[0m'


# ─────────────────────────────────────────────────────────────────────────────
# Output helpers
# ─────────────────────────────────────────────────────────────────────────────

die() {
    echo -e "${RED}ERROR: $*${NC}" >&2
    exit 1
}

warn() {
    echo -e "${YELLOW}WARNING: $*${NC}" >&2
}

# Tracks the last announced step for the ERR trap below
CURRENT_STEP=""
trap 'die "step failed: ${CURRENT_STEP:-startup} (line $LINENO)"' ERR

msg() {
    CURRENT_STEP="$*"
    echo -e "${CYAN}$*${NC}"
}

success() {
    echo -e "${GREEN}$*${NC}"
}


# ─────────────────────────────────────────────────────────────────────────────
# Generic installation helpers
# ─────────────────────────────────────────────────────────────────────────────

install_packages() {
    sudo dnf install -y "$@" --allowerasing
}

install_flatpak() {
    flatpak install -y flathub "$1"
}

enable_coprs() {
    local coprs=("$@")

    for copr in "${coprs[@]}"; do
        sudo dnf copr enable -y "$copr"
    done
}


# ─────────────────────────────────────────────────────────────────────────────
# Environment
# ─────────────────────────────────────────────────────────────────────────────

check_environment() {
    msg "checking environment"

    if [[ $EUID -eq 0 ]]; then
        die "Do not run this script as root."
    fi

    if ! command -v sudo >/dev/null 2>&1; then
        die "sudo is required."
    fi

    if [[ ! -f /etc/fedora-release ]]; then
        die "This script is intended for Fedora."
    fi

    local detected_version
    detected_version="$(rpm -E %fedora)"

    if [[ "$detected_version" != "$FEDORA_VERSION" ]]; then
        warn "This script was written for Fedora ${FEDORA_VERSION}, but Fedora ${detected_version} was detected."
    fi

    sudo -v
}


# ─────────────────────────────────────────────────────────────────────────────
# DNF
# ─────────────────────────────────────────────────────────────────────────────

configure_dnf() {
    msg "configuring DNF"

    local dnf_conf="/etc/dnf/dnf.conf"

    local settings=(
        "max_parallel_downloads=10"    # Download multiple packages in parallel
        "fastestmirror=True"            # Prefer faster mirrors
        "keepcache=True"                # Keep downloaded packages in the cache
    )

    for setting in "${settings[@]}"; do
        local key="${setting%%=*}"

        if ! grep -q "^${key}=" "$dnf_conf"; then
            echo "$setting" | sudo tee -a "$dnf_conf" >/dev/null
        fi
    done
}


update_system() {
    msg "updating system"

    sudo dnf upgrade --refresh -y

    local packages=(
        dnf-plugins-core                # DNF plugins such as COPR and repository management
    )

    install_packages "${packages[@]}"
}


# ─────────────────────────────────────────────────────────────────────────────
# Firmware
# ─────────────────────────────────────────────────────────────────────────────

update_firmware() {
    msg "checking firmware updates"

    #sudo fwupdmgr refresh
    #sudo fwupdmgr get-devices
    #sudo fwupdmgr get-updates

    warn "firmware will not be updated automatically."
    warn "run 'sudo fwupdmgr update' after reboot if updates are available."
}


# ─────────────────────────────────────────────────────────────────────────────
# RPM Fusion
# ─────────────────────────────────────────────────────────────────────────────

enable_rpmfusion() {
    msg "enabling RPM Fusion"

    local repositories=(
        "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm"     # RPM Fusion Free repository
        "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm" # RPM Fusion Nonfree repository
    )

    install_packages "${repositories[@]}"
}


enable_hyprland_copr() {
    msg "enabling Hyprland COPR"

    local coprs=(
        lionheartp/Hyprland             # Hyprland COPR repository
    )

    enable_coprs "${coprs[@]}"
}


enable_mise_copr() {
    msg "enabling Mise COPR"

    local coprs=(
        jdxcode/mise                    # Mise COPR repository
    )

    enable_coprs "${coprs[@]}"
}

# ─────────────────────────────────────────────────────────────────────────────
# Hyprland / Wayland
# ─────────────────────────────────────────────────────────────────────────────


install_hyprland() {
    msg "installing Hyprland and Wayland utilities"

    local packages=(
        hyprland                        # Wayland compositor
        hyprland-guiutils                # Hyprland GUI Utilities
        hypridle                         # Idle daemon for Hyprland
        hyprpolkitagent                  # Polkit authentication agent
        xdg-desktop-portal               # Desktop integration portal framework
        xdg-desktop-portal-hyprland      # Hyprland XDG portal backend
        xdg-desktop-portal-gtk           # GTK XDG portal backend
        wl-clipboard                     # Wayland clipboard utilities
        brightnessctl                     # Display/backlight brightness control
        pipewire                          # Audio/video multimedia server
        wireplumber                       # PipeWire session/policy manager
        playerctl                         # MPRIS media player controller
        pavucontrol                       # GUI audio mixer
        adw-gtk3-theme                    # GTK theme used by Noctalia
        nwg-look                          # GTK theme configuration tool
        qt6ct                             # Qt 6 theme configuration tool
        qt5-qtwayland                     # Qt 5 Wayland platform support
        qt6-qtwayland                     # Qt 6 Wayland platform support
    )

    install_packages "${packages[@]}"

    # No hyprpaper:
    # Noctalia provides wallpaper management.
}


# ─────────────────────────────────────────────────────────────────────────────
# Multimedia
# ─────────────────────────────────────────────────────────────────────────────

install_multimedia() {
    msg "installing multimedia support"

    local packages=(
        ffmpeg                           # Audio/video encoding and decoding
        ffmpeg-libs                      # FFmpeg runtime libraries
        libva                             # Video Acceleration API
        libva-utils                        # VA-API diagnostic utilities
        libfreeaptx                        # aptX Bluetooth audio codec
        libldac                            # LDAC Bluetooth audio codec
        fdk-aac                            # AAC audio encoder
    )

    install_packages "${packages[@]}"

    sudo dnf group install -y multimedia --allowerasing

    sudo dnf update @multimedia \
        --setopt="install_weak_deps=False" \
        --exclude=PackageKit-gstreamer-plugin

    sudo dnf group install -y sound-and-video --allowerasing

    sudo dnf swap ffmpeg-free ffmpeg --allowerasing
}


install_intel_media_driver() {
    if lspci | grep -qi 'Intel.*VGA\|Intel.*Display'; then
        msg "Intel graphics detected; installing Intel media driver"

        local packages=(
            intel-media-driver                # Intel hardware video acceleration driver
        )

        install_packages "${packages[@]}"

        sudo dnf swap \
            libva-intel-media-driver \
            intel-media-driver \
            --allowerasing
    else
        msg "Intel graphics not detected; skipping Intel media driver"
    fi
}


install_freeworld_drivers() {
    msg "installing Mesa Freeworld drivers"

    sudo dnf swap \
        mesa-va-drivers \
        mesa-va-drivers-freeworld \
        --allowerasing

    sudo dnf swap \
        mesa-vdpau-drivers \
        mesa-vdpau-drivers-freeworld \
        --allowerasing
}


# ─────────────────────────────────────────────────────────────────────────────
# Basic utilities
# ─────────────────────────────────────────────────────────────────────────────

install_basic_utilities() {
    msg "installing basic utilities"

    local packages=(
        git                               # Distributed version control
        curl                              # Transfer data from URLs
        wget                              # Download files from the web
        unzip                             # Extract ZIP archives
        p7zip                             # 7-Zip archive support
        p7zip-plugins                     # Additional 7-Zip archive formats
        tar                               # Another zip utility
    )

    install_packages "${packages[@]}"
}


# ─────────────────────────────────────────────────────────────────────────────
# Shell
# ─────────────────────────────────────────────────────────────────────────────

install_shell() {
    msg "installing Zsh"

    local packages=(
        zsh                               # Z shell
    )

    install_packages "${packages[@]}"

    local zsh_path
    zsh_path="$(command -v zsh)"

    if [[ "$SHELL" != "$zsh_path" ]]; then
        chsh -s "$zsh_path"
    fi
}


install_starship() {
    msg "installing Starship"

    curl -sS https://starship.rs/install.sh | sh
}


# ─────────────────────────────────────────────────────────────────────────────
# Development tools
# ─────────────────────────────────────────────────────────────────────────────


install_llama_cpp_deps() {
    msg "installing llama cpp dependencies"

    local packages=(
        # intel-oneapi-toolkit # this needs the PUB key
        glslc # needed for llama cpp vulkan
        vulkan-loader # also
        vulkan-loader-devel # also
        mesa-vulkan-drivers # also
        libshaderc # also
        spirv-headers-devel # also
        vulkan-tools # also
    )

    install_packages "${packages[@]}"
}


install_development_tools() {
    msg "installing command-line development tools"

    local packages=(
        duf                               # Modern replacement for df
        mise                              # Development tool/version manager
        stow                              # Symlink manager for dotfiles
        flatpak                           # Application deployment framework
        gcc
        gcc-c++
        openblas-devel
    )

    install_packages "${packages[@]}"
}


# ─────────────────────────────────────────────────────────────────────────────
# Development runtimes
# ─────────────────────────────────────────────────────────────────────────────

install_development_runtimes() {
    msg "installing development runtimes through mise"

    if ! command -v mise >/dev/null 2>&1; then
        die "mise is not available in PATH"
    fi

    # Make mise available to this non-interactive shell.
    eval "$(mise activate bash)"

    # will use the ~/.config/mise/config.toml file to install the runtimes
    mise install
}


install_aspire_cli() {
    msg "installing Aspire CLI through mise"

    if ! command -v mise >/dev/null 2>&1; then
        die "mise is not available in PATH"
    fi

    mise use -g aspire
}


# ─────────────────────────────────────────────────────────────────────────────
# Dotnetup tool
# ─────────────────────────────────────────────────────────────────────────────

install_dotnetup() {
    msg "installing dotnetup"

    curl -fsSL https://aka.ms/dotnetup/get-dotnetup.sh | bash
}


# ─────────────────────────────────────────────────────────────────────────────
# Applications
# ─────────────────────────────────────────────────────────────────────────────

install_ghostty() {
    msg "installing Ghostty terminal"

    # https://ghostty.org/docs/install/binary#fedora
    enable_coprs "scottames/ghostty"

    local packages=(
        ghostty                            # GPU-accelerated terminal emulator
    )

    install_packages "${packages[@]}"
}


install_thunar() {
    msg "installing Thunar file manager"

    local packages=(
        thunar                             # File manager for Xfce/GTK desktops
    )

    install_packages "${packages[@]}"
}


install_brave() {
    msg "installing Brave browser"

    local repositories=(
        "https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo" # Brave DNF repository
    )

    for repository in "${repositories[@]}"; do
        sudo dnf config-manager addrepo --from-repofile="$repository" --overwrite
    done

    local keys=(
        "https://brave-browser-rpm-release.s3.brave.com/brave-core.asc"    # Brave repository signing key
    )

    for key in "${keys[@]}"; do
        sudo rpm --import "$key"
    done

    local packages=(
        brave-browser                      # Chromium-based web browser
    )

    install_packages "${packages[@]}"
}


install_docker_engine() {
    msg "installing Docker Engine from Docker's Fedora repository"

    sudo dnf config-manager addrepo \
        --from-repofile=https://download.docker.com/linux/fedora/docker-ce.repo \
        --overwrite

    local packages=(
        docker-ce                  # Docker Engine
        docker-ce-cli              # Docker command-line interface
        containerd.io              # Container runtime
        docker-buildx-plugin       # Docker Buildx
        docker-compose-plugin      # Docker Compose
    )

    install_packages "${packages[@]}"
    sudo systemctl enable --now docker
}

enable_terra_repo() {
    msg "Enabling Terra repo"

    sudo dnf config-manager addrepo --from-repofile="https://github.com/terrapkg/subatomic-repos/raw/main/terra.repo" --overwrite
}


install_noctalia() {
    msg "installing Noctalia"

    local packages=(
        noctalia-git                       # Wayland desktop shell
    )

    install_packages "${packages[@]}"
}


install_noctalia_greeter() {
    msg "Installing Noctalia Greeter"

    local packages=(
        greetd
        noctalia-greeter
    )

    install_packages "${packages[@]}"

    if [[ ! -d /var/lib/noctalia-greeter ]]; then
        sudo mkdir /var/lib/noctalia-greeter
    fi

    sudo cp "$DOTFILES_DIR/noctalia/dot-config/noctalia/greeter.toml" /var/lib/noctalia-greeter/greeter.toml
    sudo noctalia-greeter passwordless-sync enable zibbble

    msg "Creating the greeter user"

    sudo groupadd -r greeter || true
    sudo useradd -r -g greeter -d /var/lib/noctalia-greeter -s /sbin/nologin -c "greetd user for noctalia-greeter" greeter || true
    sudo install -d -m 0750 -o greeter -g greeter /var/lib/noctalia-greeter || true

    msg "Enabling greetd (next reboot)"

    sudo systemctl enable greetd
}


install_pi_coding_agent_config() {
    msg "installing pi-local-models extension"

    if ! command -v pi >/dev/null 2>&1; then
        die "pi is not installed or not in PATH; install it first (e.g. via mise) and re-run"
    fi

    pi install npm:pi-local-models

    msg "creating local-models.json for llama-cpp server"
    mkdir -p "$HOME/.pi/agent"
    cat > "$HOME/.pi/agent/local-models.json" <<EOF
{
    "url": "http://127.0.0.1:8080",
    "apiKey": "1234"
}
EOF
}


install_zed_editor() {
    msg "installing zed editor"

    local packages=(
        zed
    )

    install_packages "${packages[@]}"
}


install_learnharness() {
    msg "installing LearnHarness"

    # The project ships only an AppImage and a .deb for Linux; use the
    # AppImage. Mounting it requires the FUSE 2 userspace. 'fuse' provides
    # the mount helper; the libfuse.so.2 runtime the AppImage dlopen()s
    # lives in 'fuse-libs' on recent Fedora releases.
    install_packages fuse fuse-libs

    local app_dir="$HOME/.local/opt/learnharness"
    local app_path="$app_dir/LearnHarness.AppImage"

    # Release asset names embed the version, so resolve the latest release
    # from the electron-updater manifest, which lives at a stable URL.
    local manifest version asset
    manifest="$(curl -fsSL https://github.com/amosblomqvist/learnharness/releases/latest/download/latest-linux.yml)"
    version="$(sed -n 's/^version: //p' <<<"$manifest")"
    asset="$(sed -n 's#^  - url: \(LearnHarness-.*\.AppImage\)$#\1#p' <<<"$manifest")"

    if [[ -z "$version" || -z "$asset" ]]; then
        die "could not resolve the latest LearnHarness AppImage"
    fi

    mkdir -p "$app_dir"

    if [[ -x "$app_path" ]]; then
        msg "LearnHarness is already installed; in-app updates will keep it current"
    else
        msg "downloading LearnHarness $version"

        curl -fL --retry 3 -o "$app_path" \
            "https://github.com/amosblomqvist/learnharness/releases/download/v${version}/${asset}"

        chmod +x "$app_path"
    fi

    # Extract the icon from the AppImage so desktop entries and launchers
    # can show it. Extraction does not require FUSE.
    local extract_dir="$app_dir/.extract"
    rm -rf "$extract_dir"
    mkdir -p "$extract_dir"
    (cd "$extract_dir" && "$app_path" --appimage-extract >/dev/null)

    local icon_src
    icon_src="$(find "$extract_dir/squashfs-root/usr/share/icons" -name '*.png' 2>/dev/null | sort | tail -n1)"

    if [[ -n "$icon_src" ]]; then
        local icon_path="$HOME/.local/share/icons/hicolor/512x512/apps/learnharness.png"
        mkdir -p "$(dirname "$icon_path")"
        install -D -m 0644 "$icon_src" "$icon_path"
    else
        warn "no icon found inside the LearnHarness AppImage; the desktop entry will use a generic icon"
    fi

    rm -rf "$extract_dir"

    # Desktop entry so launchers (wofi, rofi, etc.) can find the app
    mkdir -p "$HOME/.local/share/applications"
    cat > "$HOME/.local/share/applications/learnharness.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=LearnHarness
Comment=An agent harness for learning
Exec=$app_path
Icon=learnharness
Terminal=false
Categories=Education;
StartupWMClass=LearnHarness
EOF

    update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
}


# ─────────────────────────────────────────────────────────────────────────────
# Fonts
# ─────────────────────────────────────────────────────────────────────────────

install_fonts() {
    msg "installing fonts"

    local packages=(
        jetbrains-mono-fonts               # Monospaced programming font
        jetbrainsmono-nerd-fonts           # JetBrains Mono Nerd Font for programming
        cascadia-code-fonts                # Microsoft's programming font
        cascadia-mono-nf-fonts             # Cascadia Mono Nerd Font for programming
        fira-code-fonts                    # Programming font with ligatures
        firacode-nerd-fonts                # Fira Code Nerd Font for programming
        firamono-nerd-fonts                # Fira Mono Nerd Font for programming
        google-noto-sans-fonts             # General-purpose sans-serif font
        google-noto-serif-fonts            # General-purpose serif font
        google-noto-emoji-fonts            # Unicode emoji font
        adobe-source-code-pro-fonts        # Monospaced programming font
        liberation-fonts                   # Metric-compatible replacement fonts
    )

    install_packages "${packages[@]}"
}


# ─────────────────────────────────────────────────────────────────────────────
# Flatpak
# ─────────────────────────────────────────────────────────────────────────────

configure_flatpak() {
    msg "configuring Flathub"

    local remotes=(
        "https://dl.flathub.org/repo/flathub.flatpakrepo" # Flathub repository
    )

    for remote in "${remotes[@]}"; do
        sudo flatpak remote-add \
            --if-not-exists \
            flathub \
            "$remote"
    done

    sudo flatpak update -y
}


install_flatpak_apps() {
    msg "installing Flatpak applications"

    local apps=(
        com.valvesoftware.Steam              # Steam gaming client
        com.discordapp.Discord               # Discord chat application
    )

    for app in "${apps[@]}"; do
        install_flatpak "$app"
    done
}


# ─────────────────────────────────────────────────────────────────────────────
# Dotfiles
# ─────────────────────────────────────────────────────────────────────────────

checkout_dotfiles() {
    msg "checking out dotfiles"

    mkdir -p "$(dirname "$DOTFILES_DIR")"

    if [[ -d "$DOTFILES_DIR/.git" ]]; then
        git -C "$DOTFILES_DIR" pull --ff-only
    else
        git clone \
            https://github.com/franckyj/my-dotfiles.git \
            "$DOTFILES_DIR" ||
            die "Failed to checkout my-dotfiles"
    fi
}


install_dotfiles() {
    msg "creating dotfile symlinks with Stow"

    local stow_packages=(
        ghostty                           # Ghostty terminal configuration
        git                               # Git configuration
        helix                             # Helix editor configuration
        herdr                             # Herdr configuration
        hyprland                          # Hyprland configuration
        mise                              # mise configuration
        noctalia                          # Noctalia configuration
        starship                          # Starship prompt configuration
        zsh                               # Zsh configuration
        zed                               # Modern editor
    )

    # remove the .zsh file if it's already there
    if [[ -e /home/zibbble/.zshrc ]]; then
        if [[ -e /home/zibbble/.zshrc.backup ]]; then
            rm /home/zibbble/.zshrc.backup
        fi

        mv /home/zibbble/.zshrc /home/zibbble/.zshrc.backup
    fi

    for package in "${stow_packages[@]}"; do
        stow \
            -d "$DOTFILES_DIR" \
            -v \
            -t "$HOME" \
            "$package" \
            --dotfiles ||
            die "Failed to create symlinks with Stow - [$package]"
    done
}


# ─────────────────────────────────────────────────────────────────────────────
# Wallpapers
# ─────────────────────────────────────────────────────────────────────────────

install_wallpapers() {
    msg "checking out wallpapers from MyLinuxForWork"

    local wallpapers="$HOME/Pictures/Wallpapers"

    mkdir -p "$HOME/Pictures"

    if [[ -d "$wallpapers/.git" ]]; then
        git -C "$wallpapers" pull --ff-only
    elif [[ -e "$wallpapers" ]]; then
        warn "$wallpapers already exists and is not a Git repository; skipping wallpaper installation"
    else
        git clone \
            https://github.com/mylinuxforwork/wallpaper.git \
            "$wallpapers"
    fi
}


install_cursor_themes() {
    msg "installing cursor themes"

    local packages=(
        bibata-cursor-theme
    )

    install_packages "${packages[@]}"
}


# ─────────────────────────────────────────────────────────────────────────────
# System services
# ─────────────────────────────────────────────────────────────────────────────

enable_ssd_trim() {
    msg "enabling SSD TRIM"

    sudo systemctl enable --now fstrim.timer
}


enable_graphical_login() {
    msg "enabling graphical login"

    sudo systemctl set-default graphical.target
}


install_wifi_firmware() {
    msg "installing the missing WiFi firmware"

    install_packages iwlwifi-mvm-firmware
}


install_sound_firmware() {
    msg "installing the missing sound firmware"

    install_packages alsa-sof-firmware
}


# ─────────────────────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────────────────────

main() {
    msg "──────────────────────────────────────────"
    msg " Fedora 44 Post-Install Setup"
    msg "──────────────────────────────────────────"

    check_environment
    checkout_dotfiles

    configure_dnf
    update_system
    enable_rpmfusion
    update_firmware

    enable_hyprland_copr
    install_hyprland

    install_multimedia
    install_intel_media_driver
    # install_freeworld_drivers

    install_basic_utilities

    install_shell
    install_starship
    install_dotnetup

    enable_mise_copr
    enable_terra_repo
    # install_llama_cpp_deps
    install_development_tools

    install_ghostty
    install_thunar
    install_docker_engine
    install_brave
    install_fonts
    install_noctalia
    install_noctalia_greeter

    install_dotfiles

    install_development_runtimes
    install_aspire_cli

    configure_flatpak
    install_flatpak_apps

    install_pi_coding_agent_config
    install_zed_editor
    install_learnharness

    install_wallpapers
    install_cursor_themes

    enable_ssd_trim
    enable_graphical_login

    install_wifi_firmware
    install_sound_firmware

    success "──────────────────────────────────────────"
    success " Installation completed successfully!"
    success "──────────────────────────────────────────"

    msg "Reboot your system to apply all changes."
}

main "$@"
