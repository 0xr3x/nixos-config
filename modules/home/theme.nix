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

  # Alucard (Dracula's official light palette, https://draculatheme.com/alucard) for Plasma.
  # nixpkgs' dracula-theme ships only dark KDE schemes, so this provides a light color
  # scheme plus a Look-and-Feel package for Plasma's automatic day/night switching.
  # Accent/text colors are the official palette; the window, alternate-row and title-bar
  # backgrounds are slightly darker shades of #fffbeb chosen here (not part of the spec).
  alucardKdeTheme = pkgs.runCommand "alucard-kde-theme" { } ''
    mkdir -p "$out/share/color-schemes" "$out/share/plasma/look-and-feel/Alucard/contents"

    cat > "$out/share/color-schemes/Alucard.colors" << 'EOF'
    [ColorEffects:Disabled]
    Color=207,207,222
    ColorAmount=0
    ColorEffect=0
    ContrastAmount=0.65
    ContrastEffect=1
    IntensityAmount=0.1
    IntensityEffect=2

    [ColorEffects:Inactive]
    ChangeSelectionColor=true
    Color=108,102,75
    ColorAmount=0.025
    ColorEffect=2
    ContrastAmount=0.1
    ContrastEffect=2
    Enable=false
    IntensityAmount=0
    IntensityEffect=0

    [Colors:Button]
    BackgroundAlternate=236,230,210
    BackgroundNormal=245,240,222
    DecorationFocus=100,74,201
    DecorationHover=100,74,201
    ForegroundActive=100,74,201
    ForegroundInactive=108,102,75
    ForegroundLink=3,106,150
    ForegroundNegative=203,58,42
    ForegroundNeutral=163,77,20
    ForegroundNormal=31,31,31
    ForegroundPositive=20,113,10
    ForegroundVisited=163,20,77

    [Colors:Selection]
    BackgroundAlternate=207,207,222
    BackgroundNormal=207,207,222
    DecorationFocus=100,74,201
    DecorationHover=100,74,201
    ForegroundActive=100,74,201
    ForegroundInactive=108,102,75
    ForegroundLink=3,106,150
    ForegroundNegative=203,58,42
    ForegroundNeutral=163,77,20
    ForegroundNormal=31,31,31
    ForegroundPositive=20,113,10
    ForegroundVisited=163,20,77

    [Colors:Tooltip]
    BackgroundAlternate=245,240,222
    BackgroundNormal=255,251,235
    DecorationFocus=100,74,201
    DecorationHover=100,74,201
    ForegroundActive=100,74,201
    ForegroundInactive=108,102,75
    ForegroundLink=3,106,150
    ForegroundNegative=203,58,42
    ForegroundNeutral=163,77,20
    ForegroundNormal=31,31,31
    ForegroundPositive=20,113,10
    ForegroundVisited=163,20,77

    [Colors:View]
    BackgroundAlternate=245,240,222
    BackgroundNormal=255,251,235
    DecorationFocus=100,74,201
    DecorationHover=100,74,201
    ForegroundActive=3,106,150
    ForegroundInactive=108,102,75
    ForegroundLink=3,106,150
    ForegroundNegative=203,58,42
    ForegroundNeutral=163,77,20
    ForegroundNormal=31,31,31
    ForegroundPositive=20,113,10
    ForegroundVisited=163,20,77

    [Colors:Window]
    BackgroundAlternate=236,230,210
    BackgroundNormal=245,240,222
    DecorationFocus=100,74,201
    DecorationHover=100,74,201
    ForegroundActive=3,106,150
    ForegroundInactive=108,102,75
    ForegroundLink=3,106,150
    ForegroundNegative=203,58,42
    ForegroundNeutral=163,77,20
    ForegroundNormal=31,31,31
    ForegroundPositive=20,113,10
    ForegroundVisited=163,20,77

    [General]
    ColorScheme=Alucard
    Name=Alucard
    shadeSortColumn=true

    [KDE]
    contrast=4

    [WM]
    activeBackground=236,230,210
    activeBlend=236,230,210
    activeForeground=31,31,31
    inactiveBackground=245,240,222
    inactiveBlend=245,240,222
    inactiveForeground=108,102,75
    EOF

    cat > "$out/share/plasma/look-and-feel/Alucard/metadata.json" << 'EOF'
    {
      "KPackageStructure": "Plasma/LookAndFeel",
      "KPlugin": {
        "Category": "Plasma Look And Feel",
        "Description": "Dracula's light palette (Alucard) on Breeze",
        "EnabledByDefault": true,
        "Id": "Alucard",
        "License": "MIT",
        "Name": "Alucard",
        "Version": "0.1",
        "Website": "https://draculatheme.com/alucard"
      }
    }
    EOF

    # Dracula icons (made for dark backgrounds; switch Theme to breeze if small icons are
    # too pale on cream). Breeze window decoration and Plasma style; the default Plasma
    # style follows the Alucard color scheme.
    cat > "$out/share/plasma/look-and-feel/Alucard/contents/defaults" << 'EOF'
    [kdeglobals][KDE]
    widgetStyle=Breeze

    [kdeglobals][General]
    ColorScheme=Alucard

    [kdeglobals][Icons]
    Theme=Dracula

    [kcminputrc][Mouse]
    cursorTheme=Dracula-cursors

    [plasmarc][Theme]
    name=default

    [kwinrc][org.kde.kdecoration2]
    library=org.kde.breeze
    theme=Breeze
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

  # Obsidian theme combining official Dracula (.theme-dark) and Alucard (.theme-light)
  # so Obsidian follows Plasma's automatic day/night switching when theme = "system".
  obsidianDraculaTheme = pkgs.runCommand "obsidian-dracula-theme" { } ''
    mkdir -p "$out"

    cat > "$out/manifest.json" << 'EOF'
    {
      "name": "Dracula",
      "version": "1.0.0",
      "minAppVersion": "1.0.0",
      "author": "Dracula / Alucard"
    }
    EOF

    cat > "$out/theme.css" << 'EOF'
    /* Dracula (dark) + Alucard (light) for Obsidian */

    .theme-dark {
      --accent-h: 265;
      --accent-s: 89%;
      --accent-l: 78%;

      --color-red-rgb: 255, 85, 85;
      --color-red: #ff5555;
      --color-orange-rgb: 255, 184, 108;
      --color-orange: #ffb86c;
      --color-yellow-rgb: 241, 250, 140;
      --color-yellow: #f1fa8c;
      --color-green-rgb: 80, 250, 123;
      --color-green: #50fa7b;
      --color-cyan-rgb: 139, 233, 253;
      --color-cyan: #8be9fd;
      --color-blue-rgb: 139, 233, 253;
      --color-blue: #8be9fd;
      --color-purple-rgb: 189, 147, 249;
      --color-purple: #bd93f9;
      --color-pink-rgb: 255, 121, 198;
      --color-pink: #ff79c6;

      --background-primary: #282a36;
      --background-primary-alt: #21222c;
      --background-secondary: #21222c;
      --background-secondary-alt: #191a21;
      --background-modifier-hover: rgba(68, 71, 90, 0.55);
      --background-modifier-active-hover: rgba(189, 147, 249, 0.18);
      --background-modifier-border: #44475a;
      --background-modifier-border-hover: #6272a4;
      --background-modifier-border-focus: #bd93f9;
      --background-modifier-form-field: #21222c;
      --background-modifier-error: #ff5555;
      --background-modifier-success: #50fa7b;

      --titlebar-background: #191a21;
      --titlebar-background-focused: #21222c;
      --ribbon-background: #191a21;
      --ribbon-background-collapsed: #282a36;

      --interactive-normal: #44475a;
      --interactive-hover: #50546b;
      --interactive-accent: #bd93f9;
      --interactive-accent-hover: #caa6fa;

      --text-normal: #f8f8f2;
      --text-muted: #b8bbd1;
      --text-faint: #6272a4;
      --text-on-accent: #282a36;
      --text-accent: #bd93f9;
      --text-accent-hover: #ff79c6;
      --text-selection: rgba(68, 71, 90, 0.85);
      --text-highlight-bg: rgba(241, 250, 140, 0.25);

      --h1-color: #bd93f9;
      --h2-color: #ff79c6;
      --h3-color: #8be9fd;
      --h4-color: #50fa7b;
      --h5-color: #ffb86c;
      --h6-color: #f1fa8c;

      --bold-color: #ffb86c;
      --italic-color: #f1fa8c;
      --link-color: #8be9fd;
      --link-color-hover: #a4ffff;
      --link-external-color: #bd93f9;
      --link-external-color-hover: #ff79c6;
      --link-unresolved-color: #ff5555;
      --blockquote-border-color: #bd93f9;
      --tag-color: #bd93f9;
      --tag-background: rgba(189, 147, 249, 0.14);
      --tag-background-hover: rgba(189, 147, 249, 0.25);

      --code-background: #21222c;
      --code-normal: #50fa7b;
      --code-comment: #6272a4;
      --code-function: #50fa7b;
      --code-important: #ffb86c;
      --code-keyword: #ff79c6;
      --code-operator: #ff79c6;
      --code-property: #8be9fd;
      --code-punctuation: #f8f8f2;
      --code-string: #f1fa8c;
      --code-tag: #ff79c6;
      --code-value: #bd93f9;
    }

    .theme-light {
      --accent-h: 252;
      --accent-s: 54%;
      --accent-l: 54%;

      --color-red-rgb: 203, 58, 42;
      --color-red: #cb3a2a;
      --color-orange-rgb: 163, 77, 20;
      --color-orange: #a34d14;
      --color-yellow-rgb: 132, 110, 21;
      --color-yellow: #846e15;
      --color-green-rgb: 20, 113, 10;
      --color-green: #14710a;
      --color-cyan-rgb: 3, 106, 150;
      --color-cyan: #036a96;
      --color-blue-rgb: 3, 106, 150;
      --color-blue: #036a96;
      --color-purple-rgb: 100, 74, 201;
      --color-purple: #644ac9;
      --color-pink-rgb: 163, 20, 77;
      --color-pink: #a3144d;

      --background-primary: #fffbeb;
      --background-primary-alt: #f5f0de;
      --background-secondary: #f5f0de;
      --background-secondary-alt: #ece6d2;
      --background-modifier-hover: rgba(207, 207, 222, 0.5);
      --background-modifier-active-hover: rgba(100, 74, 201, 0.14);
      --background-modifier-border: #dcd5bc;
      --background-modifier-border-hover: #b8b099;
      --background-modifier-border-focus: #644ac9;
      --background-modifier-form-field: #fffbeb;
      --background-modifier-error: #cb3a2a;
      --background-modifier-success: #14710a;

      --titlebar-background: #ece6d2;
      --titlebar-background-focused: #f5f0de;
      --ribbon-background: #ece6d2;
      --ribbon-background-collapsed: #fffbeb;

      --interactive-normal: #ece6d2;
      --interactive-hover: #dfd8c0;
      --interactive-accent: #644ac9;
      --interactive-accent-hover: #7862d0;

      --text-normal: #1f1f1f;
      --text-muted: #55513d;
      --text-faint: #6c664b;
      --text-on-accent: #fffbeb;
      --text-accent: #644ac9;
      --text-accent-hover: #a3144d;
      --text-selection: rgba(207, 207, 222, 0.85);
      --text-highlight-bg: rgba(132, 110, 21, 0.2);

      --h1-color: #644ac9;
      --h2-color: #a3144d;
      --h3-color: #036a96;
      --h4-color: #14710a;
      --h5-color: #a34d14;
      --h6-color: #846e15;

      --bold-color: #a34d14;
      --italic-color: #a3144d;
      --link-color: #036a96;
      --link-color-hover: #047fb4;
      --link-external-color: #644ac9;
      --link-external-color-hover: #a3144d;
      --link-unresolved-color: #cb3a2a;
      --blockquote-border-color: #644ac9;
      --tag-color: #644ac9;
      --tag-background: rgba(100, 74, 201, 0.12);
      --tag-background-hover: rgba(100, 74, 201, 0.22);

      --code-background: #f5f0de;
      --code-normal: #14710a;
      --code-comment: #6c664b;
      --code-function: #14710a;
      --code-important: #a34d14;
      --code-keyword: #a3144d;
      --code-operator: #a3144d;
      --code-property: #036a96;
      --code-punctuation: #1f1f1f;
      --code-string: #846e15;
      --code-tag: #a3144d;
      --code-value: #644ac9;
    }
    EOF
  '';

  configureObsidianTheme = pkgs.writeShellScript "configure-obsidian-theme" ''
    set -euo pipefail
    obsidian_cfg="$HOME/.config/obsidian/obsidian.json"
    [ -s "$obsidian_cfg" ] || exit 0
    if ! ${pkgs.jq}/bin/jq empty "$obsidian_cfg" 2>/dev/null; then
      echo "Skipping Obsidian theme setup: $obsidian_cfg is not strict JSON" >&2
      exit 0
    fi

    while IFS= read -r vault; do
      [ -n "$vault" ] && [ -d "$vault" ] || continue
      obs_dir="$vault/.obsidian"
      theme_dir="$obs_dir/themes/Dracula"
      mkdir -p "$theme_dir"
      install -m 0644 "${obsidianDraculaTheme}/manifest.json" "$theme_dir/manifest.json"
      install -m 0644 "${obsidianDraculaTheme}/theme.css" "$theme_dir/theme.css"

      appearance="$obs_dir/appearance.json"
      if [ ! -s "$appearance" ]; then
        printf '{}\n' > "$appearance"
      fi
      if ! ${pkgs.jq}/bin/jq empty "$appearance" 2>/dev/null; then
        echo "Skipping Obsidian appearance merge: $appearance is not strict JSON" >&2
        continue
      fi
      tmp="$(mktemp "$obs_dir/.appearance.json.XXXXXX")"
      if ${pkgs.jq}/bin/jq '. + {
        "theme": "system",
        "cssTheme": "Dracula"
      }' "$appearance" > "$tmp"; then
        mv "$tmp" "$appearance"
      else
        rm -f "$tmp"
      fi
    done < <(${pkgs.jq}/bin/jq -r '.vaults // {} | .[].path // empty' "$obsidian_cfg")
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
    alucardKdeTheme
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
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file kdeglobals --group KDE --key DefaultLightLookAndFeel Alucard
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file katerc --group "KTextEditor Renderer" --key "Auto Color Theme Selection" false
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file katerc --group "KTextEditor Renderer" --key "Color Theme" Dracula
  '';

  home.activation.configureVscodeTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${configureVscodeTheme}
  '';

  home.activation.configureObsidianTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${configureObsidianTheme}
  '';
}
