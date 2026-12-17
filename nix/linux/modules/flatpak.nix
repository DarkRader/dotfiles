{ ... }:
{
  # Declarative user-level Flatpak management via nix-flatpak (Linux equivalent of nix-homebrew).
  services.flatpak = {
    enable = true;

    # Automatically uninstall user Flatpaks removed from `packages` below
    uninstallUnmanaged = true;

    packages = [
      "com.discordapp.Discord"
      "org.telegram.desktop"
      "md.obsidian.Obsidian"
      "com.ticktick.TickTick"
      "dev.zed.Zed"
      "org.videolan.VLC"
      "com.stremio.Stremio"
      "com.prusa3d.PrusaSlicer"
    ];
  };
}
