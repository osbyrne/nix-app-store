{
  lib,
  stdenv,
  swift,
  darwin,
}:

stdenv.mkDerivation {
  pname = "nix-app-store";
  version = "0.2.0";

  src = lib.cleanSource ../.;

  nativeBuildInputs = [
    swift
    darwin.sigtool
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild

    mkdir -p build

    swiftc \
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
      build/NixAppStoreCore.o \
      -o build/NixAppStore

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    appDir="$out/Applications/Nix App Store.app"
    mkdir -p "$appDir/Contents/MacOS" "$appDir/Contents/Resources"

    cp build/NixAppStore "$appDir/Contents/MacOS/NixAppStore"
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
