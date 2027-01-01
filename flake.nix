{
  description = "Rex's NixOS Configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.11";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative Flatpak apps. Pinned to reviewed upstream main (v0.8.0 + PRs #220, #223); review the diff before moving it.
    nix-flatpak.url = "github:gmodena/nix-flatpak/02656785ab214fa1c9655f1beaaf0269eeeec2ca";

    # Declarative age-encrypted secrets (decrypted at boot into root-only /run/agenix)
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, nixpkgs-stable, home-manager, agenix, ... }@inputs:
  let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};
    pkgs-stable = import nixpkgs-stable {
      inherit system;
      config.allowUnfree = true;
    };
  in {
    formatter.${system} = pkgs.nixfmt;

    devShells.${system}.default = pkgs.mkShell {
      packages = with pkgs; [
        statix
        deadnix
        shellcheck
        gitleaks
        zizmor
        age
        nixfmt
      ];
    };

    nixosConfigurations.workstation = nixpkgs.lib.nixosSystem {
      specialArgs = { inherit inputs pkgs-stable; };

      modules = [
        ./configuration.nix
        agenix.nixosModules.default

        # Home Manager
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.extraSpecialArgs = { inherit inputs pkgs-stable; };
          home-manager.users.rex = import ./home.nix;
        }

        # Global config
        {
          nixpkgs.config.allowUnfree = true;
        }
      ];
    };
  };
}
