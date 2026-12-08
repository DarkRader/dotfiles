{ ... }:
{
  # Declarative user-level Flatpak management via nix-flatpak (Linux equivalent of nix-homebrew).
  services.flatpak = {
    enable = true;

    # Keep manually installed Flatpaks unless switched to true for strict declarative cleanup
    uninstallUnmanaged = false;

    packages = [
      "com.discordapp.Discord"
      "org.telegram.desktop"
      "md.obsidian.Obsidian"
      "com.ticktick.TickTick"
      "com.spotify.Client"
      "dev.zed.Zed"
    ];
  };
}
