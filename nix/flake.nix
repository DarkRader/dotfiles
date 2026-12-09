{
  description = "DarkRader cross-platform Nix flake (macOS & Linux)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin.url = "github:nix-darwin/nix-darwin/master";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    darwin-custom-icons.url = "github:ryanccn/nix-darwin-custom-icons";
    mac-app-util.url = "github:hraban/mac-app-util";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-flatpak.url = "github:gmodena/nix-flatpak";
    brevlada = {
      url = "github:ExposedCat/brevlada";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, nix-darwin, nix-homebrew, darwin-custom-icons, mac-app-util, home-manager, nix-flatpak, brevlada, ... }:
  let
    commonDarwinModules = { user, home ? "/Users/${user}" }: [
      ./mac/shared.nix
      mac-app-util.darwinModules.default
      nix-homebrew.darwinModules.nix-homebrew
      darwin-custom-icons.darwinModules.default
      {
        system.configurationRevision = self.rev or self.dirtyRev or null;
        system.primaryUser = user;

        _module.args = {
          inherit user;
          userHome = home;
        };

        nix-homebrew = {
          enable = true;
          enableRosetta = true;
          user = user;
          autoMigrate = true;

          trust.taps = [
            "hashicorp/tap"
            "DarkRader/tap"
          ];
        };
      }
    ];

    mkMacbook = { profile, user, home ? "/Users/${user}" }: nix-darwin.lib.darwinSystem {
      modules = commonDarwinModules { inherit user home; } ++ [ profile ];
    };

    mkLinux = { system ? "x86_64-linux", username ? "darkrader", homeDirectory ? "/home/${username}" }:
      home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };
        extraSpecialArgs = {
          inherit username homeDirectory brevlada;
        };
        modules = [
          nix-flatpak.homeManagerModules.nix-flatpak
          ./linux
        ];
      };
  in
  {
    darwinConfigurations."macbook-personal" =
      mkMacbook {
        profile = ./mac/personal;
        user = "Artyom";
        home = "/Users/Artyom_1";
      };

    darwinConfigurations."macbook-work" =
      mkMacbook {
        profile = ./mac/work;
        user = "artem";
        home = "/Users/artem";
      };

    homeConfigurations."linux" =
      mkLinux {
        system = "x86_64-linux";
        username = "darkrader";
        homeDirectory = "/var/home/darkrader";
      };

    darwinPackages =
      self.darwinConfigurations."macbook-personal".pkgs;
  };
}
