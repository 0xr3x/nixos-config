{ pkgs, lib, ... }:

let
  # RStudio from Posit's prebuilt .deb instead of nixpkgs: nixpkgs' rstudio is currently unusable (unstable's quarto
  # asserts pandoc < 3.8 so eval fails; stable's needs insecure electron-36.9.5 and isn't cached, so it compiles
  # locally). This binary needs no compiling. It uses Nix's R (RSTUDIO_WHICH_R), so R packages come from nixpkgs.
  # To bump: pick a new versioned URL from https://posit.co/download/rstudio-desktop/ (Ubuntu 22/jammy amd64 .deb),
  # then update `version` and `hash` (nix-prefetch-url <url> | xargs nix hash convert --hash-algo sha256 --to sri).
  rstudio-posit = pkgs.stdenv.mkDerivation rec {
    pname = "rstudio-posit";
    version = "2026.11.1-204";

    src = pkgs.fetchurl {
      url = "https://s3.amazonaws.com/rstudio-desktop/electron/jammy/amd64/rstudio-${version}-amd64.deb";
      hash = "sha256-PJAhP2RTWTWBUJBrJG7VDWewtNr3r0Vgi722aJFKG0o=";
    };

    nativeBuildInputs = with pkgs; [ dpkg autoPatchelfHook makeWrapper ];

    buildInputs = with pkgs; [
      alsa-lib at-spi2-atk at-spi2-core cairo cups dbus expat glib gtk3 libdrm libgbm libuuid libxkbcommon
      nspr nss pango systemd zlib bzip2 openssl libpq sqlite acl libsecret
      libx11 libxcb libxcomposite libxdamage libxext libxfixes libxrandr libxtst
      stdenv.cc.cc.lib
    ];

    # rsession links libR.so; take it from Nix's R
    preFixup = "addAutoPatchelfSearchPath ${pkgs.R}/lib/R/lib";

    unpackPhase = "dpkg-deb --fsys-tarfile $src | tar -x --no-same-permissions --no-same-owner";

    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib $out/share
      cp -r usr/lib/rstudio $out/lib/rstudio
      cp -r usr/share/icons usr/share/pixmaps usr/share/mime $out/share/
      install -Dm644 usr/share/applications/rstudio.desktop $out/share/applications/rstudio.desktop
      substituteInPlace $out/share/applications/rstudio.desktop --replace-fail /usr/lib/rstudio/rstudio $out/bin/rstudio

      makeWrapper $out/lib/rstudio/rstudio $out/bin/rstudio \
        --set-default RSTUDIO_WHICH_R ${pkgs.R}/bin/R \
        --prefix PATH : ${lib.makeBinPath [ pkgs.xdg-utils pkgs.git ]}
      runHook postInstall
    '';

    meta = {
      description = "RStudio Desktop, repackaged from Posit's prebuilt .deb";
      homepage = "https://posit.co/download/rstudio-desktop/";
      license = lib.licenses.unfree;
      platforms = [ "x86_64-linux" ];
      mainProgram = "rstudio";
    };
  };
in
{
  home.packages = [ rstudio-posit ];
}
