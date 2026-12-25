{
  description = "Nix App Store - the native macOS App Store for Determinate Nix and nix-darwin";

  inputs = {
    updater = {
      url = "github:osbyrne/mac-app-updater";
      flake = false;
    };
    blood-src = {
      url = "github:anomalyco/blood/v0.0.22";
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
      blood-src,
      nixpkgs,
      git-hooks,
    }:
    let
      darwinSystems = [ "aarch64-darwin" ];
      forAllDarwinSystems =
        f: nixpkgs.lib.genAttrs darwinSystems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = nixpkgs.lib.genAttrs darwinSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        rec {
          blood = pkgs.callPackage ./nix/blood.nix { };
          nix-app-store = pkgs.callPackage ./blood {
            inherit
              blood
              blood-src
              updater
              ;
          };
          default = nix-app-store;
        }
      );

      checks = forAllDarwinSystems (pkgs: {
        pre-commit-check = git-hooks.lib.${pkgs.stdenv.hostPlatform.system}.run {
          src = ./.;
          hooks = {
            nixfmt.enable = true;
            check-merge-conflicts.enable = true;
          };
        };
      });

      devShells = nixpkgs.lib.genAttrs darwinSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          preCommit = self.checks.${system}.pre-commit-check;
        in
        {
          default = pkgs.mkShell {
            packages = [
              self.packages.${system}.blood
              pkgs.darwin.sigtool
              pkgs.nixfmt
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
