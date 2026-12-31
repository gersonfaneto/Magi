#!/usr/bin/env janet
# Inspect and change the desktop palette.
#
# SYNOPSIS:
#   theme apply
#   theme render
#   theme bg [light|dark]
#   theme apps on|off
#
# DESCRIPTION:
#   One palette bundle drives foot, highlight, tmux, fzf and the zsh shell
#   (prompt, dircolors, syntax highlighting and autosuggestions). The minimal
#   theme has dark and light bundles built from config/theme/themes.
#
#   bg toggles the tone and mirrors it to GNOME's color-scheme, which the
#   Control Center style toggle also drives back into the palette. apps
#   toggles the GTK app theme, and the desktop session runs apply at login.
#   All of them go through the same renderer, so no consumer can be left on a
#   different palette.
#
#   ARGS is the subcommand and its arguments: bg takes light or dark, apps
#   takes on or off, apply renders the active bundle and render re-renders the
#   manifest from current.json. Everything else takes no arguments.
#
# ARGUMENTS:
#   * ARGS @theme-arg

(use magi)

(defcmd theme [_ & args]
  (if (empty? args)
    (usage)
    (let [argv @["python3" (path :config "theme" "scripts" "theme.py") ;args]]
      (def code (os/execute argv :p))
      (unless (zero? code) (exit code)))))
