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
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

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
        let
          userConfig = users.${username};
        in
        nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit
              inputs
              outputs
              hostname
              userConfig
              ;
          };

          modules = [
            ./hosts/${hostname}/configuration.nix
            home-manager.nixosModules.home-manager

            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;

                extraSpecialArgs = {
                  inherit inputs outputs userConfig;
                };

                # users.${username} = import ./home/${username}/${hostname}.nix;
                users.${username} = ./home/${username}/${hostname}.nix;
              };
              nixpkgs.config.allowUnfree = true;
            }
          ];
        };
    in
    {
      nixosConfigurations = {
        grotle = mkNixosConfiguration "grotle" "cam";
        lampent = mkNixosConfiguration "lampent" "cam";
      };

      # Formatter for `nix fmt`
      formatter.${system} = pkgs.nixfmt-tree;
    };
}
