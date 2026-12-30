{
  self,
  lib,
  config,
  ...
}:
with lib;
with self.lib;
let
  cfg = config.modules.apps.term;
in {
  options.modules.apps.term = {
    default = mkOpt types.str "xterm";
  };

  config = mkMerge [
    {
      environment.sessionVariables.TERMINAL = cfg.default;
      home.configFile."xdg-terminals.list".text = "${cfg.default}.desktop\n";
    }

    (mkIf config.modules.desktop.enable {
      modules.desktop.keybindings.terminal = {
        name = "Terminal";
        command = cfg.default;
        binding = "<Super>Return";
      };
    })
  ];
}
