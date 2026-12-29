{
  description = "Nix App Store - the native macOS App Store for Determinate Nix and nix-darwin";

  inputs = {
    updater = {
      url = "github:osbyrne/mac-app-updater";
      flake = false;
    };
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      updater,
      nixpkgs,
      git-hooks,
    }:
    let
      systems = [ "aarch64-darwin" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = nixpkgs.lib.genAttrs systems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          blood = pkgs.callPackage ./nix/blood.nix { };
        in
        rec {
          inherit blood;
          nix-app-store = pkgs.callPackage ./blood {
            inherit
              blood
              updater
              ;
          };
          default-bin = pkgs.callPackage ./nix/prebuilt.nix { };
          default = default-bin;
        }
      );

      checks = forAllSystems (pkgs: {
        pre-commit-check = git-hooks.lib.${pkgs.stdenv.hostPlatform.system}.run {
          src = ./.;
          hooks = {
            nixfmt.enable = true;
            check-merge-conflicts.enable = true;
          };
        };
      });

      devShells = nixpkgs.lib.genAttrs systems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          preCommit = self.checks.${system}.pre-commit-check;
        in
        {
          default = pkgs.mkShell {
            packages = [
              self.packages.${system}.blood
              pkgs.nixfmt
              pkgs.swift
              pkgs.darwin.sigtool
            ]
            ++ preCommit.enabledPackages;
            shellHook = preCommit.shellHook;
          };
        }
      );

      darwinModules = {
        nix-app-store = import ./nix/darwin-module.nix { inherit self; };
        default = self.darwinModules.nix-app-store;
      };
    };
}
