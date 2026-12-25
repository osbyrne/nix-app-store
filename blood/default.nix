{
  lib,
  stdenv,
  rustPlatform,
  darwin,
  runCommand,
  blood,
  blood-src,
  updater,
}:
let
  version = "0.5.0";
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
  commits = lib.unique (
    map builtins.head (
      builtins.filter builtins.isList (
        builtins.split ''commit: "([a-f0-9]{40})"'' (builtins.readFile ./package.lock)
      )
    )
  );
  packages =
    assert builtins.length commits == 1;
    assert lib.assertMsg (lib.head commits == blood-src.rev)
      "blood/package.lock commit (${lib.head commits}) does not match flake.lock blood-src rev (${blood-src.rev})";
    blood-src;
  binary = stdenv.mkDerivation {
    pname = "nix-app-store-bin";
    inherit version;
    src = lib.cleanSourceWith {
      src = ./.;
      filter =
        path: type:
        (type == "directory" && baseNameOf path == "mac")
        || (
          type == "regular"
          && (
            lib.hasSuffix ".blood" path
            || lib.hasSuffix ".m" path
            || lib.hasSuffix ".h" path
            || baseNameOf path == "package.lock"
          )
        );
    };
    nativeBuildInputs = [ darwin.sigtool ];
    dontFixup = true;
    buildPhase = ''
      mkdir app pkg
      export HOME="$TMPDIR" BLOOD_CC="$(command -v clang)" BLOOD_OFFLINE=1
      mv *.blood app/
      if [ -d mac ]; then
        mv mac app/mac
      fi
      substituteInPlace app/package.blood \
        --replace-fail 'source: .Blood, ' "" \
        --replace-fail ', allow_callbacks: ["blood_ui_live_relayout_cb"]' ""
      cp -R ${packages}/pkg/{ui,verify,abi} pkg/
      awk -F'"' 'BEGIN { printf "Workspace { members: [\"app\", \"pkg/verify\"" }
        /path: "/ { printf ", \"%s\"", $2 }
        END { print "] }" }' package.lock > workspace.blood
      mv package.lock upstream.lock
      ${blood}/libexec/blood/blood build nix_app_store.main -o NixAppStore
    '';
    installPhase = ''
      codesign --force --sign - NixAppStore
      install -Dm755 NixAppStore "$out/bin/NixAppStore"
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
    cp ${binary}/bin/NixAppStore "$app/Contents/MacOS/NixAppStore"
    chmod -R u+w "$app"
    codesign --force --sign - "$app/Contents/Frameworks/libmac_app_updater.dylib"
    codesign --force --sign - "$app/Contents/MacOS/NixAppStore"
    codesign --force --sign - "$app"
    ln -s "$app/Contents/MacOS/NixAppStore" "$out/bin/nix-app-store"
  ''
