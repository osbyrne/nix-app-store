{
  lib,
  stdenv,
  blood,
  python3,
  gtk4,
  libadwaita,
  gobject-introspection,
  wrapGAppsHook4,
  adwaita-icon-theme,
  hicolor-icon-theme,
  librsvg,
  curl,
  libnotify,
  desktop-file-utils,
  glib,
  clang,
}:
let
  version = lib.strings.trim (builtins.readFile ../versionnumber.txt);
  core = stdenv.mkDerivation {
    pname = "nix-app-store-core";
    inherit version;
    src = lib.cleanSourceWith {
      src = ../blood;
      filter =
        path: type:
        (type == "directory" && baseNameOf path == "mac")
        || (
          type == "regular"
          && (lib.hasSuffix ".blood" path || lib.hasSuffix ".m" path || lib.hasSuffix ".h" path)
        );
    };
    nativeBuildInputs = [ clang ];
    dontFixup = true;
    buildPhase = ''
      export HOME="$TMPDIR" BLOOD_CC="$(command -v clang)" BLOOD_OFFLINE=1
      ${blood}/libexec/blood/blood build nix_app_store.main -o nix-app-store-core
    '';
    installPhase = ''
      install -Dm755 nix-app-store-core "$out/bin/nix-app-store-core"
    '';
  };
  pythonEnv = python3.withPackages (ps: [ ps.pygobject3 ]);
in
stdenv.mkDerivation {
  pname = "nix-app-store";
  inherit version;

  src = lib.cleanSourceWith {
    src = ./.;
    filter =
      path: type:
      (type == "directory" && baseNameOf path == "nix_app_store_gtk")
      || (
        type == "regular"
        && (
          lib.hasSuffix ".py" path || lib.hasSuffix ".desktop" path || baseNameOf path == "nix-app-store-gtk"
        )
      );
  };

  nativeBuildInputs = [
    wrapGAppsHook4
    gobject-introspection
  ];

  buildInputs = [
    pythonEnv
    gtk4
    libadwaita
    adwaita-icon-theme
    hicolor-icon-theme
    librsvg
  ];

  dontConfigure = true;
  dontBuild = true;
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/libexec/nix-app-store" "$out/bin" "$out/share/applications"
    cp -R nix_app_store_gtk "$out/libexec/nix-app-store/"
    install -Dm755 nix-app-store-gtk "$out/libexec/nix-app-store/nix-app-store-gtk"
    substituteInPlace "$out/libexec/nix-app-store/nix-app-store-gtk" \
      --replace-fail "#!/usr/bin/env python3" "#!${pythonEnv}/bin/python3"

    cp "${core}/bin/nix-app-store-core" "$out/libexec/nix-app-store/nix-app-store-core"
    chmod 755 "$out/libexec/nix-app-store/nix-app-store-core"
    install -Dm644 ${../versionnumber.txt} "$out/libexec/nix-app-store/versionnumber.txt"
    install -Dm644 ${../versionnumber.txt} "$out/share/nix-app-store/versionnumber.txt"
    ln -s "$out/libexec/nix-app-store/nix-app-store-core" "$out/bin/nix-app-store-core"

    install -Dm644 dev.osbyrne.NixAppStore.desktop "$out/share/applications/dev.osbyrne.NixAppStore.desktop"

    ln -s "$out/libexec/nix-app-store/nix-app-store-gtk" "$out/bin/nix-app-store"

    runHook postInstall
  '';

  postFixup = ''
    wrapGApp "$out/bin/nix-app-store" \
      --set NIX_APP_STORE_CORE_BIN "$out/libexec/nix-app-store/nix-app-store-core" \
      --prefix PATH : "${
        lib.makeBinPath [
          curl
          libnotify
          desktop-file-utils
          glib
        ]
      }"
  '';

  meta = {
    description = "Nix App Store - native GTK4 + libadwaita App Store for Nix on Linux";
    homepage = "https://github.com/osbyrne/nix-app-store";
    mainProgram = "nix-app-store";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
