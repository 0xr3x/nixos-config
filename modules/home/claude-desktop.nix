{ pkgs, lib, ... }:

let
  # Claude Desktop (Linux beta) is only published as a .deb from Anthropic's apt repo
  # (https://code.claude.com/docs/en/desktop-linux), so it is repackaged here instead of installed with apt.
  # It does not self-update: to bump, look up the newest Filename in
  #   https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable/main/binary-amd64/Packages
  # then update `version` and `hash` (nix-prefetch-url <url> | xargs nix hash convert --hash-algo sha256 --to sri).
  claude-desktop = pkgs.stdenv.mkDerivation rec {
    pname = "claude-desktop";
    version = "6.28899.6";

    src = pkgs.fetchurl {
      url = "https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${version}_amd64.deb";
      hash = "sha256-fjgWAdhlcBSWQ9Uum4nCZXWrEvp4iqQf/dTMpbBjjPg=";
    };

    nativeBuildInputs = with pkgs; [
      dpkg
      autoPatchelfHook
      makeWrapper
    ];

    buildInputs = with pkgs; [
      alsa-lib
      at-spi2-atk
      at-spi2-core
      cairo
      cups
      dbus
      expat
      glib
      gtk3
      libdrm
      libgbm
      libnotify
      libsecret
      libuuid
      libxkbcommon
      nspr
      nss
      pango
      pipewire
      systemd
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      libxtst
      libxscrnsaver
      stdenv.cc.cc.lib
    ];

    # Optional helpers shipped in the deb (cowork VM, KDE/GNOME integration) may link libs we don't provide.
    autoPatchelfIgnoreMissingDeps = true;

    unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x --no-same-permissions --no-same-owner";

    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib $out/share
      cp -r usr/lib/claude-desktop $out/lib/claude-desktop
      cp -r usr/share/icons usr/share/pixmaps $out/share/
      install -Dm644 usr/share/applications/com.anthropic.Claude.desktop \
        $out/share/applications/com.anthropic.Claude.desktop
      substituteInPlace $out/share/applications/com.anthropic.Claude.desktop \
        --replace-fail "Exec=claude-desktop" "Exec=$out/bin/claude-desktop"

      makeWrapper $out/lib/claude-desktop/claude-desktop $out/bin/claude-desktop \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ pkgs.libGL pkgs.vulkan-loader pkgs.pipewire ]} \
        --prefix PATH : ${lib.makeBinPath [ pkgs.xdg-utils pkgs.glib pkgs.trash-cli ]} \
        --set-default NIXOS_OZONE_WL 1 \
        --add-flags "\''${NIXOS_OZONE_WL:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations}"
      runHook postInstall
    '';

    meta = {
      description = "Claude Desktop (Linux beta), repackaged from Anthropic's .deb";
      homepage = "https://code.claude.com/docs/en/desktop-linux";
      license = lib.licenses.unfree;
      platforms = [ "x86_64-linux" ];
      mainProgram = "claude-desktop";
    };
  };
in
{
  home.packages = [ claude-desktop ];
}
