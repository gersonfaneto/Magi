# packages/vicinae-gnome-extension.nix -- Vicinae's GNOME Shell companion
{
  lib,
  stdenvNoCC,
  fetchurl,
  glib,
  unzip,
  ...
}: let
  version = "1.8.2";
  uuid = "vicinae@dagimg-dot";
  extensionDir = "share/gnome-shell/extensions/${uuid}";
in
  stdenvNoCC.mkDerivation {
    pname = "vicinae-gnome-extension";
    inherit version;

    src = fetchurl {
      url = "https://github.com/vicinaehq/gnome-extension/releases/download/v${version}/vicinae%40dagimg-dot.shell-extension-v${version}.zip";
      hash = "sha256-dorB6blZ8HwpyLzloav1o0SWxWlgEF906Lk5X/+jWyQ=";
    };

    # The zip holds several top-level files, so stdenv's unpacker would fail
    # looking for a single directory; installPhase unpacks it itself.
    dontUnpack = true;

    nativeBuildInputs = [
      glib
      unzip
    ];

    installPhase = ''
      runHook preInstall
      mkdir -p $out/${extensionDir}
      unzip -q $src -d $out/${extensionDir}
      glib-compile-schemas $out/${extensionDir}/schemas
      runHook postInstall
    '';

    meta = {
      description = "GNOME Shell extension for the Vicinae launcher";
      homepage = "https://github.com/vicinaehq/gnome-extension";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
    };
  }
