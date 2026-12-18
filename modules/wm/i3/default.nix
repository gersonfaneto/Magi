## modules/wm/i3/default.nix
#
# GLYPH: i3 on X11 (config/i3) with its Python/GTK islands (config/glyph),
# picom, dunst, rofi, conky and stalonetray. Vendored from
# https://github.com/AlejandroTenorioC/VoidX11dots, whose install.sh assumes an
# Arch/CachyOS system; this module is the NixOS equivalent.
#
# The vendored scripts call `glyph-python` instead of `python3`, so they can
# import Gtk, Gst, cairo, i3ipc and Xlib from a wrapped interpreter.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  python = pkgs.python3.withPackages (ps:
    with ps; [
      pygobject3
      pycairo
      i3ipc
      python-xlib
    ]);

  gstPlugins = with pkgs.gst_all_1; [
    gstreamer
    gst-plugins-base
    gst-plugins-good
    gst-plugins-bad
    gst-plugins-ugly
    gst-libav
  ];

  # GdkPixbuf loaders (PNG, JPEG, SVG through librsvg) as a cache file the
  # wrapper can point at; gdk-pixbuf doesn't ship one ready-made.
  gdkPixbufLoaders = pkgs.runCommand "gdk-pixbuf-loaders.cache" {} ''
    GDK_PIXBUF_MODULE_FILE=$out \
      ${pkgs.gdk-pixbuf}/bin/gdk-pixbuf-query-loaders \
      $(find ${pkgs.gdk-pixbuf}/lib/gdk-pixbuf-2.0 ${pkgs.librsvg}/lib/gdk-pixbuf-2.0 \
          -name '*.so' 2>/dev/null)
  '';

  # A python3 that can import everything the vendored scripts need, without
  # editing every shebang.
  glyphPython = pkgs.writeShellScriptBin "glyph-python" ''
    export GI_TYPELIB_PATH="${
      makeSearchPath "lib/girepository-1.0" ([
          pkgs.glib
          pkgs.gtk3
          pkgs.gdk-pixbuf
          pkgs.pango
          pkgs.harfbuzz
          pkgs.at-spi2-core
          pkgs.cairo
          pkgs.fontconfig
          pkgs.freetype
          pkgs.graphene
        ]
        ++ gstPlugins)
    }''${GI_TYPELIB_PATH:+:$GI_TYPELIB_PATH}"
    export GDK_PIXBUF_MODULE_FILE="${gdkPixbufLoaders}"
    export GST_PLUGIN_SYSTEM_PATH_1_0="${makeSearchPath "lib/gstreamer-1.0" gstPlugins}"
    export GST_PLUGIN_SCANNER="${pkgs.gst_all_1.gstreamer}/libexec/gstreamer-1.0/gst-plugin-scanner"
    export GST_PLUGIN_SCANNER_1_0="${pkgs.gst_all_1.gstreamer}/libexec/gstreamer-1.0/gst-plugin-scanner"
    # wait-compositor.py and mouse-resize.py load libX11 by soname through ctypes.
    export LD_LIBRARY_PATH="${makeSearchPath "lib" [pkgs.xorg.libX11]}"''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    exec ${python}/bin/python3 "$@"
  '';
in {
  config = mkIf (config.modules.wm.desktop == "i3") (mkMerge [
    ## The X11 session.
    {
      services.xserver.enable = true;
      services.xserver.windowManager.i3.enable = true;

      # ly is a TUI login manager: it starts the X server and the i3 session
      # from /run/current-system/sw/share/xsessions.
      services.displayManager.ly.enable = true;
      services.displayManager.defaultSession = "i3";

      # i3lock authenticates through PAM; without this it can't unlock.
      security.pam.services.i3lock = {};

      # The emoji modi needs colour emoji glyphs to render its list.
      fonts.packages = [pkgs.noto-fonts-color-emoji];

      # `magi wm play-sound` spawns this; bare `play` can be gotools' instead.
      magi.info.audio.player = "${pkgs.sox}/bin/play";

      # The GLYPH panels and scripts drive the power profile through this.
      services.power-profiles-daemon.enable = true;

      # rofi loads its `calc` and `emoji` modi as plugins from a search path,
      # not from PATH.
      environment.sessionVariables.ROFI_PLUGIN_PATH = makeSearchPath "lib/rofi" [
        pkgs.rofi-calc
        pkgs.rofi-emoji
      ];

      environment.systemPackages = [glyphPython] ++ (with pkgs; [
        # i3 session
        picom
        dunst
        rofi
        rofi-calc
        rofi-emoji
        conky
        stalonetray
        feh
        i3lock-color
        xss-lock
        dex
        autotiling
        polkit_gnome

        # X11 utilities the configs shell out to
        xorg.xrandr
        xorg.xrdb
        xorg.xset
        xorg.xsetroot
        xorg.setxkbmap
        xorg.xdpyinfo
        xorg.xinput
        xorg.xkill
        xdotool
        xcape
        xcolor
        arandr
        yad
        libnotify

        # Tray, network, bluetooth, clipboard
        network-manager-applet
        blueman
        clipmenu
        xclip

        # Audio, music, power, display
        cava
        playerctl
        pamixer
        pavucontrol
        brightnessctl
        gammastep

        # Screenshots, recording, wallpaper conversion
        flameshot
        maim
        slop
        imagemagick
        ffmpeg
        ffmpegthumbnailer

        # Terminals, files, themes
        kitty
        alacritty
        thunar
        adw-gtk3
        papirus-icon-theme

        # Misc the scripts assume
        jq
        curl
        xdg-user-dirs
        xdg-utils
        btop
        sox
      ]);
    }

    ## Dotfiles: the whole trees are linked live, so Prefs (Super+I) can
    ## rewrite prefs.json/prefs.conf/wallpaper in the checkout without a
    ## rebuild.
    {
      home.configLink = {
        "i3" = "${config.magi.configDir}/i3";
        "glyph" = "${config.magi.configDir}/glyph";
        "picom" = "${config.magi.configDir}/picom";
        "dunst" = "${config.magi.configDir}/dunst";
        "rofi" = "${config.magi.configDir}/rofi";
        "conky" = "${config.magi.configDir}/conky";
        "kitty" = "${config.magi.configDir}/kitty";
        # Only the static settings: theme.py's apptheme writes gtk.css here at
        # runtime, so the directory itself must stay writable.
        "gtk-3.0/settings.ini" = "${config.magi.configDir}/gtk-3.0/settings.ini";
        "gtk-4.0/settings.ini" = "${config.magi.configDir}/gtk-4.0/settings.ini";
      };

      home.link = {
        ".xprofile" = "${config.magi.configDir}/x11/.xprofile";
        ".Xresources" = "${config.magi.configDir}/x11/.Xresources";
        ".gtkrc-2.0" = "${config.magi.configDir}/x11/.gtkrc-2.0";
        # libXcursor always searches ~/.icons, whatever XDG_DATA_DIRS says.
        ".icons/glyph-dot" = "${config.magi.dir}/assets/icons/glyph-dot";
      };

      home.dataLink = {
        "fonts/glyph" = "${config.magi.dir}/assets/fonts/glyph";
        "fonts/weathericons" = "${config.magi.dir}/assets/fonts/weathericons";
        "icons/glyph-dot" = "${config.magi.dir}/assets/icons/glyph-dot";
      };

      # The polkit agent lives in libexec, not on PATH; the i3 config calls it
      # by name through this shim.
      home.file.".local/bin/polkit-gnome-authentication-agent-1" = {
        text = ''
          #!/bin/sh
          exec ${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1 "$@"
        '';
        executable = true;
      };

      # The theme module owns fonts/cursor/icon names and the palette
      # templates; point them at GLYPH's choices unless a host overrides.
      modules.wm.theme.fonts = {
        mono = mkDefault "Space Mono";
        sans = mkDefault "Space Grotesk";
      };
      modules.wm.theme.cursor = {
        name = mkDefault "glyph-dot";
        size = mkDefault 24;
      };
    }
  ]);
}
