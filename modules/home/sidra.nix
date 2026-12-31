{ pkgs, lib, ... }:

let
  source = (builtins.fromJSON (builtins.readFile ../../packages/sources.json)).sidra;

  pname = "sidra";

  # Unpack the .deb without patching it. The CastLabs Electron binary is
  # VMP-signed for Widevine DRM, so any modification invalidates the signature.
  # Run `./bump-versions.sh` to check and bump `packages/sources.json`.
  unpacked = pkgs.stdenvNoCC.mkDerivation {
    pname = "${pname}-unpacked";
    inherit (source) version;

    src = pkgs.fetchurl {
      inherit (source) url hash;
    };

    nativeBuildInputs = with pkgs; [
      bintools # ar
      xz
    ];

    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;

    unpackPhase = ''
      runHook preUnpack
      ${lib.getExe' pkgs.bintools "ar"} x $src
      tar xf data.tar.xz
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      cp -a opt/Sidra $out/opt
      cp -a usr/share $out/share

      # Fix the desktop file to point at the wrapper (will be set by FHS env)
      substituteInPlace $out/share/applications/sidra.desktop \
        --replace-fail /opt/Sidra/sidra sidra

      runHook postInstall
    '';
  };

  # Libraries that the Electron binary links against at runtime
  libs = with pkgs; [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gcc-unwrapped.lib
    gdk-pixbuf
    glib
    gsettings-desktop-schemas
    gtk3
    libdrm
    libglvnd
    libnotify
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    libxshmfence
    libgbm
    nspr
    nss
    pango
    pipewire
    vulkan-loader
    wayland
    systemd
    libpulseaudio
  ];

  sidra = pkgs.buildFHSEnv {
    inherit pname;
    inherit (source) version;
    targetPkgs = _: libs;

    runScript = "${unpacked}/opt/sidra";

    extraInstallCommands = ''
      # Desktop file and icons from the deb
      mkdir -p $out/share
      cp -a ${unpacked}/share/applications $out/share/
      cp -a ${unpacked}/share/icons $out/share/

      # Point desktop file Exec at the FHS wrapper
      substituteInPlace $out/share/applications/sidra.desktop \
        --replace-fail "Exec=sidra" "Exec=$out/bin/sidra"
    '';

    meta = {
      description = "An elegant Apple Music desktop client";
      homepage = "https://github.com/wimpysworld/sidra";
      license = lib.licenses.blueOak100;
      platforms = [ "x86_64-linux" ];
      sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
      mainProgram = "sidra";
    };
  };
in
{
  home.packages = [ sidra ];
}
