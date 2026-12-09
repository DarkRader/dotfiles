{ pkgs, brevlada, ... }:
let
  brevladaPkg = pkgs.rustPlatform.buildRustPackage {
    pname = "brevlada";
    version = "0.1.0";
    src = brevlada;

    cargoLock = {
      lockFile = "${brevlada}/Cargo.lock";
    };

    nativeBuildInputs = with pkgs; [
      pkg-config
      glib
      wrapGAppsHook4
    ];

    buildInputs = with pkgs; [
      gtk4
      libadwaita
      webkitgtk_6_0
      gtksourceview5
      libspelling
      openssl
      sqlite
      enchant
      hunspell
      hunspellDicts.en_US
    ];

    # Skip GUI/integration tests in the headless Nix build sandbox
    doCheck = false;

    postInstall = ''
      install -Dm644 data/com.chipichapa.Brevlada.desktop \
        "$out/share/applications/com.chipichapa.Brevlada.desktop"
      install -Dm644 data/com.chipichapa.Brevlada.metainfo.xml \
        "$out/share/metainfo/com.chipichapa.Brevlada.metainfo.xml"
      install -Dm644 data/com.chipichapa.Brevlada.service \
        "$out/share/dbus-1/services/com.chipichapa.Brevlada.service"
      substituteInPlace "$out/share/dbus-1/services/com.chipichapa.Brevlada.service" \
        --replace-fail "/app/bin/brevlada" "$out/bin/brevlada"
      install -Dm644 resources/com.chipichapa.Brevlada.svg \
        "$out/share/icons/hicolor/scalable/apps/com.chipichapa.Brevlada.svg"
      install -Dm644 resources/brevlada-mail-read-symbolic.svg \
        "$out/share/icons/hicolor/symbolic/apps/com.chipichapa.Brevlada-symbolic.svg"
    '';

    # Software renderer defaults avoid non-NixOS EGL/DMABUF crashes on Fedora Silverblue;
    # still overridable via env vars if non-nixos-gpu-setup is enabled later.
    preFixup = ''
      gappsWrapperArgs+=(
        --prefix PATH : "${pkgs.lib.makeBinPath [ pkgs.xdg-utils ]}"
        --set-default GSK_RENDERER cairo
        --set-default WEBKIT_DISABLE_DMABUF_RENDERER 1
      )
    '';

    meta = with pkgs.lib; {
      description = "Native GTK4/Libadwaita email client using GNOME Online Accounts";
      homepage = "https://github.com/ExposedCat/brevlada";
      mainProgram = "brevlada";
      platforms = platforms.linux;
    };
  };
in
{
  home.packages = [ brevladaPkg ];
}
