# packages/quicklisp.nix --- bootstrap a per-user Quicklisp installation
#
# Only the installer is packaged. Quicklisp's dists and clients are mutable and
# fetched after installation, so they must not live in the Nix store.
{
  lib,
  fetchurl,
  writeShellApplication,
  coreutils,
  sbcl,
  ...
}: let
  installer = fetchurl {
    url = "https://beta.quicklisp.org/quicklisp.lisp";
    hash = "sha256-SnpcKuvgcWQXBHhUJnOX4kpE0MzglhJ0EenOnM/rLBc=";
  };
in
  (writeShellApplication {
    name = "quicklisp-bootstrap";
    runtimeInputs = [
      coreutils
      sbcl
    ];
    text = ''
      data_home="''${XDG_DATA_HOME:-$HOME/.local/share}"
      home="$data_home/common-lisp/quicklisp"

      if [ -f "$home/setup.lisp" ]; then
        echo "Quicklisp is already installed at $home" >&2
        exit 0
      fi

      mkdir -p "$(dirname "$home")"
      exec sbcl --noinform --non-interactive \
        --load ${installer} \
        --eval "(quicklisp-quickstart:install :path \"$home/\")"
    '';
  }).overrideAttrs {
    meta = {
      description = "Bootstrap a user-local Quicklisp installation";
      homepage = "https://www.quicklisp.org/";
      license = lib.licenses.publicDomain;
      mainProgram = "quicklisp-bootstrap";
    };
  }
