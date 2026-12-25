{
  lib,
  stdenv,
  swift,
  rustPlatform,
  darwin,
  runCommand,
  blood,
  updater,
}:
let
  version = "0.6.0";
  helper = rustPlatform.buildRustPackage {
    pname = "mac-app-updater";
    version = "0.1.0";
    src = updater;
    cargoBuildFlags = [ "--lib" ];
    # The CryptoKit interoperability test uses the host Xcode toolchain.
    checkFlags = [ "--skip=cryptokit_signatures_interoperate_and_are_isolated_per_app" ];
    installPhase = ''
      mkdir -p "$out/lib"
      cp target/*/release/libmac_app_updater.dylib "$out/lib/"
    '';
    cargoLock.lockFile = "${updater}/Cargo.lock";
  };
  core = stdenv.mkDerivation {
    pname = "nix-app-store-core";
    inherit version;
    src = lib.cleanSourceWith {
      src = ./.;
      filter =
        path: type:
        (type == "directory" && baseNameOf path == "mac")
        || (
          type == "regular"
          && (lib.hasSuffix ".blood" path || lib.hasSuffix ".m" path || lib.hasSuffix ".h" path)
        );
    };
    nativeBuildInputs = [ darwin.sigtool ];
    dontFixup = true;
    buildPhase = ''
      export HOME="$TMPDIR" BLOOD_CC="$(command -v clang)" BLOOD_OFFLINE=1
      ${blood}/libexec/blood/blood build nix_app_store.main -o nix-app-store-core
    '';
    installPhase = ''
      codesign --force --sign - nix-app-store-core
      install -Dm755 nix-app-store-core "$out/bin/nix-app-store-core"
    '';
  };
  ui = stdenv.mkDerivation {
    pname = "nix-app-store-ui";
    inherit version;
    src = lib.cleanSourceWith {
      src = ../macos;
      filter = path: type: type == "regular" && lib.hasSuffix ".swift" path;
    };
    nativeBuildInputs = [
      swift
      darwin.sigtool
    ];
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      swiftc \
        -O \
        -whole-module-optimization \
        -parse-as-library \
        -framework SwiftUI \
        -framework AppKit \
        -framework UserNotifications \
        -framework Foundation \
        *.swift \
        -o NixAppStore
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      codesign --force --sign - NixAppStore
      install -Dm755 NixAppStore "$out/bin/NixAppStore"
      runHook postInstall
    '';
  };
in
runCommand "nix-app-store-${version}"
  {
    inherit version;
    pname = "nix-app-store";
    nativeBuildInputs = [
      darwin.sigtool
      darwin.cctools
    ];
    meta = {
      description = "Nix App Store - the native macOS App Store for Determinate Nix and nix-darwin";
      mainProgram = "nix-app-store";
      platforms = [ "aarch64-darwin" ];
    };
  }
  ''
    app="$out/Applications/Nix App Store.app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources" "$out/bin"
    cp ${../Resources/Info.plist} "$app/Contents/Info.plist"
    cp ${../Resources/AppIcon.icns} "$app/Contents/Resources/AppIcon.icns"
    cp ${../Resources/Assets.car} "$app/Contents/Resources/Assets.car"
    cp ${../update-ed25519.pub} "$app/Contents/Resources/update-ed25519.pub"
    cp ${helper}/lib/libmac_app_updater.dylib "$app/Contents/Frameworks/libmac_app_updater.dylib"
    cp ${core}/bin/nix-app-store-core "$app/Contents/MacOS/nix-app-store-core"
    cp ${ui}/bin/NixAppStore "$app/Contents/MacOS/NixAppStore"
    chmod -R u+w "$app"
    codesign --force --sign - "$app/Contents/Frameworks/libmac_app_updater.dylib"
    codesign --force --sign - "$app/Contents/MacOS/nix-app-store-core"
    codesign --force --sign - "$app/Contents/MacOS/NixAppStore"
    codesign --force --sign - "$app"
    ln -s "$app/Contents/MacOS/NixAppStore" "$out/bin/nix-app-store"
  ''
