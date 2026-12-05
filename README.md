# Ubuntu Pure GNOME: upstream GNOME on Ubuntu, without Snap

[![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04%20LTS%20%7C%2026.04%20LTS-E95420?logo=ubuntu&logoColor=white)](https://ubuntu.com/)
[![GNOME](https://img.shields.io/badge/Desktop-Pure%20Vanilla%20GNOME-4a86cf?logo=gnome&logoColor=white)](https://www.gnome.org/)
[![Input Method](https://img.shields.io/badge/Vietnamese%20IME-SKey%20(fcitx5--skey)-brightgreen)](https://github.com/collyn/skey)
[![Package Format](https://img.shields.io/badge/Package-Debian%20Metapackage-A81D33?logo=debian&logoColor=white)](debian/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](debian/copyright)

Ubuntu Pure GNOME ships `ubuntu-pure-gnome-tinhmenhdo`, a Debian metapackage that turns a stock Ubuntu desktop into upstream GNOME. It removes Snap, Ubuntu Dock and the Yaru themes, uses Adwaita and Flatpak from Flathub instead, sets Zsh as the login shell, and sets up Vietnamese typing with SKey.

## What it changes

- **Desktop.** Installs `vanilla-gnome-desktop` and the Adwaita theme. `ubuntu-dock` and the `yaru-theme-*` packages conflict with this package, so APT removes them and an APT pin keeps them from coming back. The result looks like GNOME on Fedora Workstation or Arch.
- **Apps.** `snapd` and its desktop integration packages are removed. GNOME Software with the Flatpak plugin handles apps, and the Flathub remote is added system wide.
- **Vietnamese input.** Fcitx5 starts at login with [SKey](https://github.com/collyn/skey) (`fcitx5-skey`), the input engine written by [Nguyễn Tiến Huy (collyn)](https://github.com/collyn). SKey supports Telex and VNI on Wayland and X11, and avoids the dropped letters and stray underlines that other engines often cause in Chrome and Electron apps such as VS Code, Discord and Slack. The package runs `skey-setup -y` for every desktop user during installation.
- **Shell.** Zsh becomes the login shell for existing and new users, with Oh My Zsh, the Git and history-substring-search plugins, `zsh-autosuggestions`, `zsh-syntax-highlighting`, and a history shared between terminals.
- **Remote access.** [PhoLink](https://github.com/VoidThrum/pholink) lets you control the computer from a browser on the same LAN or VPN, with no account or server. No device can take control until you pair it from the PhoLink window and approve it on the computer. Tailscale and RustDesk are also installed.
- **Extra software.** Google Chrome Stable, 7-Zip, unzip, File Roller, the Noto fonts and the GNOME Extensions app.

The package uses only declarative `Conflicts` and `Breaks`. It adds no PPAs, does not call APT from its scripts, and does not delete user data.

## Installation

### From the APT repository (recommended)

The installer supports Ubuntu 24.04 LTS (Noble) and Ubuntu 26.04 LTS (Resolute) on amd64 and arm64:

```bash
curl --fail --silent --show-error --location \
  https://voidthrum.github.io/ubuntu-pure-gnome/install-tinhmenhdo.sh \
  -o /tmp/install-tinhmenhdo.sh
chmod 700 /tmp/install-tinhmenhdo.sh
sudo /tmp/install-tinhmenhdo.sh
```

The script checks the fingerprint of the repository's GPG key, adds a signed APT source, and installs `ubuntu-pure-gnome-tinhmenhdo` together with SKey, Chrome, Tailscale, RustDesk and PhoLink.

SKey, Google Chrome and PhoLink are published for amd64 only. On arm64 APT skips them, and Tailscale and RustDesk are still installed.

### From a local `.deb`

Download the `.deb` files from the [GitHub Releases](../../releases) page and install them:

```bash
sudo apt install ./ubuntu-pure-gnome-tinhmenhdo_*.deb
```

To install SKey, Tailscale, RustDesk and PhoLink at the same time, put their `.deb` files in the same folder and run `sudo apt install ./*.deb`.

## After installation

1. Log out or reboot, then choose the **GNOME** session (not Ubuntu) on the login screen.
2. SKey and Fcitx5 start at login. `Ctrl+Space` switches typing on and off, and `skey-setup -y` reconfigures SKey at any time.
3. Sign in to Tailscale with `sudo tailscale up`. The `rustdesk.service` unit is already enabled; open RustDesk to see your ID and password or to set a self-hosted relay.
4. To control this computer from another device, open PhoLink from the menu and click "Let another device control this computer". The PhoLink icon sits in the tray from login, and the [PhoLink README](https://github.com/VoidThrum/pholink#usage) covers pairing and passkeys.
5. Open a new terminal tab, or run `exec zsh`, to load the Oh My Zsh theme and plugins.

## Updates

```bash
sudo apt update
sudo apt install --only-upgrade ubuntu-pure-gnome-tinhmenhdo
```

A full `sudo apt update && sudo apt upgrade -y` also picks up new releases.

### Moving from the old name

Before 1.0.16 this project was called TinhMenhDo Ubuntu: the repository was `tinhmenhdo-ubuntu`, the package was `tinhmenhdo-ubuntu`, and the APT repository lived at `voidthrum.github.io/tinhmenhdo-ubuntu`. GitHub does not redirect that address, so machines installed before the rename get a 404 from `apt update`. Point them at the new address once, then upgrade:

```bash
sudo sed -i 's|voidthrum.github.io/[a-z-]*|voidthrum.github.io/ubuntu-pure-gnome|' \
  /etc/apt/sources.list.d/tinhmenhdo-ubuntu.sources
sudo apt update && sudo apt full-upgrade
```

Running the installer again does the same thing. The upgrade replaces `tinhmenhdo-ubuntu` with `ubuntu-pure-gnome-tinhmenhdo` and keeps your recorded login shells, so removal still restores them. The old name stays behind as an empty transitional package; `sudo apt remove tinhmenhdo-ubuntu` removes it without touching anything else.

## Repair

If Zsh does not load the Oh My Zsh theme or plugins, or a shell dotfile is broken, reinstall the package:

```bash
sudo apt update && sudo apt --reinstall install ubuntu-pure-gnome-tinhmenhdo -y
```

Reinstalling restores the Zsh configuration in `/usr/share/tinhmenhdo-ubuntu/`, replaces a broken source block in `~/.zshrc`, clones `~/.oh-my-zsh` if it is missing, and runs `skey-setup -y` again for every desktop user. A `~/.zshrc` that is a symlink (from stow or chezmoi, for example) is never modified. Open a new terminal or run `exec zsh` afterwards.

## Uninstallation

```bash
sudo apt remove ubuntu-pure-gnome-tinhmenhdo
```

From version 1.0.15, removal puts every account the package moved to Zsh back on its previous login shell, and restores the default shell for new users. Installs made before 1.0.15 recorded no previous shell, so those accounts go back to Bash. Accounts that used Zsh before the package was installed keep it.

Check your login shell before you remove dependencies:

```bash
getent passwd "$USER" | cut -d: -f7   # must not be /usr/bin/zsh if you remove zsh
sudo apt autoremove --purge
```

To keep Zsh after removal, run `sudo apt-mark manual zsh` first.

Removal does not bring back Snap, Ubuntu Dock or the Yaru themes. The `# >>> tinhmenhdo-ubuntu zsh configuration >>>` block stays in an existing `~/.zshrc`; it does nothing once the package files are gone.

## Credits

- **Nhà tài trợ & Bảo trợ hạ tầng (Sponsor)**:
  Trân trọng cảm ơn hệ thống **[TinhMenhDo.com](https://tinhmenhdo.com)** – Nền tảng tra cứu và [lập lá số Tử Vi](https://tinhmenhdo.com/tu-vi/la-so-tu-vi-viet-nam), [Tứ Trụ (Bát Tự)](https://tinhmenhdo.com/tu-vi-tu-tru/bazi-full-tu-tru-bat-tu-chinh-xac), gieo quẻ [Kinh Dịch](https://tinhmenhdo.com/gieo-que-kinh-dich), [xem ngày giờ tốt xấu](https://tinhmenhdo.com/xem-ngay-gio-tot-xau) và tính toán [tiết khí chính xác](https://tinhmenhdo.com/tiet-khi-chinh-xac) hàng đầu Việt Nam – đã đồng hành tài trợ và cung cấp hạ tầng phần cứng thử nghiệm thực tế cho dự án.
- [Nguyễn Tiến Huy](https://github.com/collyn) writes and maintains [SKey](https://github.com/collyn/skey) (`fcitx5-skey`), the Vietnamese input engine this profile ships.
- Thanks to the contributors behind GNOME, Flatpak, Fcitx5, Oh My Zsh, Tailscale and RustDesk. PhoLink is built on the streaming code of [Lunaris](https://github.com/collyn/lunaris), also by Nguyễn Tiến Huy.

## License

The configuration and packaging scripts are released under the [MIT License](debian/copyright). Google Chrome, Tailscale, RustDesk, PhoLink (GPL-3.0-or-later) and other third-party packages keep their vendors' licenses.
