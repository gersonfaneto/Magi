# test/nixos/modules/dev.nix --- tests for modules/dev/
#
# Every language module carries an xdg.enable option that defaults to
# modules.dev.xdg.enable. The defaults are read here because a typo in one of
# them only shows up when something forces the option, and today nothing does.
{
  evalConfig,
  lib,
  ...
}: let
  lua = evalConfig [{modules.dev.lua.enable = true;}];
  php = evalConfig [{modules.dev.php.enable = true;}];
  # Forces the buildEnv path, so a bad extension name fails the eval.
  phpWithExtensions = evalConfig [
    {
      modules.dev.php = {
        enable = true;
        extensions = ["xdebug"];
      };
    }
  ];
in {
  testLuaXdgFollowsDev = {
    expr = lua.modules.dev.lua.xdg.enable;
    expected = lua.modules.dev.xdg.enable;
  };

  # modules.dev.xdg.enable follows the global switch, which is on by default.
  testDevXdgDefaultsToGlobal = {
    expr = {
      dev = lua.modules.dev.xdg.enable;
      global = lua.modules.xdg.enable;
    };
    expected = {
      dev = true;
      global = true;
    };
  };

  testPhpXdgFollowsDev = {
    expr = php.modules.dev.php.xdg.enable;
    expected = php.modules.dev.xdg.enable;
  };

  testPhpPackagesEvaluate = {
    expr = lib.all (p: builtins.seq p.drvPath true) phpWithExtensions.user.packages;
    expected = true;
  };
}
