import Foundation
import XCTest
@testable import NixAppStoreCore

final class NixAppStoreCoreTests: XCTestCase {
    // MARK: - URLSchemeHandler Tests

    func testParseNixpkgsQueryURL() throws {
        let url = try XCTUnwrap(URL(string: "nix-app-store://install?pkg=raycast&name=Raycast"))
        let link = try URLSchemeHandler.parse(url)
        guard case .install(let req) = link else {
            return XCTFail("Expected .install deep link")
        }
        XCTAssertEqual(req.kind, .nixpkgs)
        XCTAssertEqual(req.nixpkgsAttr, "raycast")
        XCTAssertEqual(req.displayName, "Raycast")
        XCTAssertFalse(req.isThirdPartyFlake)
    }

    func testParseNixpkgsShorthandPathURL() throws {
        let url = try XCTUnwrap(URL(string: "nix-app-store://install/zed-editor"))
        let link = try URLSchemeHandler.parse(url)
        guard case .install(let req) = link else {
            return XCTFail("Expected .install deep link")
        }
        XCTAssertEqual(req.kind, .nixpkgs)
        XCTAssertEqual(req.nixpkgsAttr, "zed-editor")
        XCTAssertEqual(req.displayName, "Zed Editor")
    }

    func testParseFlakeURLWithFragment() throws {
        let url = try XCTUnwrap(URL(string: "nix-app-store://install?flake=github:osbyrne/my-app#desktop&name=My%20App"))
        let link = try URLSchemeHandler.parse(url)
        guard case .install(let req) = link else {
            return XCTFail("Expected .install deep link")
        }
        XCTAssertEqual(req.kind, .flake)
        XCTAssertEqual(req.flakeUrl, "github:osbyrne/my-app")
        XCTAssertEqual(req.outputAttr, "desktop")
        XCTAssertEqual(req.displayName, "My App")
        XCTAssertTrue(req.isThirdPartyFlake)
    }

    func testParseFlakeURLWithPercentEncodedFragment() throws {
        let url = try XCTUnwrap(URL(string: "nix-app-store://install?flake=github:osbyrne/my-app%23desktop&name=My%20App"))
        let link = try URLSchemeHandler.parse(url)
        guard case .install(let req) = link else {
            return XCTFail("Expected .install deep link")
        }
        XCTAssertEqual(req.kind, .flake)
        XCTAssertEqual(req.flakeUrl, "github:osbyrne/my-app")
        XCTAssertEqual(req.outputAttr, "desktop")
        XCTAssertEqual(req.displayName, "My App")
    }

    func testParseFlakeURLWithPkgQueryParam() throws {
        let url = try XCTUnwrap(URL(string: "nix-app-store://install?flake=github:acme/widget&pkg=widget-mac"))
        let link = try URLSchemeHandler.parse(url)
        guard case .install(let req) = link else {
            return XCTFail("Expected .install deep link")
        }
        XCTAssertEqual(req.kind, .flake)
        XCTAssertEqual(req.flakeUrl, "github:acme/widget")
        XCTAssertEqual(req.outputAttr, "widget-mac")
        XCTAssertEqual(req.displayName, "Widget Mac")
    }

    func testParseNavigationDeepLinks() throws {
        XCTAssertEqual(try URLSchemeHandler.parse(URL(string: "nix-app-store://updates")!), .openUpdates)
        XCTAssertEqual(try URLSchemeHandler.parse(URL(string: "nix-app-store://installed")!), .openInstalled)
        XCTAssertEqual(try URLSchemeHandler.parse(URL(string: "nix-app-store://setup")!), .openSetup)
        XCTAssertEqual(try URLSchemeHandler.parse(URL(string: "nix-app-store://search?q=ghostty")!), .search("ghostty"))
    }

    func testRejectsUnsafeURLsAndInjection() {
        let badURLs = [
            "https://example.com/install?pkg=raycast",
            "nix-app-store://install?pkg=raycast;rm+-rf+/",
            "nix-app-store://install?pkg=../etc/passwd",
            "nix-app-store://install?flake=path:/etc/shadow",
            "nix-app-store://install?flake=github:owner/repo$(whoami)",
            "nix-app-store://install?flake=github:onlyonepart",
            "nix-app-store://unknown"
        ]
        for raw in badURLs {
            if let url = URL(string: raw) {
                XCTAssertThrowsError(try URLSchemeHandler.parse(url), "Expected rejection for: \(raw)")
            }
        }
    }

    // MARK: - Manifest & Flake Generator Tests

    func testManagedAppsPreserveSeparateSystemFlake() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let config = AppConfig(flakePath: dir.path, hostName: "water")
        try EnvironmentManager().initializeStoreFlake(config: config, useDeterminateNix: true) { _ in }
        defer { try? fm.removeItem(at: dir) }
        let updater = SystemUpdater(config: config)
        let system = dir.appendingPathComponent("system.nix")
        XCTAssertFalse(updater.usesUserApplications(systemFlake: system))
        try fm.createSymbolicLink(at: system, withDestinationURL: config.flakeFileURL)
        XCTAssertFalse(updater.usesUserApplications(systemFlake: system))
        try fm.removeItem(at: system)
        try Data("{}".utf8).write(to: system)
        XCTAssertTrue(updater.usesUserApplications(systemFlake: system))
        try Data("{}".utf8).write(to: config.flakeFileURL)
        XCTAssertFalse(updater.usesUserApplications(systemFlake: system))
    }

    func testRollbackRemovesNewLock() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let manager = StoreManifestManager(flakeDirectoryURL: dir)
        let snapshot = try manager.takeSnapshot()
        let lock = dir.appendingPathComponent("flake.lock")
        try Data("new".utf8).write(to: lock)
        manager.restoreSnapshot(snapshot)
        XCTAssertFalse(fm.fileExists(atPath: lock.path))
    }

    func testManifestAddRemoveAndRollback() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("nix-app-store-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let manager = StoreManifestManager(flakeDirectoryURL: tempDir)
        let req1 = InstallRequest(displayName: "Raycast", kind: .nixpkgs, nixpkgsAttr: "raycast")
        let (m1, e1) = try manager.addApp(from: req1)
        XCTAssertEqual(m1.apps.count, 1)
        XCTAssertEqual(e1.id, "nixpkgs:raycast")

        // Adding duplicate should fail
        XCTAssertThrowsError(try manager.addApp(from: req1))

        let lock = tempDir.appendingPathComponent("flake.lock")
        try Data("original".utf8).write(to: lock)
        let snapshot = try manager.takeSnapshot()
        try Data("changed".utf8).write(to: lock)

        let req2 = InstallRequest(
            displayName: "My Tool",
            kind: .flake,
            flakeUrl: "github:osbyrne/my-tool",
            outputAttr: "default"
        )
        let (m2, e2) = try manager.addApp(from: req2)
        XCTAssertEqual(m2.apps.count, 2)
        XCTAssertEqual(e2.inputName, "app_osbyrne_my_tool")

        // Rollback restores snapshot
        manager.restoreSnapshot(snapshot)
        XCTAssertEqual(try Data(contentsOf: lock), Data("original".utf8))
        let restored = manager.loadManifest()
        XCTAssertEqual(restored.apps.count, 1)
        XCTAssertEqual(restored.apps.first?.id, "nixpkgs:raycast")

        // Remove works cleanly
        let (m3, removed) = try manager.removeApp(id: "nixpkgs:raycast")
        XCTAssertEqual(removed.name, "Raycast")
        XCTAssertTrue(m3.apps.isEmpty)
    }

    func testFlakeGeneratorProducesDeterminateCompatibleNix() {
        let manifest = StoreManifest(apps: [
            StoreAppEntry(id: "nixpkgs:raycast", name: "Raycast", kind: .nixpkgs, attr: "raycast"),
            StoreAppEntry(
                id: "flake:github:osbyrne/cool-app#default",
                name: "Cool App",
                kind: .flake,
                flakeUrl: "github:osbyrne/cool-app",
                outputAttr: "default",
                inputName: "app_osbyrne_cool_app"
            )
        ])

        let params = StoreFlakeParameters(
            hostName: "macbook",
            username: "alice",
            architecture: "aarch64-darwin",
            allowUnfree: true,
            useDeterminateNix: true
        )

        let flake = StoreFlakeGenerator.generateFlakeNix(manifest: manifest, params: params)
        XCTAssertTrue(flake.contains(StoreFlakeGenerator.managedHeaderMarker))
        XCTAssertTrue(flake.contains("nix.enable = false;"))
        XCTAssertTrue(flake.contains("nixpkgs.config.allowUnfree = true;"))
        XCTAssertTrue(flake.contains("app_osbyrne_cool_app.url = \"github:osbyrne/cool-app\";"))
        XCTAssertTrue(flake.contains("darwinConfigurations.\"macbook\""))
        XCTAssertTrue(flake.contains("system.primaryUser = \"alice\";"))

        // Validate generated Nix syntax with nix-instantiate --parse when available
        let nixInstantiate = "/nix/var/nix/profiles/default/bin/nix-instantiate"
        if FileManager.default.isExecutableFile(atPath: nixInstantiate) {
            let tmpFile = FileManager.default.temporaryDirectory
                .appendingPathComponent("nix-app-store-flake-\(UUID().uuidString).nix")
            try? flake.write(to: tmpFile, atomically: true, encoding: .utf8)
            defer { try? FileManager.default.removeItem(at: tmpFile) }

            let result = try? ProcessRunner.runCapturingOutput(
                executable: nixInstantiate,
                arguments: ["--parse", tmpFile.path]
            )
            XCTAssertEqual(result?.exitCode, 0, "Generated flake.nix failed Nix syntax check: \(result?.stderr ?? "")")
        }
    }

    func testFlakeBinarySelection() throws {
        let nix = "/nix/var/nix/profiles/default/bin/nix-instantiate"
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: nix))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let manager = StoreManifestManager(flakeDirectoryURL: dir)
        for (name, output) in [("binary", "default"), ("legacy", "default"), ("named", "custom")] {
            _ = try manager.addApp(from: InstallRequest(displayName: name, kind: .flake,
                flakeUrl: "github:example/" + name, outputAttr: output))
        }
        let flake = StoreFlakeGenerator.generateFlakeNix(manifest: try manager.readManifest(),
            params: StoreFlakeParameters(hostName: "test", username: "test", architecture: "aarch64-darwin"))
        try flake.write(to: manager.flakeURL, atomically: true, encoding: .utf8)
        let expression = """
        let
          result = (import \(manager.flakeURL.path)).outputs {
            self = {}; nixpkgs = {};
            nix-darwin.lib.darwinSystem = args: (builtins.head args.modules) { pkgs = {}; lib = {}; };
            app_example_binary.packages.aarch64-darwin = { default-bin = "binary"; default = throw "compiled"; };
            app_example_legacy.packages.aarch64-darwin.default = "legacy";
            app_example_named.packages.aarch64-darwin = { default-bin = throw "wrong"; custom = "custom"; };
          };
        in result.darwinConfigurations.test.environment.systemPackages
        """
        let result = try ProcessRunner.runCapturingOutput(executable: nix,
            arguments: ["--eval", "--strict", "--json", "--expr", expression])
        XCTAssertEqual(result.exitCode, 0, result.stderr)
        let values = try JSONDecoder().decode([String].self, from: Data(result.stdout.utf8))
        XCTAssertEqual(values.sorted(), ["binary", "custom", "legacy"])
    }

    // MARK: - Catalog Search JSON Parsing

    func testParseNixSearchJSON() throws {
        let sampleJSON = """
        {
          "legacyPackages.aarch64-darwin.ghostty": {
            "pname": "ghostty",
            "version": "1.1.0",
            "description": "Fast, native, feature-rich terminal emulator"
          },
          "legacyPackages.aarch64-darwin.python312Packages.ghostty-helper": {
            "pname": "ghostty-helper",
            "version": "0.1.0",
            "description": "Helper"
          }
        }
        """

        let results = try AppCatalog.parseNixSearchJSON(sampleJSON, query: "ghostty")
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results.first?.attr, "ghostty")
        XCTAssertEqual(results.first?.version, "1.1.0")
    }
}

extension NixAppStoreCoreTests {
    func testStoreUpdateChannelsStaySeparate() throws {
        func action(_ json: String) throws -> StoreUpdate.Action? {
            try JSONDecoder().decode(StoreUpdate.self, from: Data(json.utf8)).action
        }
        XCTAssertEqual(try action(#"{"channel":"github","current":"1.0.0","available":"1.1.0"}"#),
                       .restart("1.1.0"))
        XCTAssertNil(try action(#"{"channel":"github","current":"1.0.0","available":null}"#))
        XCTAssertEqual(try action(#"{"channel":"nix","current":"1.0.0","managed":true,"input":"store"}"#),
                       .updateInput("store"))
        XCTAssertNil(try action(#"{"channel":"nix","current":"1.0.0","managed":false,"input":"store","available":"1.1.0"}"#))
        XCTAssertThrowsError(try action(#"{"channel":"unknown","current":"1.0.0"}"#))
    }
}
