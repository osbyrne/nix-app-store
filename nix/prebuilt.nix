{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:
let
  version = "0.6.0";
in
stdenvNoCC.mkDerivation {
  pname = "nix-app-store";
  inherit version;

  src = fetchurl {
    url = "https://github.com/osbyrne/nix-app-store/releases/download/v${version}/NixAppStore-${version}-macos-arm64.zip";
    sha256 = "2ef3624093cea8baa2a990fa06d1be86eed377ca843bf9bf86651ebc7f5ef947";
  };

  nativeBuildInputs = [ unzip ];
  dontUnpack = true;
  dontBuild = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall

    mkdir -p work "$out/Applications" "$out/bin"
    unzip -q "$src" -d work

    app_bundle="$(find work -maxdepth 3 -name 'Nix App Store.app' -type d | head -n 1)"
    if [ -z "$app_bundle" ]; then
      echo "Nix App Store.app not found in release archive" >&2
      exit 1
    fi

    cp -R "$app_bundle" "$out/Applications/Nix App Store.app"
    ln -s "$out/Applications/Nix App Store.app/Contents/MacOS/NixAppStore" "$out/bin/nix-app-store"

    runHook postInstall
  '';

  meta = {
    description = "Nix App Store (prebuilt signed macOS Apple Silicon bundle)";
    homepage = "https://github.com/osbyrne/nix-app-store";
    mainProgram = "nix-app-store";
    platforms = [ "aarch64-darwin" ];
  };
}
