{
  description = "Nix App Store - the native macOS App Store for Determinate Nix and nix-darwin";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      darwinSystems = [
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      forAllDarwinSystems =
        f: nixpkgs.lib.genAttrs darwinSystems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllDarwinSystems (pkgs: rec {
        nix-app-store = pkgs.callPackage ./nix/package.nix { };
        default = nix-app-store;
      });

      darwinModules = {
        nix-app-store = import ./nix/darwin-module.nix { inherit self; };
        default = self.darwinModules.nix-app-store;
      };
    };
}
