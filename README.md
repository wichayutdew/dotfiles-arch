# System

| Type | Name |
| --- | --- |
| OS | Arch Linux |
| Bootloader | Limine |
| Display Manager (DM) | LY |
| Compositor | Hyprland |

# Pre-Requisutes

## Create free partition on hardware disk (If dual boot is needed)

- Disable Windows' BitLocker encryption - using command prompt as administrator

```bash
    manage-bde -status                # To check the status
    manage-bde -off <DriveLetter>:    # To disable the feature
```

- Shrinken the Windows drive to make space for Arch

## Bootable Arch linux USB drive (using Rufus)

- Download [Arch Linux ISO](https://archlinux.org/download)
- Use Rufus to burn the ISO file to USB drive

> check the device's mainboard/hard disk for `Partition Scheme` and `Target System`
> Usually newer hardware are on `GPT` and `UEFI`
> Leave File System as `FAT32`

# Installing Arch

- Enter BIOS mode -- disable `secure boot` and select Bootable USB drive as a primary
- Select 1st Arch installation method `Arch Linux install medium (x86_64, UEFI)` and wait for the drive preparation
- Start the installation process on terminal shell (if the font is too small run `setfont ter-132n`)
- Connect to wifi using `iwctl` command

```bash
    device list # will usually rounded `wlan0`
    station wlan0 get-networks
    station wlan0 connect <WIFI-SSID>
    ## type wifi password
    exit

    ## try ping google.com to see if network is established
 ```

- update system to latest version `pacman -Syu`

## Partitioning Drive

> `lsblk` to list all the virtual drives (the hard disk is usually called `nvme0n1`)
> `fdisk -l` for more verbose drives info

- `cfdisk /dev/nvme0n1` to create 4 partitions `boot`, `swap`, `root`, `home`

> `boot` is to boot the OS (EFI system ~1G)
> `root` is to stored all the OS related files (Linux filesystem ~75G)
> `swap` is to support RAM usage when it runs out (Linux swap ~4G)
> `home` is the main drive for daily usage (Linux filesystem the rest of the spaces)
> each partition of the drive will be named `/dev/nvme0n1p{partitionId}`

- Formatting each drives (can update to other format if wanted)

```bash
    mkfs.fat -F 32 /dev/nvme0n1p{..} ## boot
    mkfs.ext4 /dev/nvme0n1p{..}      ## root
    mkswap /dev/nvme0n1p{..}         ## swap
    mkfs.ext4 /dev/nvme0n1p{..}      ## home
```

- Mounting the partition

```bash
    mount /dev/nvme0n1p{..} /mnt      ## root
    mkdir /mnt/home
    mkdir /mnt/boot
    mount /dev/nvme0n1p{..} /mnt/home ## home
    mount /dev/nvme0n1p{..} /mnt/boot ## boot
    swapon /dev/nvme0n1p{..}          ## swap
    lsblk                             ## to check the result
```

## Update mirrorlist

```bash
    pacman -S reflector ## if needed
    reflector --latest --country {TH} --protocol https --sort rate --save /etc/pacman.d/mirrorlist
```

## Adding crucial packages and Preparing to enter Arch system

```bash
    pacstrak -K /mnt base linux linux-firmware base-devel networkmanager vim vi git reflector {intel-ucode/amd-ucode}
    genfstab -U /mnt >> /mnt/etc/fstab
    arch-chroot /mnt
    ## now you are in Arch system not USB drive
```

## Basic Configuration

```bash
    ## Setting Locale
    ln -sf /usr/share/zoneinfo/{Asia/Bangkok} /etc/localtime
    hwclock --systohc
    vim /etc/locale.gen ## uncomment desired locale e.g. all the en_US
    locale-gen
    echo LANG=en_US.UTF-8 > /etc/locale.conf

    ## Adding Users
    echo {root_username} > /etc/hostname
    passwd ## add in your root user password
    useradd -m -G wheel,users {username-1}
    passwd {username-1} ## add password for your 1st user
    visudo ## open vim to uncomment wheel command to allow user to ack as sudo

    ## Enable Network
    systemctl enable NetworkManager
```

# Using Limine Bootloader

- Setting up Bootloader system

```bash
    pacman -S limine efibootmgr ## installing the bootloader

    mkdir -p /boot/EFI/limine
    cp /usr/share/limine/BOOTX64.EFI /boot/EFI/limine/

    efibootmgr --create --disk /dev/nvme0n1 --part {the partition of EFI System} \ ## check the drive name and partition
      --label "Arch Linux Limine Bootloader" \
      --loader '\EFI\limine\BOOTX64.EFI' \
      --unicode
```

- `vim /boot/EFI/limine/limine.conf` and Paste below config

> `blkid or cat /mnt/etc/fstab` to identify drive's partition UUID
> This one, I've patched the issue where laptop is not sleeping/booting correctly with lid close/open action. Check first if needed
> `iommu=pt nvme_core.default_ps_max_latency_us=0`

```
    timeout: 5

    /Arch Linux
     protocol: linux
     path: boot():/vmlinuz-linux
     cmdline: root=UUID={device-UUID} rw quiet iommu=pt nvme_core.default_ps_max_latency_us=0
     module_path: boot():/initramfs-linux.img

    /Arch Linux (Fallback)
     protocol: linux
     path: boot():/vmlinuz-linux
     cmdline: root=UUID={device-UUID} rw iommu=pt nvme_core.default_ps_max_latency_us=0
     module_path: boot():/initramfs-linux-fallback.img
```

## Reboot for setting to reflect

```bash
    exit
    umount -R /mnt
    reboot
```

# Install LY Display Manager

```bash
    pacman -S ly
    systemctl enable ly.service
    systemctl start ly.service
```

# Install Hyprland

```bash
    sudo pacman -S hyprland-git xdg-desktop-portal-hyprland kitty ## kitty can be removed later
    reboot
```

## Install yay and Add crucial packages

```bash
    git clone https://aur.archlinux.org/yay-bin.git
    cd yay-bin
    makepkg -si
    cd
    rm -rf yay-bin
    cd .config
    ./install-packages.sh
```

## Screenshots, OCR, and wallpaper

| Shortcut | Action |
| --- | --- |
| Alt+Shift+F | Select a region and open it in Satty |
| Alt+Shift+G | Open a capture of the focused window in Satty |
| Alt+Shift+H | Open a full-screen capture in Satty |
| Alt+Shift+K | Select a region and copy recognized English or Thai text |

The Hyprland config uses Alt as its Command modifier. OCR runs locally and
leaves the clipboard unchanged if the selection is canceled or no text is found.
The package installer includes Tesseract, English and Thai language data, and
the Wayland clipboard tool. To install just the OCR dependencies, run:

```sh
yay -S --needed tesseract tesseract-data-eng tesseract-data-tha wl-clipboard
```

Hyprpaper uses `~/Pictures/wallpaper.jpg` in light mode and
`~/Pictures/wallpaper-dim.jpg` in dark mode. When only one file exists, it is
used for both modes. The wallpaper follows Darkman when it is running and
GSettings otherwise. From a terminal inside Hyprland, apply the current theme's
image or check the active images with these commands.

```sh
"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/wallpaper.sh" apply
"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/script/wallpaper.sh" status
```

# Make Fish default shell

```bash
    sudo tee -a /etc/shells
    chsh -s /usr/sbin/fish
```

# Howdy Face Authentication (Windows Hello equivalent)
>
> Hardware: requires IR camera (`/dev/video2` — verify with `v4l2-ctl --list-devices`)

## Install & Setup

```bash
# Packages are in install-packages.sh (howdy-next, linux-enable-ir-emitter-bin)
# After install, add user to video group
sudo usermod -aG video $(whoami)
# Log out and back in

# Download models and enroll face
sudo howdy download-models
sudo howdy add
```

## PAM Configuration

Add `auth sufficient pam_howdy.so` to PAM files. Line placement matters — it must come **before** the `include` or `pam_unix` lines.

### system-wide

```bash
# /etc/pam.d/system-auth — insert after pam_faillock.so preauth
sudo sed -i '/^auth.*pam_faillock.so preauth$/a auth       sufficient                  pam_howdy.so' /etc/pam.d/system-auth
```

## Howdy Config

Edit `/etc/howdy/config.ini`:

```ini
[video]
device_path = /dev/video2       # IR camera path

[face]
sface_threshold = 0.55          # Lower = more permissive (default 0.6942)
```

## Bitwarden desktop unlock with Howdy

Bitwarden uses polkit for **Unlock with system authentication**. The Arch
vendor service at `/usr/lib/pam.d/polkit-1` includes `system-auth`, so it
can use your existing Howdy enrollment when that stack loads
`pam_howdy.so`. If `/etc/pam.d/polkit-1` exists, check its `auth` entries
because it takes precedence over the vendor file.

The Hyprland config already starts `hyprpolkitagent`. From your Hyprland
session on Arch, check the agent and the unlock action.

```sh
pgrep -a -u "$(id -u)" -x hyprpolkitagent
pkaction --action-id com.bitwarden.Bitwarden.unlock --verbose
```

If your session has no running polkit agent, start it with
`systemctl --user start hyprpolkitagent.service`. If Bitwarden still
doesn't show **Unlock with system authentication**, check that the session
can reach Secret Service with
`gdbus introspect --session --dest org.freedesktop.secrets --object-path /org/freedesktop/secrets`.
This setup includes GNOME Keyring as the Secret Service provider.

If polkit reports the unlock action as unknown, run this from the repository
root on Arch. This is the only system file this Bitwarden setup installs.
The condition preserves any existing policy at the destination.

```sh
if sudo test ! -e /usr/share/polkit-1/actions/com.bitwarden.Bitwarden.policy &&
   sudo test ! -L /usr/share/polkit-1/actions/com.bitwarden.Bitwarden.policy; then
  sudo install -o root -g root -m 0644 \
    system/polkit-1/actions/com.bitwarden.Bitwarden.policy \
    /usr/share/polkit-1/actions/com.bitwarden.Bitwarden.policy
fi
pkaction --action-id com.bitwarden.Bitwarden.unlock --verbose
```

The policy comes from Bitwarden desktop 2026.11.2. Confirm the reported
active-session default is `auth_self`. Open Bitwarden, unlock once with
your master password or PIN, then enable **File → Settings → Security →
Unlock with system authentication**. Lock the vault and use that unlock
option to test your existing Howdy enrollment.
[Bitwarden biometric unlock](https://bitwarden.com/help/biometrics/)

## Systemctl Enable List

``` bash
sudo usermod -aG docker $USER
systemctl --user enable bluetooth.service
systemctl --user enable NetworkManager
systemctl --user enable power-profiles-daemon
sudo systemctl enable linux-enable-ir-emitter
sudo systemctl enable docker
```

# Vimium Keymap

```
unmap J
unmap K
map J nextTab
map K previousTab
unmap <c-e>
unmap <c-y>
unmap d
unmap u
map <c-d> scrollPageDown
map <c-u> scrollPageUp
unmap x
map d removeTab
unmap gt
unmap gT
unmap b
unmap B
```

# Reference

- [Rufus Drive ISO burner](https://rufus.ie)
- [Dualbooting Windows/Arch](https://youtu.be/9DO0MI2VtsE?si=_PuN-55sfGSMMFSu)
- [Manually installing Arch without `archinstall`](https://youtu.be/TS1ghG3c3xI?si=EmsyB7bO_77lltoz)
- [Installing Limine Bootloader}](https://gist.github.com/yovko/512326b904d120f3280c163abfbcb787)
- [Howdy (Arch Wiki)](https://wiki.archlinux.org/title/Howdy)
