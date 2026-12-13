# modules/dev/php.nix --- https://www.php.net/
#
# PHP is the language of the web whether I like it or not, and Composer is the
# one part of its ecosystem that is genuinely pleasant. Keep the interpreter,
# the usual quality-of-life tooling and an LSP around for when a project drags
# me back in.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  devCfg = config.modules.dev;
  cfg = devCfg.php;

  # buildEnv layers extra extensions on top of the defaults the package
  # already carries, so only pay for it when something was actually added.
  php =
    if cfg.extensions == []
    then cfg.package
    else
      cfg.package.buildEnv {
        extensions = {
          enabled,
          all,
          ...
        }:
          enabled
          ++ map (
            name:
              all.${name}
                or (throw "modules.dev.php.extensions: unknown PHP extension '${name}'")
          )
          cfg.extensions;
      };
in {
  options.modules.dev.php = {
    enable = mkBoolOpt false;
    xdg.enable = mkBoolOpt devCfg.xdg.enable;

    package = mkOpt' types.package pkgs.php ''
      The PHP package to install, e.g. `pkgs.php83` or `pkgs.php84`.
    '';

    extensions = mkOpt' (types.listOf types.str) [] ''
      Extra PHP extensions to enable by name, e.g. `[ "xdebug" "imagick" ]`.
      They are resolved against the selected package's `extensions` set.
    '';
  };

  config = mkMerge [
    (mkIf cfg.enable {
      user.packages = [
        php
        php.packages.composer
        php.packages.php-cs-fixer
        php.packages.php-codesniffer
        php.packages.psalm
        pkgs.intelephense
        pkgs.phpstan
        pkgs.psysh
      ];
    })

    (mkIf cfg.xdg.enable {
      environment.variables = {
        COMPOSER_HOME = "$XDG_CONFIG_HOME/composer";
        COMPOSER_CACHE_DIR = "$XDG_CACHE_HOME/composer";
        PATH = ["$XDG_CONFIG_HOME/composer/vendor/bin"];
      };
    })
  ];
}
