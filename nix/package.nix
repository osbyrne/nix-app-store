{
  lib,
  stdenv,
  swift,
  darwin,
  rustPlatform,
  updater,
}:

let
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
in
stdenv.mkDerivation {
  pname = "nix-app-store";
  version = "0.3.0";

  src = lib.cleanSource ../.;

  nativeBuildInputs = [
    swift
    darwin.sigtool
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild

    mkdir -p build

    swiftc -O -whole-module-optimization -parse-as-library \
      -module-name MacAppUpdater -emit-module \
      -emit-module-path build/MacAppUpdater.swiftmodule \
      -emit-object -o build/MacAppUpdater.o \
      ${updater}/Sources/MacAppUpdater/*.swift

    swiftc \
      -I build \
      -O \
      -whole-module-optimization \
      -parse-as-library \
      -module-name NixAppStoreCore \
      -emit-module \
      -emit-module-path build/NixAppStoreCore.swiftmodule \
      -emit-object \
      -o build/NixAppStoreCore.o \
      -framework Foundation \
      Sources/NixAppStoreCore/*.swift

    swiftc \
      -O \
      -parse-as-library \
      -I build \
      -framework SwiftUI \
      -framework AppKit \
      -framework UserNotifications \
      -framework Foundation \
      Sources/NixAppStoreApp/*.swift \
      build/MacAppUpdater.o build/NixAppStoreCore.o \
      -o build/NixAppStore

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    appDir="$out/Applications/Nix App Store.app"
    mkdir -p "$appDir/Contents/MacOS" "$appDir/Contents/Resources"

    mkdir -p "$appDir/Contents/Frameworks"
    cp ${helper}/lib/libmac_app_updater.dylib "$appDir/Contents/Frameworks/"
    cp build/NixAppStore "$appDir/Contents/MacOS/NixAppStore"
    cp update-ed25519.pub "$appDir/Contents/Resources/"
    cp Resources/Info.plist "$appDir/Contents/Info.plist"
    cp Resources/Assets.car "$appDir/Contents/Resources/Assets.car"
    cp Resources/AppIcon.icns "$appDir/Contents/Resources/AppIcon.icns"

    codesign --force --sign - "$appDir/Contents/MacOS/NixAppStore"

    mkdir -p "$out/bin"
    ln -s "$appDir/Contents/MacOS/NixAppStore" "$out/bin/nix-app-store"

    runHook postInstall
  '';

  meta = {
    description = "Nix App Store - the native macOS App Store for Determinate Nix and nix-darwin";
    platforms = lib.platforms.darwin;
    mainProgram = "nix-app-store";
  };
}
