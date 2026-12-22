import Foundation

public struct StoreFlakeParameters: Equatable, Sendable {
    public let hostName: String
    public let username: String
    public let architecture: String // "aarch64-darwin" or "x86_64-darwin"
    public let allowUnfree: Bool
    public let useDeterminateNix: Bool

    public init(
        hostName: String,
        username: String,
        architecture: String,
        allowUnfree: Bool = true,
        useDeterminateNix: Bool = true
    ) {
        self.hostName = hostName
        self.username = username
        self.architecture = architecture
        self.allowUnfree = allowUnfree
        self.useDeterminateNix = useDeterminateNix
    }
}

public enum StoreFlakeGenerator {
    public static let managedHeaderMarker = "# Managed by Nix App Store"

    public static func isManagedStoreFlake(at flakeURL: URL) -> Bool {
        guard let content = try? String(contentsOf: flakeURL, encoding: .utf8) else {
            return false
        }
        return content.contains(managedHeaderMarker)
    }

    public static func generateFlakeNix(
        manifest: StoreManifest,
        params: StoreFlakeParameters
    ) -> String {
        // Deduplicate custom flake inputs by inputName, sorted deterministically
        var customInputsMap: [String: String] = [:]
        for app in manifest.apps where app.kind == .flake {
            if let inputName = app.inputName, let url = app.flakeUrl {
                customInputsMap[inputName] = url
            }
        }
        let sortedInputs = customInputsMap.sorted { $0.key < $1.key }

        var inputLines: [String] = [
            "    nixpkgs.url = \"github:NixOS/nixpkgs/nixpkgs-unstable\";",
            "    nix-darwin.url = \"github:nix-darwin/nix-darwin/master\";",
            "    nix-darwin.inputs.nixpkgs.follows = \"nixpkgs\";"
        ]

        for (inputName, url) in sortedInputs {
            inputLines.append("    \(inputName).url = \"\(escapeNixString(url))\";")
        }

        let nixConfigBlock: String
        if params.useDeterminateNix {
            nixConfigBlock = """
                      # Determinate Nix manages the Nix daemon and /etc/nix/nix.conf on macOS.
                      nix.enable = false;
            """
        } else {
            nixConfigBlock = """
                      nix.settings.experimental-features = [ "nix-command" "flakes" ];
            """
        }

        let escapedHost = escapeNixString(params.hostName)
        let escapedUser = escapeNixString(params.username)
        let escapedArch = escapeNixString(params.architecture)
        let allowUnfreeStr = params.allowUnfree ? "true" : "false"

        return """
        \(managedHeaderMarker) - edit apps.json or manage apps via the Nix App Store app.
        {
          description = "Nix App Store managed macOS configuration";

          inputs = {
        \(inputLines.joined(separator: "\n"))
          };

          outputs =
            inputs@{
              self,
              nixpkgs,
              nix-darwin,
              ...
            }:
            let
              system = "\(escapedArch)";
              manifest =
                if builtins.pathExists ./apps.json then
                  builtins.fromJSON (builtins.readFile ./apps.json)
                else
                  { apps = [ ]; };
              manifestApps = manifest.apps or [ ];
            in
            {
              darwinConfigurations."\(escapedHost)" = nix-darwin.lib.darwinSystem {
                inherit system;
                modules = [
                  (
                    { pkgs, lib, ... }:
                    let
                      resolveNixpkgs =
                        app:
                        let
                          parts = lib.splitString "." (app.attr or "");
                        in
                        if parts == [ "" ] then null else lib.attrByPath parts null pkgs;

                      resolveFlake =
                        app:
                        let
                          inputName = app.inputName or null;
                          outAttr = app.outputAttr or "default";
                          flakeInput = if inputName != null && builtins.hasAttr inputName inputs then inputs.${inputName} else null;
                          sysPkgs =
                            if flakeInput != null && flakeInput ? packages && builtins.hasAttr system flakeInput.packages then
                              flakeInput.packages.${system}
                            else
                              { };
                        in
                        if outAttr == "default" && sysPkgs ? default-bin then
                          builtins.trace "Using prebuilt ${inputName}#default-bin for ${system}" sysPkgs.default-bin
                        else
                          sysPkgs.${outAttr} or (throw "Missing package ${outAttr} for ${system}");

                      resolvedPackages = builtins.filter (p: p != null) (
                        map (
                          app:
                          if (app.kind or "nixpkgs") == "flake" then
                            resolveFlake app
                          else
                            resolveNixpkgs app
                        ) manifestApps
                      );
                    in
                    {
        \(nixConfigBlock)

                      nixpkgs.config.allowUnfree = \(allowUnfreeStr);
                      nixpkgs.hostPlatform = system;

                      system.primaryUser = "\(escapedUser)";
                      system.stateVersion = 6;

                      networking.hostName = "\(escapedHost)";

                      security.pam.services.sudo_local.touchIdAuth = lib.mkDefault true;

                      environment.systemPackages = resolvedPackages;
                    }
                  )
                ];
              };
            };
        }
        """
    }

    public static func escapeNixString(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "${", with: "\\${")
    }

    public static func existingDotfilesModuleSnippet(
        flakePath: String,
        hostName: String
    ) -> String {
        """
        # Add to your existing nix-darwin flake.nix inputs:
        nix-app-store.url = "github:osbyrne/nix-app-store";

        # Add to your darwinSystem modules:
        nix-app-store.darwinModules.default
        ({ ... }: {
          services.nix-app-store = {
            enable = true;
            flakePath = "\(escapeNixString(flakePath))";
            hostName = "\(escapeNixString(hostName))";
            # Optional: let Nix App Store manage apps via apps.json inside your flake:
            manifestFile = ./apps.json;
          };
        })
        """
    }
}
