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
with lib; let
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

  ## Template inputs and the scheme registry.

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

  # config/theme/schemes.json is the one list; every selectable scheme needs at
  # least one canonical colors.toml, each file's mode has to match its tone, and
  # palette.nix has to link every tone that exists.
  testSchemeRegistryIsComplete = let
    reg = fromJSON (readFile "${dir}/config/theme/schemes.json");
    names = attrNames reg.schemes;
    toneFile = name: mode: "${dir}/config/theme/themes/${name}-${mode}.toml";
    tones = name: filter (mode: builtins.pathExists (toneFile name mode)) ["dark" "light"];
    c = presets.bare;
  in {
    expr = {
      missing = concatMap (name: optional (tones name == []) (toneFile name "dark")) names;
      modes =
        concatMap
        (name: map (mode: (fromTOML (readFile (toneFile name mode))).mode == mode) (tones name))
        names;
      links =
        concatMap
        (name: map (mode: c.home.stateLink ? "magi/theme/palettes/${name}-${mode}.json") (tones name))
        names;
    };
    expected = {
      missing = [];
      modes = map (_: true) (concatMap tones names);
      links = map (_: true) (concatMap tones names);
    };
  };
}
