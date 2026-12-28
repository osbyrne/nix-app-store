{
  description = "Nix App Store - the native App Store for Determinate Nix, nix-darwin, and Linux";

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
      darwinSystems = [ "aarch64-darwin" ];
      linuxSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      allSystems = darwinSystems ++ linuxSystems;
      forAllSystems = f: nixpkgs.lib.genAttrs allSystems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = nixpkgs.lib.genAttrs allSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          blood = pkgs.callPackage ./nix/blood.nix { };
        in
        if pkgs.stdenv.hostPlatform.isDarwin then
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
        else
          rec {
            inherit blood;
            nix-app-store = pkgs.callPackage ./linux {
              inherit blood;
            };
            default = nix-app-store;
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

      devShells = nixpkgs.lib.genAttrs allSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          preCommit = self.checks.${system}.pre-commit-check;
          platformPackages =
            if pkgs.stdenv.hostPlatform.isDarwin then
              [ ]
            else
              [
                (pkgs.python3.withPackages (ps: [ ps.pygobject3 ]))
                pkgs.gtk4
                pkgs.libadwaita
                pkgs.gobject-introspection
                pkgs.clang
              ];
          mkDevShell = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.mkShellNoCC else pkgs.mkShell;
        in
        {
          default = mkDevShell {
            packages = [
              self.packages.${system}.blood
              pkgs.nixfmt
            ]
            ++ platformPackages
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
