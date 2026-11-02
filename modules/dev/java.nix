# modules/dev/java.nix --- https://www.java.com/
#
# The JVM is a marvel of engineering wrapped in a language that makes me
# appreciate Kotlin. Still, it runs everywhere, and the ecosystem is impossible
# to ignore, so keep the JDK and its build tools around.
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
  cfg = devCfg.java;

  # nixpkgs' gradle/maven/ant wrappers only --set-default JAVA_HOME, so they
  # fall back to the default jdk (21) unless the variable is already in the
  # environment. Force them onto the configured SDK instead.
  gradle = pkgs.writeShellScriptBin "gradle" ''
    export JAVA_HOME="${cfg.jdk.home}"
    exec "${pkgs.gradle}/bin/gradle" "$@"
  '';

  maven = pkgs.writeShellScriptBin "maven" ''
    export JAVA_HOME="${cfg.jdk.home}"
    exec "${pkgs.maven}/bin/mvn" "$@"
  '';

  ant = pkgs.writeShellScriptBin "ant" ''
    export JAVA_HOME="${cfg.jdk.home}"
    exec "${pkgs.ant}/bin/ant" "$@"
  '';
in {
  options.modules.dev.java = {
    enable = mkBoolOpt false;
    xdg.enable = mkBoolOpt devCfg.xdg.enable;

    jdk = mkOpt' types.package pkgs.jdk ''
      The JDK package to install. Override this to pick a specific SDK
      version, e.g. `pkgs.jdk17` or `pkgs.jdk25`.
    '';
  };

  config = mkMerge [
    (mkIf cfg.enable {
      user.packages = with pkgs; [
        cfg.jdk
        maven
        gradle
        ant
        jdt-language-server
        google-java-format
      ];

      # Keep Maven, Gradle and friends on the same SDK the module installs.
      environment.variables.JAVA_HOME = "${cfg.jdk.home}";

      # config/nvim/after/lsp/jdtls.lua loads the debug adapter from this path.
      environment.etc."java-debug/com.microsoft.java.debug.plugin.jar".source = pkgs.fetchurl {
        url = "https://repo1.maven.org/maven2/com/microsoft/java/com.microsoft.java.debug.plugin/0.53.1/com.microsoft.java.debug.plugin-0.53.1.jar";
        hash = "sha256-T0d41FKmoGZVNvQ85OMkA6JL5lkzNrgNyFoyKRKFniQ=";
      };
    })

    (mkIf cfg.xdg.enable {
      environment.variables = {
        _JAVA_OPTIONS = "-Djava.util.prefs.userRoot=$XDG_CONFIG_HOME/java";
        GRADLE_USER_HOME = "$XDG_DATA_HOME/gradle";
        MAVEN_OPTS = "-Dmaven.repo.local=$XDG_DATA_HOME/maven/repository";
      };
    })
  ];
}
