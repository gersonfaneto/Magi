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
  commonLisp = evalConfig [{modules.dev.common-lisp.enable = true;}];
  clSwank = lib.findFirst (p: (p.pname or "") == "cl-swank") null commonLisp.user.packages;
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

  testCommonLispXdgFollowsDev = {
    expr = commonLisp.modules.dev.common-lisp.xdg.enable;
    expected = commonLisp.modules.dev.xdg.enable;
  };

  testCommonLispPackagesEvaluate = {
    expr = lib.all (p: builtins.seq p.drvPath true) commonLisp.user.packages;
    expected = true;
  };

  # SBCL reads the system rc, which redirects to the live config tree under
  # XDG_CONFIG_HOME. ASDF must also see the packaged Swank source.
  testCommonLispXdgConfig = {
    expr = {
      rc = commonLisp.home.configLink."sbcl/rc" or null;
      swank =
        commonLisp.home.configFile."common-lisp/source-registry.conf.d/10-swank.conf".text
          or "";
      systemRc = commonLisp.environment.etc.sbclrc.text or "";
    };
    expected = {
      rc = commonLisp.magi.configDir + "/sbcl/rc";
      swank = ''
        (:tree "${clSwank}/share/slime/")
      '';
      systemRc = ''
        (require :asdf)
        (setf sb-ext:*userinit-pathname-function*
              (lambda () (uiop:xdg-config-home #P"sbcl/rc")))
      '';
    };
  };
}
