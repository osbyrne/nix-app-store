{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.nix-app-store;

  manifestApps =
    if cfg.manifestFile != null && builtins.pathExists cfg.manifestFile then
      let
        parsed = builtins.fromJSON (builtins.readFile cfg.manifestFile);
        entries = parsed.apps or [ ];
        nixpkgsEntries = builtins.filter (
          a: (a.kind or "nixpkgs") == "nixpkgs" && (a.attr or null) != null
        ) entries;
        resolveAttr =
          attr:
          let
            parts = lib.splitString "." attr;
          in
          lib.attrByPath parts null pkgs;
      in
      builtins.filter (p: p != null) (map (a: resolveAttr a.attr) nixpkgsEntries)
    else
      [ ];
in
{
  options.services.nix-app-store = {
    enable = lib.mkEnableOption "Nix App Store GUI, nix-app-store:// handler, and background update checker";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default-bin;
      description = "The nix-app-store package to install (defaults to prebuilt default-bin).";
    };

    flakePath = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Absolute path to the nix-darwin flake directory managed by Nix App Store (defaults to ~/.config/nix-app-store).";
    };

    hostName = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName;
      description = "The darwinConfigurations host name to check and switch.";
    };

    manifestFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Optional path to a Nix App Store apps.json manifest whose nixpkgs apps are automatically added to environment.systemPackages.";
    };

    intervalSeconds = lib.mkOption {
      type = lib.types.int;
      default = 86400;
      description = "Interval in seconds between background update checks (default: 86400 = daily).";
    };

    enableTouchIdSudo = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable Touch ID authentication for sudo via PAM.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ] ++ manifestApps;

    security.pam.services.sudo_local.touchIdAuth = lib.mkIf cfg.enableTouchIdSudo (lib.mkDefault true);

    launchd.user.agents.nix-app-store-check = {
      serviceConfig = {
        Label = "dev.osbyrne.nix-app-store.check";
        ProgramArguments = [
          "${cfg.package}/Applications/Nix App Store.app/Contents/MacOS/NixAppStore"
          "--check"
        ];
        StartInterval = cfg.intervalSeconds;
        RunAtLoad = false;
        StandardOutPath = "/tmp/nix-app-store-check.out.log";
        StandardErrorPath = "/tmp/nix-app-store-check.err.log";
        EnvironmentVariables = {
          NIX_APP_STORE_HOST = cfg.hostName;
          PATH = "/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:/usr/bin:/bin";
        }
        // lib.optionalAttrs (cfg.flakePath != null) {
          NIX_APP_STORE_FLAKE_PATH = cfg.flakePath;
        };
      };
    };
  };
}
