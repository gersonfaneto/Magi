# packages/cl-swank.nix --- SLIME's Swank server for editor REPL clients
#
# Conjure speaks Swank, not SLIME's Emacs protocol. SLIME's repository ships a
# standalone `swank.asd`, so only the source and a small launcher are needed.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  writeShellApplication,
  coreutils,
  sbcl,
  ...
}: let
  version = "2.32";
  src = fetchFromGitHub {
    owner = "slime";
    repo = "slime";
    tag = "v${version}";
    hash = "sha256-z/N1m2dfL1wU7lGUiMeqX2lEgnAmW/miFvNlv4lqEuM=";
  };

  swankServer = writeShellApplication {
    name = "swank-server";
    runtimeInputs = [
      coreutils
      sbcl
    ];
    text = ''
      port="''${1:-4005}"
      if ! [[ "$port" =~ ^[0-9]+$ ]]; then
        echo "swank-server: port must be a number" >&2
        exit 2
      fi

      root="$(dirname "$(dirname "$(readlink -f "$0")")")"
      export CL_SOURCE_REGISTRY="$root/share/slime//"

      exec sbcl --noinform --non-interactive \
        --eval '(require :asdf)' \
        --eval '(asdf:load-system :swank)' \
        --eval "(swank:create-server :port $port :interface \"127.0.0.1\" :dont-close t)" \
        --eval '(loop (sleep 60))'
    '';
  };
in
  stdenvNoCC.mkDerivation {
    pname = "cl-swank";
    inherit version src;

    dontBuild = true;

    installPhase = ''
      mkdir -p "$out/share/slime" "$out/bin"
      cp -R ./. "$out/share/slime/"
      install -Dm755 ${swankServer}/bin/swank-server "$out/bin/swank-server"
    '';

    meta = {
      description = "SLIME's Swank server and launcher for Common Lisp REPLs";
      homepage = "https://github.com/slime/slime";
      license = lib.licenses.publicDomain;
      mainProgram = "swank-server";
    };
  }
