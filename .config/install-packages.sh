#!/usr/bin/env bash
set -euo pipefail

# Arch Linux package installer
# Requires: yay (AUR helper)

if ! command -v yay &>/dev/null; then
  echo "ERROR: yay not found. Install yay first."
  echo "  git clone https://aur.archlinux.org/yay-bin.git && cd yay-bin && makepkg -si"
  exit 1
fi

PACKAGES=(
  # Fonts
  noto-fonts
  noto-fonts-cjk
  noto-fonts-emoji
  ttf-jetbrains-mono
  ttf-jetbrains-mono-nerd

  # Bluetooth
  bluez
  bluez-utils

  # Media/Audio
  pipewire
  pipewire-alsa
  pipewire-pulse
  pipewire-jack
  wireplumber
  easyeffects
  gst-plugin-pipewire
  calf
  lsp-plugins
  zam-plugins-lv2
  mda.lv2
  playerctl
  mpv
  brightnessctl

  # Screenshot
  grim
  slurp
  satty
  tesseract
  tesseract-data-eng
  tesseract-data-tha
  wf-recorder
  hyprpicker
  wl-clipboard
  galculator

  # GUI Apps
  ghostty
  spotify
  onlyoffice-bin
  ladybird-bin
	obsidian-bin
	bitwarden-bin
	raindrop

  # Hyprland
  hypridle
  swaylock
  hyprpaper
  waybar
	hyprpolkitagent-git
  hyprtoolkit-git
  hyprland-qt-support-git

  # GPU / Vulkan (driver stack required by the desktop)
  vulkan-radeon

  # Face Authentication and key storage
  howdy-next
  linux-enable-ir-emitter-bin
	gnome-keyring

  # Terminal Essentials
  yazi
  7zip
  unzip
  fish
  eza
  fzf
  jq
  lazygit
  neovim
  ripgrep
  starship
  herdr-bin
  zoxide
	docker
	docker-compose
	docker-buildx
	iptables-nft

  # AI
  pi-coding-agent-bin

  # Code version manager
  mise

  # Misc
  power-profiles-daemon
  tree-sitter-cli
  matugen-bin
  swaync
  gtk-layer-shell
  lua51-lgi
  json-glib
  gsettings-desktop-schemas
  libnotify
  trash-cli
  openssh
	darkman
)

echo "Installing ${#PACKAGES[@]} packages..."
yay -S --needed --noconfirm "${PACKAGES[@]}"

echo "Done."
