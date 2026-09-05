# Copyright (c) 2023 Alexander Nabokikh
{
  inputs = {
    # Nixpkgs
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # Home manager
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # NixOS profiles to optimize settings for different hardware
    hardware = {
      url = "github:nixos/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      home-manager,
      nixpkgs,
      ...
    }@inputs:
    let
      inherit (self) outputs;

      # Define user configurations
      users = {
        cam = {
          name = "cam";
          fullName = "Cam Schriever";
          email = "";
          avatar = ./files/avatar/icon.png; # 512x512
        };
      };

      # Function for NixOS system configuration
      mkNixosConfiguration =
        hostname: username:
        nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit inputs outputs hostname;
            userConfig = users.${username};
          };
          modules = [ ./hosts/${hostname}/configuration.nix ];
        };

      # Function for Home Manager configuration
      mkHomeConfiguration =
        system: username: hostname:
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs { inherit system; };
          extraSpecialArgs = {
            inherit inputs outputs;
            userConfig = users.${username};
          };
          modules = [
            ./home/${username}/${hostname}.nix
          ];
        };
    in
    {
      #System Config
      nixosConfigurations = {
        grotle = mkNixosConfiguration "grotle" "cam";
        lampent = mkNixosConfiguration "lampent" "cam";
      };
      #Home Manager Config
      homeConfigurations = {
        "cam@grotle" = mkHomeConfiguration "x86_64-linux" "cam" "grotle";
        "cam@lampent" = mkHomeConfiguration "x86_64-linux" "cam" "lampent";
      };
    };
}
