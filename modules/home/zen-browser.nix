{ pkgs, lib, ... }:

let
  source = (builtins.fromJSON (builtins.readFile ../../packages/sources.json)).zen-browser;

  binaryName = "zen-beta";
  desktopIconName = "zen-browser";
  applicationName = "Zen Browser (Beta)";
  libName = "zen-bin-${source.version}";

  # ffmpeg_9 may be absent on older nixpkgs; Zen dlopens libavcodec 62 and 63.
  zenFfmpeg = pkgs.ffmpeg_9 or pkgs.ffmpeg_8;

  # Zen ships no libnssckbi.so, so NSS falls back to the roots compiled into
  # libxul and never reads the system trust store unless p11-kit-trust.so is
  # registered. DisableAppUpdate/DisableTelemetry keep updates Nix-managed.
  policiesJson = pkgs.writeText "zen-policies.json" (builtins.toJSON {
    policies = {
      DisableAppUpdate = true;
      DisableTelemetry = true;
      SecurityDevices = {
        "System Trust" = "${pkgs.p11-kit}/lib/pkcs11/p11-kit-trust.so";
      };
    };
  });

  # Zen Browser (x86_64-linux beta) repackaged directly from upstream release tarball.
  # Run `./bump-versions.sh` to check and bump `packages/sources.json`.
  zen-unwrapped = pkgs.stdenv.mkDerivation {
    pname = "zen-beta-bin-unwrapped";
    inherit (source) version;

    src = pkgs.fetchurl {
      inherit (source) url hash;
    };

    sourceRoot = "zen";

    desktopItems = [
      (pkgs.makeDesktopItem {
        name = binaryName;
        desktopName = "Zen Browser";
        exec = "${binaryName} %u";
        icon = desktopIconName;
        type = "Application";
        mimeTypes = [
          "text/html"
          "text/xml"
          "application/xhtml+xml"
          "x-scheme-handler/http"
          "x-scheme-handler/https"
          "application/x-xpinstall"
          "application/pdf"
          "application/json"
        ];
        startupWMClass = binaryName;
        categories = [ "Network" "WebBrowser" ];
        startupNotify = true;
        terminal = false;
        extraConfig.X-MultipleArgs = "false";
        keywords = [ "Internet" "WWW" "Browser" "Web" "Explorer" ];
        actions = {
          new-windows = {
            name = "Open a New Window";
            exec = "${binaryName} %u";
          };
          new-private-window = {
            name = "Open a New Private Window";
            exec = "${binaryName} --private-window %u";
          };
          profilemanager = {
            name = "Open the Profile Manager";
            exec = "${binaryName} --ProfileManager %u";
          };
        };
      })
    ];

    nativeBuildInputs = with pkgs; [
      wrapGAppsHook3
      autoPatchelfHook
      patchelfUnstable # required for --no-clobber-old-sections
      copyDesktopItems
    ];

    buildInputs = with pkgs; [
      gtk3
      adwaita-icon-theme
      alsa-lib
      dbus-glib
      libxtst
      zenFfmpeg
    ];

    runtimeDependencies = with pkgs; [
      curl
      libva.out
      pciutils
      libGL
    ];

    appendRunpaths = [
      "${pkgs.libGL}/lib"
      "${pkgs.pipewire}/lib"
    ];

    # Firefox uses "relrhack" to manually process relocations from a fixed offset.
    patchelfFlags = [ "--no-clobber-old-sections" ];

    dontConfigure = true;
    dontBuild = true;

    preFixup = ''
      gappsWrapperArgs+=(
        --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ zenFfmpeg ]}"
        --add-flags "--name=''${MOZ_APP_LAUNCHER:-${binaryName}}"
        --add-flags "--class=''${MOZ_APP_LAUNCHER:-${binaryName}}"
      )
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/lib/${libName}"
      cp -r ./* "$out/lib/${libName}"

      mkdir -p "$out/bin"
      ln -s "$out/lib/${libName}/zen" "$out/bin/${binaryName}"

      mkdir -p "$out/lib/${libName}/distribution"
      ln -s ${policiesJson} "$out/lib/${libName}/distribution/policies.json"

      for size in 16 32 48 64 128; do
        install -Dm644 "browser/chrome/icons/default/default''${size}.png" \
          "$out/share/icons/hicolor/''${size}x''${size}/apps/${desktopIconName}.png"
      done

      runHook postInstall
    '';

    passthru = {
      inherit applicationName binaryName libName;
      inherit (pkgs) gtk3;
      ffmpegSupport = true;
      gssSupport = true;
    } // lib.optionalAttrs (source ? firefoxVersion) {
      inherit (source) firefoxVersion;
    };

    meta = {
      description = "Experience tranquillity while browsing the web without people tracking you!";
      homepage = "https://zen-browser.app";
      downloadPage = "https://zen-browser.app/download/";
      changelog = "https://github.com/zen-browser/desktop/releases";
      license = lib.licenses.mpl20;
      sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = binaryName;
    };
  };

  # wrapFirefox picks its ffmpeg via `versionAtLeast browser.version <N>`; Zen's
  # version (e.g. "1.28b") never clears that check. Feed the Gecko milestone
  # (`firefoxVersion`) for that check only and restore Zen's real version.
  zen-browser =
    pkgs.wrapFirefox
      (zen-unwrapped // { version = zen-unwrapped.firefoxVersion or "9999"; })
      {
        inherit (zen-unwrapped) version;
        icon = desktopIconName;
      }
    // { unwrapped = zen-unwrapped; };
in
{
  home.packages = [ zen-browser ];
}
