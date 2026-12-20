{
  description = "Rex's NixOS Configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.11";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative Flatpak apps. Pinned to the reviewed v0.8.0 commit; review the diff before moving it.
    nix-flatpak.url = "github:gmodena/nix-flatpak/7c7c1739cf476c2f85642f441f967cd91f479d2c";

    zen-browser = {
      url = "github:0xr3x/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    sidra = {
      url = "github:0xr3x/sidra";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # dbt Fusion (Rust CLI + LSP) — not in nixpkgs; personal fork of
    # rfaulhaber/dbt-fusion-nix, kept up to date via its own upstream nightly
    # hash-update action. Applied as an overlay (not referenced directly) so
    # its unfree-licensed package picks up our own allowUnfree config below.
    dbt-fusion = {
      url = "github:0xr3x/dbt-fusion-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, nixpkgs-stable, home-manager, zen-browser, sidra, dbt-fusion, ... }@inputs:
  let
    pkgs-stable = import nixpkgs-stable {
      system = "x86_64-linux";
      config.allowUnfree = true;
      config.permittedInsecurePackages = [
        "python3.13-ecdsa-0.19.1"
        "python3.12-ecdsa-0.19.1"
      ];
    };
  in {
    nixosConfigurations.thinkpad = nixpkgs.lib.nixosSystem {
      specialArgs = { inherit inputs pkgs-stable; };

      modules = [
        ./configuration.nix
        inputs.nix-flatpak.nixosModules.nix-flatpak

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
          nixpkgs.overlays = [ dbt-fusion.overlays.default ];
        }
      ];
    };
  };
}
