{ pkgs, lib, ... }:

{
  # Kitty terminal
  programs.kitty = {
    enable = true;
    font = {
      name = "JetBrains Mono";
      size = 11;
    };
    settings = {
      # Performance
      repaint_delay = 10;
      input_delay = 3;
      sync_to_monitor = "yes";
      
      # Appearance
      background_opacity = "0.95";
      window_padding_width = 8;
      confirm_os_window_close = 0;

      # Cursor
      cursor_shape = "beam";
      cursor_blink_interval = 0;

      # URLs
      url_style = "curly";
      open_url_with = "default";

      # Scrollback
      scrollback_lines = 10000;

      # Mouse & Clipboard
      copy_on_select = "no";
      clipboard_control = "write-clipboard write-primary no-append";
      strip_trailing_spaces = "smart";

      # Tab bar
      tab_bar_style = "powerline";
      tab_powerline_style = "slanted";

      # Bell
      enable_audio_bell = "no";
      visual_bell_duration = 0;
    };
    keybindings = {
      # Tab management
      "ctrl+shift+t" = "new_tab";
      "ctrl+shift+w" = "close_tab";
      "ctrl+shift+right" = "next_tab";
      "ctrl+shift+left" = "previous_tab";
      
      # Font size
      "ctrl+shift+equal" = "change_font_size all +1.0";
      "ctrl+shift+minus" = "change_font_size all -1.0";
      "ctrl+shift+0" = "change_font_size all 0";
      
      # Clipboard
      "ctrl+shift+c" = "copy_to_clipboard";
      "ctrl+shift+v" = "paste_from_clipboard";
    };
  };

  # Register Ctrl+Alt+T as Kitty's global launch shortcut in KDE Plasma 6
  # (native kglobalaccel desktop-entry mechanism, same as Dolphin's Meta+E).
  xdg.dataFile."kglobalaccel/kitty.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=kitty
    GenericName=Terminal emulator
    Comment=Fast, feature-rich, GPU based terminal
    Exec=kitty
    Icon=kitty
    Categories=System;TerminalEmulator;
    StartupNotify=true
    X-KDE-Shortcuts=Ctrl+Alt+T
  '';

  # Set Kitty as KDE's default terminal (konsole is excluded in modules/system/desktop.nix).
  # Written via kwriteconfig6 rather than xdg.configFile so Plasma can keep mutating kdeglobals.
  home.activation.configureKdeTerminal = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file kdeglobals --group General --key TerminalApplication kitty
    run ${pkgs.kdePackages.kconfig}/bin/kwriteconfig6 --file kdeglobals --group General --key TerminalService kitty.desktop
  '';
}
