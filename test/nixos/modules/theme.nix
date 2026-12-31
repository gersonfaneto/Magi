# test/nixos/modules/theme.nix --- tests for modules/theme.nix
#
# The module owns the font sets, the cursor/icon names and the manifest the
# theme renderer (config/theme/scripts/theme.py) reads. The manifest points at
# live templates, which pure eval can't open, so the on-disk checks read them
# off the snapshot DIR stands in for.
{
  evalConfig,
  presets,
  lib,
  pkgs,
  dir,
  ...
}:
with lib;
let
  # The theme module no longer rides on a desktop; anything can ask for it.
  theme = modules: evalConfig modules;

  # Every real host with a desktop, plus the template-bearing apps no host
  # happens to run right now.
  configs =
    filter (c: c.modules.desktop.enable) (attrValues presets.hosts)
    ++ [
      (theme [
        {
          modules.shell.tmux.enable = true;
          modules.apps.term.foot.enable = true;
          modules.apps.browsers.firefox.enable = true;
        }
      ])
    ];
  inputs = unique (
    concatMap
    (
      c:
        map (p: dir + removePrefix c.magi.dir p) (
          catAttrs "input_path" (attrValues c.modules.theme.files)
        )
    )
    configs
  );
in {
  ## The manifest.

  # Nothing registers a template unless its module is enabled, so no manifest
  # is written either.
  testNoManifestWithoutTemplates = {
    expr = presets.bare.home.stateLink ? "magi/theme/templates.json";
    expected = false;
  };

  # A host that runs the full desktop gets one.
  testHostWithTemplatesGetsAManifest = {
    expr = presets.hosts.melchior.home.stateLink ? "magi/theme/templates.json";
    expected = true;
  };

  # apptheme.py rethemes GTK through gsettings and posts its notice through
  # gdbus; dconf alone doesn't install either binary.
  testGlibProvidesGSettings = {
    expr = any (p: (p.pname or "") == "glib") presets.bare.environment.systemPackages;
    expected = true;
  };

  testThemeAppliesAtLogin = let
    on = theme [{modules.desktop.enable = true;}];
    svc = on.systemd.user.services.magi-theme-apply;
  in {
    expr = {
      service = on.systemd.user.services ? magi-theme-apply;
      target = svc.wantedBy or [];
      command = svc.serviceConfig.ExecStart;
      headless = presets.bare.systemd.user.services ? magi-theme-apply;
    };
    expected = {
      service = true;
      target = ["graphical-session.target"];
      command = "${on.magi.bin} theme apply";
      headless = false;
    };
  };

  # Control Center only writes color-scheme, so a desktop user service watches
  # that key and syncs it back into the Magi palette.
  testThemeWatchesGnomeStyle = let
    on = theme [{modules.desktop.enable = true;}];
    svc = on.systemd.user.services.magi-theme-watch;
  in {
    expr = {
      service = on.systemd.user.services ? magi-theme-watch;
      target = svc.wantedBy or [];
      after = svc.after or [];
      command = hasInfix "theme/scripts/gnome_watch.py" svc.serviceConfig.ExecStart;
      throughMagi = hasPrefix "${on.magi.bin} exec " svc.serviceConfig.ExecStart;
      restart = svc.serviceConfig.Restart or null;
      glib = any (p: (p.pname or "") == "glib") (svc.path or []);
      schema = hasInfix "gsettings-desktop-schemas" (svc.environment.GSETTINGS_SCHEMA_DIR or "");
      headless = presets.bare.systemd.user.services ? magi-theme-watch;
    };
    expected = {
      service = true;
      target = ["graphical-session.target"];
      after = ["graphical-session.target" "magi-theme-apply.service"];
      command = true;
      throughMagi = true;
      restart = "always";
      glib = true;
      schema = true;
      headless = false;
    };
  };

  # The cursor and icon names the session exports come from the theme options.
  testCursorAndIconsReachTheSession = let
    c = presets.bare;
  in {
    expr = {
      cursor = c.environment.sessionVariables.XCURSOR_THEME;
      size = c.environment.sessionVariables.XCURSOR_SIZE;
      dconf =
        any
        (db: (db.settings."org/gnome/desktop/interface".cursor-theme or null) == "WhiteSur-cursors")
        c.programs.dconf.profiles.user.databases;
    };
    expected = {
      cursor = "WhiteSur-cursors";
      size = "32";
      dconf = true;
    };
  };

  # GNOME interface fonts follow the theme options, not stock Adwaita names.
  testFontsReachGnome = let
    c = theme [
      {
        modules.theme.fonts.sans = "Test Sans";
        modules.theme.fonts.mono = "Test Mono";
      }
    ];
    settings = map (db: db.settings or {}) c.programs.dconf.profiles.user.databases;
    has = group: key: value:
      any (db: (db.${group}.${key} or null) == value) settings;
  in {
    expr = {
      font = has "org/gnome/desktop/interface" "font-name" "Test Sans 11";
      document = has "org/gnome/desktop/interface" "document-font-name" "Test Sans 12";
      monospace = has "org/gnome/desktop/interface" "monospace-font-name" "Test Mono 11";
      titlebar = has "org/gnome/desktop/wm/preferences" "titlebar-font" "Test Sans Bold 11";
    };
    expected = {
      font = true;
      document = true;
      monospace = true;
      titlebar = true;
    };
  };

  # bat's base16 theme emits terminal ANSI colours, so it follows the palette
  # without a generated theme or a cache rebuild.
  testBatUsesTerminalPalette = let
    c = theme [{modules.shell.zsh.enable = true;}];
  in {
    expr = c.home.configFile."bat/config".text;
    expected = "--theme=base16\n";
  };

  testFzfTarget = let
    c = theme [{modules.shell.zsh.enable = true;}];
  in {
    expr = c.modules.theme.files.fzf.output_path;
    expected = "${c.home.configDir}/fzf/theme.opts";
  };

  # The shell reads the same bundle as the rest of the desktop: prompt,
  # dircolors, fast-syntax-highlighting and autosuggestions.
  testZshTargets = let
    c = theme [{modules.shell.zsh.enable = true;}];
  in {
    expr = {
      p10k = c.modules.theme.files."zsh-p10k".output_path;
      dircolors = c.modules.theme.files."zsh-dircolors".output_path;
      syntax = c.modules.theme.files."zsh-syntax-highlighting".output_path;
      autosuggest = c.modules.theme.files."zsh-autosuggestions".output_path;
    };
    expected = {
      p10k = "${c.home.configDir}/zsh/theme.p10k.zsh";
      dircolors = "${c.home.configDir}/zsh/dircolors.theme";
      syntax = "${c.home.configDir}/zsh/theme.fsh.zsh";
      autosuggest = "${c.home.configDir}/zsh/theme.autosuggest.zsh";
    };
  };

  testTmuxTarget = let
    c = theme [{modules.shell.tmux.enable = true;}];
  in {
    expr = {
      output = c.modules.theme.files.tmux.output_path;
      sourced = hasInfix "tmux/theme.conf" c.environment.etc."tmux.conf".text;
    };
    expected = {
      output = "${c.home.configDir}/tmux/theme.conf";
      sourced = true;
    };
  };

  # Generated config belongs in XDG directories, never in the live checkout.
  testTargetsStayOutOfCheckout = let
    c = theme [
      {
        modules.shell.zsh.enable = true;
        modules.shell.tmux.enable = true;
      }
    ];
  in {
    expr = filter (f: hasPrefix c.magi.dir f.output_path) (attrValues c.modules.theme.files);
    expected = [];
  };

  testManifestMatchesFiles = let
    c = theme [
      {
        modules.theme.files.example = {
          input_path = "${dir}/config/theme/qtct.template.conf";
          output_path = "/out";
          pre_hook = "true";
        };
      }
    ];
    manifest = filter (f: f.name == "example") (fromJSON (readFile c.home.stateLink."magi/theme/templates.json"));
  in {
    expr = manifest;
    expected = [
      {
        name = "example";
        input_path = "${dir}/config/theme/qtct.template.conf";
        output_path = "/out";
        pre_hook = "true";
        post_hook = "";
      }
    ];
  };

  ## Font sets: `packages` replaces the defaults, `extraPackages` adds to them.

  testExtraPackagesAppend = {
    expr = let
      base = presets.bare.fonts.packages;
      c = theme [{modules.theme.fonts.extraPackages = [pkgs.hello];}];
    in {
      keepsDefaults = all (p: elem p c.fonts.packages) base;
      addsExtra = elem pkgs.hello c.fonts.packages;
      emptyByDefault = presets.bare.modules.theme.fonts.extraPackages;
    };
    expected = {
      keepsDefaults = true;
      addsExtra = true;
      emptyByDefault = [];
    };
  };

  testPackagesReplaceDefaults = {
    expr = let
      c = theme [
        {
          modules.theme.fonts.packages = [pkgs.hello];
        }
      ];
    in {
      # The theme option itself is replaced ...
      theme = c.modules.theme.fonts.packages;
      # ... and the system set follows it (plus nixpkgs' own
      # enableGhostscriptFonts additions).
      systemHasHello = elem pkgs.hello c.fonts.packages;
      systemDropsDefaultFira = elem pkgs.fira c.fonts.packages;
    };
    expected = {
      theme = [pkgs.hello];
      systemHasHello = true;
      systemDropsDefaultFira = false;
    };
  };

  ## Terminal font: `terminal` rides `mono` unless overridden.

  testTerminalFontDefaultsToMono = {
    expr = (evalConfig []).magi.info.theme.fonts.terminal;
    expected = {
      name = "JetBrainsMono Nerd Font";
      size = 13;
    };
  };

  testTerminalFontOverrides = {
    expr = map (m: (theme m).magi.info.theme.fonts.terminal) [
      [{modules.theme.fonts.mono = "Foo";}]
      [{modules.theme.fonts.terminal.name = "Bar";}]
      [{modules.theme.fonts.terminal.size = 14;}]
    ];
    expected = [
      {
        name = "Foo";
        size = 13;
      }
      {
        name = "Bar";
        size = 13;
      }
      {
        name = "JetBrainsMono Nerd Font";
        size = 14;
      }
    ];
  };

  testFootFontFollowsTerminalFont = {
    expr = let
      c = theme [
        {
          modules.apps.term.foot.enable = true;
          modules.theme.fonts.terminal.name = "Bar";
          modules.theme.fonts.terminal.size = 14;
        }
      ];
    in
      hasInfix "font=Bar:size=14" c.home.configFile."foot/foot.ini".text;
    expected = true;
  };

  ## Template inputs and the minimal palette.

  # The renderer fails on a missing input instead of skipping it, and it can't
  # be handed a font, so no template may ask for one -- fonts come from Nix.
  testEveryTemplateInputExistsAndAsksForNoFont = {
    expr = rec {
      missing = filter (p: !(builtins.pathExists p)) inputs;
      fonts = filter (p: hasInfix "theme.fonts" (readFile p)) (subtractLists missing inputs);
    };
    expected = {
      missing = [];
      fonts = [];
    };
  };

  # The single minimal theme has both tones; each file's mode has to match its
  # tone, and the module has to link both palette bundles.
  testMinimalPaletteIsComplete = let
    tones = ["dark" "light"];
    toneFile = mode: "${dir}/config/theme/themes/minimal-${mode}.toml";
    c = presets.bare;
  in {
    expr = {
      missing = filter (mode: !(builtins.pathExists (toneFile mode))) tones;
      modes = map (mode: (fromTOML (readFile (toneFile mode))).mode == mode) tones;
      links = map (mode: c.home.stateLink ? "magi/theme/palettes/${mode}.json") tones;
    };
    expected = {
      missing = [];
      modes = map (_: true) tones;
      links = map (_: true) tones;
    };
  };
}
