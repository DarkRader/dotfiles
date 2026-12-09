# Cross-Platform Nix Configuration

Declarative system and user environment configuration using Nix Flakes:
- **macOS (`nix/mac/`):** [nix-darwin](https://github.com/nix-darwin/nix-darwin) + [nix-homebrew](https://github.com/zhaofengli/nix-homebrew)
- **Linux (`nix/linux/`):** [Home Manager](https://github.com/nix-community/home-manager) + [nix-flatpak](https://github.com/gmodena/nix-flatpak)
- **Shared (`nix/shared/`):** Cross-platform CLI packages and assets

## Profiles

| Profile | Platform | Target User | Configuration |
| --- | --- | --- | --- |
| `macbook-personal` | `aarch64-darwin` | `Artyom` | [mac/personal/default.nix](mac/personal/default.nix) + [mac/shared.nix](mac/shared.nix) |
| `macbook-work` | `aarch64-darwin` | `artem` | [mac/work/default.nix](mac/work/default.nix) + [mac/shared.nix](mac/shared.nix) |
| `linux` | `x86_64-linux` | `darkrader` | [linux/default.nix](linux/default.nix) |

## Initial Setup

### 1. Install Nix (Determinate Systems Installer)

On macOS (after `xcode-select --install`) and Linux (including `ostree` + SELinux distros like Fedora Silverblue):

```bash
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
```

Restart your terminal or open a new shell session so `nix` is in `PATH`.

### 2. Bootstrap Profile

#### macOS (`nix-darwin`)

```bash
# Personal:
nix run nix-darwin/master#darwin-rebuild -- switch --flake ~/dotfiles/nix#macbook-personal

# Work:
nix run nix-darwin/master#darwin-rebuild -- switch --flake ~/dotfiles/nix#macbook-work
```

#### Linux (`home-manager` + `nix-flatpak`)

> **Host OS layer (non-declarative, Fedora Silverblue):** `zsh`, `alacritty`,
> `helium-bin` (from `imput/helium` COPR), `hyprland`, `uwsm`, and
> `xdg-desktop-portal-hyprland` are layered via `rpm-ostree` (using the
> `sdegler/hyprland` Fedora 45 COPR) rather than Home Manager so login shells,
> GDM sessions, Chromium sandboxing, Mesa/DRM, and portals stay native.
> See the root [README.md](../README.md#linux-home-manager--nix-flatpak-on-fedora-silverblue)
> for the exact commands. The `linux` profile also sets
> `homeDirectory = "/var/home/darkrader"` in `flake.nix` for Fedora Atomic.

```bash
nix run home-manager/master -- switch --flake ~/dotfiles/nix#linux
```

---

## Daily Workflow & Commands

`mise` automatically detects macOS vs. Linux via `.miserc.toml` (`auto_env = true`):

```bash
# macOS
mise nix:personal
mise nix:work

# Linux
mise nix:linux

# Shared
mise nix:check    # Verify flake evaluation
mise nix:update   # Update nix/flake.lock dependencies
mise nix:gc       # Garbage collect old generations and store paths
```

---

## Directory Structure

- `flake.nix`: Cross-platform flake entrypoint (`darwinConfigurations` and `homeConfigurations`).
- `shared/`:
  - `packages.nix`: CLI, shell, editor, and dev packages shared between macOS and Linux.
  - `helium.nix`: Shared Helium browser extensions, preferences, and merge helper.
- `icons/`: Custom macOS `.icns` assets (managed with `macicon`).
- `wallpapers/`: Shared desktop wallpapers.
- `mac/`:
  - `shared.nix`: Shared macOS configuration aggregating `mac/modules/`.
  - `modules/`: macOS-specific modules (`defaults.nix`, `helium.nix`, `homebrew.nix`, `icons.nix`, `login-items.nix`, `packages.nix`, `theme.nix`, `wrappers.nix`).
  - `personal/`: Personal MacBook profile (`dock.nix`, `homebrew.nix`, `icons.nix`, `login-items.nix`, `packages.nix`, `theme.nix`).
  - `work/`: Work MacBook profile (`dock.nix`, `homebrew.nix`, `icons.nix`, `theme.nix`).
- `linux/`:
  - `default.nix`: Linux Home Manager entrypoint.
  - `modules/packages.nix`: Imports `shared/packages.nix` plus Linux clipboard/font packages.
  - `modules/flatpak.nix`: Declarative Flathub GUI apps via `nix-flatpak`.
  - `modules/defaults.nix`: Declarative GNOME settings via `dconf.settings`.
  - `modules/helium.nix`: Declarative Helium browser extensions, Wayland flags, and settings.
