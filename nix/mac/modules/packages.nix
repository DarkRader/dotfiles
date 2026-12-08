{ pkgs, getIcon, ... }:
let
  sharedPackages = import ../../shared/packages.nix pkgs;

  alacrittyWithCustomIcon = pkgs.runCommand "alacritty-${pkgs.alacritty.version}" {
    meta = pkgs.alacritty.meta // {
      mainProgram = "alacritty";
    };
  } ''
    mkdir -p $out
    cp -PR ${pkgs.alacritty}/* $out/
    chmod -R u+w $out/Applications/Alacritty.app
    cp ${getIcon "alacritty"} $out/Applications/Alacritty.app/Contents/Resources/alacritty.icns
  '';
in
{
  # Install terminfo for Alacritty, Kitty, and other modern terminal emulators
  environment.enableAllTerminfo = true;

  environment.systemPackages = sharedPackages ++ [
    alacrittyWithCustomIcon
  ];

  system.activationScripts.postActivation.text = ''
    # Touch Nix Apps trampolines so macOS Dock invalidates its icon cache
    for app in /Applications/Nix\ Apps/*.app; do
      if [ -e "$app" ]; then
        touch "$app"
      fi
    done
  '';
}
