{ pkgs, lib, ... }:

let
  # Repackage nixpkgs' dracula-theme for Plasma 6:
  # 1. Upstream installs the Plasma 6 Look-and-Feel under share/plasma/look-and-feel/Plasma6/Dracula
  #    instead of share/plasma/look-and-feel/Dracula (where it puts the Plasma 5 metadata.desktop
  #    copy, which Plasma 6 ignores).
  # 2. Upstream's contents/defaults references uninstalled candy-icons, kvantum, and a Plasma 5
  #    desktoptheme/aurorae plugin name; missing candy-icons causes KDE to fall back to light
  #    breeze icons on the dark panel.
  draculaKdeTheme = pkgs.runCommand "dracula-kde-theme" { } ''
    mkdir -p "$out/share/icons" "$out/share/plasma/look-and-feel/Dracula/contents"

    ln -s "${pkgs.dracula-theme}/share/color-schemes" "$out/share/color-schemes"
    ln -s "${pkgs.dracula-theme}/share/aurorae" "$out/share/aurorae"
    ln -s "${pkgs.dracula-theme}/share/themes" "$out/share/themes"
    ln -s "${pkgs.dracula-theme}/share/icons/Dracula-cursors" "$out/share/icons/Dracula-cursors"
    ln -s "${pkgs.dracula-theme}/share/plasma/desktoptheme" "$out/share/plasma/desktoptheme"

    ln -s "${pkgs.dracula-theme}/share/plasma/look-and-feel/Plasma6/Dracula/metadata.json" \
      "$out/share/plasma/look-and-feel/Dracula/metadata.json"
    ln -s "${pkgs.dracula-theme}/share/plasma/look-and-feel/Plasma6/Dracula/contents/previews" \
      "$out/share/plasma/look-and-feel/Dracula/contents/previews"
    ln -s "${pkgs.dracula-theme}/share/plasma/look-and-feel/Plasma6/Dracula/contents/splash" \
      "$out/share/plasma/look-and-feel/Dracula/contents/splash"

    cat > "$out/share/plasma/look-and-feel/Dracula/contents/defaults" << 'EOF'
    [kdeglobals][KDE]
    widgetStyle=Breeze

    [kdeglobals][General]
    ColorScheme=Dracula

    [kdeglobals][Icons]
    Theme=Dracula

    [kcminputrc][Mouse]
    cursorTheme=Dracula-cursors

    [plasmarc][Theme]
    name=default

    [kwinrc][org.kde.kdecoration2]
    library=org.kde.kwin.aurorae.v2
    theme=__aurorae__svg__Dracula
    EOF
  '';

  # Official Dracula palette for Kitty (https://draculatheme.com/kitty)
  kittyDraculaDark = ''
    foreground            #f8f8f2
    background            #282a36
    selection_foreground  #ffffff
    selection_background  #44475a

    url_color #8be9fd

    # black
    color0  #21222c
    color8  #6272a4

    # red
    color1  #ff5555
    color9  #ff6e6e

    # green
    color2  #50fa7b
    color10 #69ff94

    # yellow
    color3  #f1fa8c
    color11 #ffffa5

    # blue
    color4  #bd93f9
    color12 #d6acff

    # magenta
    color5  #ff79c6
    color13 #ff92df

    # cyan
    color6  #8be9fd
    color14 #a4ffff

    # white
    color7  #f8f8f2
    color15 #ffffff

    cursor            #f8f8f2
    cursor_text_color background

    active_tab_foreground   #282a36
    active_tab_background   #f8f8f2
    inactive_tab_foreground #282a36
    inactive_tab_background #6272a4

    mark1_foreground #282a36
    mark1_background #ff5555
  '';

  # Alucard: official Dracula light palette (https://draculatheme.com/alucard)
  kittyDraculaLight = ''
    foreground            #1f1f1f
    background            #fffbeb
    selection_foreground  #1f1f1f
    selection_background  #cfcfde

    url_color #036a96

    # black
    color0  #fffbeb
    color8  #6c664b

    # red
    color1  #cb3a2a
    color9  #d74c3d

    # green
    color2  #14710a
    color10 #198d0c

    # yellow
    color3  #846e15
    color11 #9e841a

    # blue
    color4  #644ac9
    color12 #7862d0

    # magenta
    color5  #a3144d
    color13 #bf185a

    # cyan
    color6  #036a96
    color14 #047fb4

    # white
    color7  #1f1f1f
    color15 #1f1f1f

    cursor            #1f1f1f
    cursor_text_color background

    active_tab_foreground   #fffbeb
    active_tab_background   #644ac9
    inactive_tab_foreground #1f1f1f
    inactive_tab_background #cfcfde

    mark1_foreground #fffbeb
    mark1_background #cb3a2a
  '';

  configureVscodeTheme = pkgs.writeShellScript "configure-vscode-theme" ''
    set -euo pipefail
    settings="$HOME/.config/Code/User/settings.json"
    mkdir -p "$(dirname "$settings")"
    if [ ! -s "$settings" ]; then
      printf '{}\n' > "$settings"
    fi
    if ! ${pkgs.jq}/bin/jq empty "$settings" 2>/dev/null; then
      echo "Skipping VS Code theme merge: $settings is not strict JSON" >&2
      exit 0
    fi
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    ${pkgs.jq}/bin/jq '. + {
      "window.autoDetectColorScheme": true,
      "workbench.preferredDarkColorTheme": "Dracula Theme",
      "workbench.preferredLightColorTheme": "Default Light Modern"
    }' "$settings" > "$tmp"
    mv "$tmp" "$settings"
  '';
in
{
  home.packages = [
    pkgs.dracula-icon-theme
    draculaKdeTheme
  ];

  # Kitty native OS light/dark theme auto-switching (follows Plasma's XDG portal color-scheme)
  xdg.configFile."kitty/dark-theme.auto.conf".text = kittyDraculaDark;
  xdg.configFile."kitty/light-theme.auto.conf".text = kittyDraculaLight;
  xdg.configFile."kitty/no-preference-theme.auto.conf".text = kittyDraculaDark;

  # bat: auto-detects Kitty's current background (Dracula in dark mode, GitHub in light mode)
  programs.bat = {
    enable = true;
    config = {
      theme = "auto";
      theme-dark = "Dracula";
      theme-light = "GitHub";
    };
  };

  # git-delta syntax theme (merges with programs.delta in modules/home/git.nix)
  programs.delta.options = {
    syntax-theme = "Dracula";
  };

  # btop: ships with built-in dracula theme
  programs.btop = {
    enable = true;
    settings = {
      color_theme = "dracula";
    };
  };

  # fzf: official Dracula colors (merges with programs.fzf in modules/home/shell.nix)
  programs.fzf.colors = {
    fg = "#f8f8f2";
    bg = "#282a36";
    hl = "#bd93f9";
    "fg+" = "#f8f8f2";
    "bg+" = "#44475a";
    "hl+" = "#bd93f9";
    info = "#ffb86c";
    prompt = "#50fa7b";
    pointer = "#ff79c6";
    marker = "#ff79c6";
    spinner = "#ffb86c";
    header = "#6272a4";
  };

  # lazygit: Dracula accent colors (works on both light and dark Kitty backgrounds)
  programs.lazygit = {
    enable = true;
    settings.gui.theme = {
      activeBorderColor = [ "#bd93f9" "bold" ];
      inactiveBorderColor = [ "#6272a4" ];
      optionsTextColor = [ "#8be9fd" ];
      selectedLineBgColor = [ "#44475a" ];
      cherryPickedCommitBgColor = [ "#44475a" ];
      cherryPickedCommitFgColor = [ "#ff79c6" ];
      unstagedChangesColor = [ "#ff5555" ];
      defaultFgColor = [ "default" ];
      searchingActiveBorderColor = [ "#ffb86c" ];
    };
  };

  # VS Code: install official Dracula extension declaratively while keeping
  # the extensions dir and settings.json writable (for dbt Fusion & UI changes).
  programs.vscode = {
    enable = true;
    mutableExtensionsDir = true;
    profiles.default.extensions = [
      pkgs.vscode-extensions.dracula-theme.theme-dracula
    ];
  };

  # Configure Plasma automatic day/night switching (Dracula in dark mode) and Kate's
  # Dracula editor syntax theme via kwriteconfig6 so Plasma/Kate can keep mutating their configs.
  home.activation.configureKdeTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file kdeglobals --group KDE --key AutomaticLookAndFeel true
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file kdeglobals --group KDE --key DefaultDarkLookAndFeel Dracula
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file katerc --group "KTextEditor Renderer" --key "Auto Color Theme Selection" false
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file katerc --group "KTextEditor Renderer" --key "Color Theme" Dracula
  '';

  home.activation.configureVscodeTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${configureVscodeTheme}
  '';
}
