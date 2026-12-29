import Foundation

// Compile with macos/CoreTypes.swift and macos/ToolRemoval.swift.
@main
struct ToolRemovalTests {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("default.nix")
        let fixture = """
        {}: let
          pkg = pname: { inherit pname; outPath = "/" + pname; };
          tools = { alias = pkg "actual"; other = pkg "other"; };
        in {
          paths = builtins.attrValues tools ++ [
            (pkg "keep")
          ];
        }
        """
        try fixture.write(to: file, atomically: true, encoding: .utf8)
        let source = ExternalPackageSource(id: "test", name: "test", kind: .nixBuild,
                                           sourcePath: file.path, profilePath: directory.path + "/profile")
        let nix = AppConfig().nixBin
        func remove(_ name: String) throws -> ToolRemoval.Edit {
            try ToolRemoval(source: source, name: name).prepare(nix: nix)
        }
        let first = try remove("actual")
        let second = try remove("other")
        do {
            try first.rollback()
            fatalError("Overwrote concurrent edit")
        } catch is ToolRemoval.Failure {}
        try second.rollback()
        try first.rollback()
        let restored = try String(contentsOf: file, encoding: .utf8)
        precondition(restored == fixture)
        do {
            _ = try remove("unknown")
            fatalError("Accepted unknown tool")
        } catch is ToolRemoval.Failure {}
        let unchanged = try String(contentsOf: file, encoding: .utf8)
        precondition(unchanged == fixture)
    }
}
