{
  config,
  lib,
  pkgs,
  ...
}:

let
  konsoleColorScheme = ./konsole.colorscheme;

  braveThemeTemplate = pkgs.writeText "noctalia-brave-theme.json" ''
    { "BrowserThemeColor": "{{colors.surface.default.hex}}" }
  '';

  # Write in place (preserving inode & ownership) so Chromium's inotify watch on
  # /etc/brave/policies/managed/ live-reloads Brave's chrome color immediately.
  braveThemeSync = pkgs.writeShellScript "noctalia-brave-sync" ''
    set -euo pipefail
    rendered="''${1:-''${XDG_STATE_HOME:-$HOME/.local/state}/noctalia/brave-theme.json}"
    policy="''${BRAVE_THEME_POLICY:-/etc/brave/policies/managed/noctalia-theme.json}"
    [ -f "$rendered" ] && [ -w "$policy" ] || exit 0
    ${pkgs.diffutils}/bin/cmp -s "$rendered" "$policy" && exit 0
    ${pkgs.coreutils}/bin/cat "$rendered" > "$policy"
  '';

  vscodiumThemeTemplate = pkgs.writeText "noctalia-vscodium-theme.json" ''
    {
      "mode": "{{mode}}",
      "surface": "{{colors.surface.default.hex}}",
      "primary": "{{colors.primary.default.hex}}"
    }
  '';

  # Match Noctalia's resolved mode/surface/primary to the closest installed
  # `beardedbear.beardedtheme` theme (in CIE Lab) paired with Catppuccin icons.
  vscodiumThemeSync = pkgs.writeScript "noctalia-vscodium-sync" ''
    #!${lib.getExe pkgs.python3}
    import json
    import os
    import pathlib
    import sys
    import tempfile

    CATPPUCCIN_DARK_ICONS = {
        "catppuccin-mocha": "#1e1e2e",
        "catppuccin-macchiato": "#24273a",
        "catppuccin-frappe": "#303446",
    }

    def hex_to_rgb(h):
        h = h.lstrip("#")[:6]
        return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))

    def rel_lum(h):
        def lin(c):
            return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        r, g, b = hex_to_rgb(h)
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)

    def hex_to_lab(h):
        r, g, b = hex_to_rgb(h)
        def lin(c):
            return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        rl, gl, bl = lin(r), lin(g), lin(b)
        x = (0.4124564 * rl + 0.3575761 * gl + 0.1804375 * bl) / 0.95047
        y = (0.2126729 * rl + 0.7151522 * gl + 0.0721750 * bl) / 1.00000
        z = (0.0193339 * rl + 0.1191920 * gl + 0.9503041 * bl) / 1.08883
        def f(t):
            return t ** (1 / 3) if t > 0.008856 else (7.787 * t) + (16 / 116)
        fx, fy, fz = f(x), f(y), f(z)
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))

    def lab_dist(h1, h2):
        l1, a1, b1 = hex_to_lab(h1)
        l2, a2, b2 = hex_to_lab(h2)
        return (l1 - l2) ** 2 + (a1 - a2) ** 2 + (b1 - b2) ** 2

    def load_bearded_themes():
        ext_root = pathlib.Path(
            os.environ.get("VSCODIUM_EXTENSIONS_DIR") or (pathlib.Path.home() / ".vscode-oss/extensions")
        )
        exts = sorted(ext_root.glob("beardedbear.beardedtheme-*"))
        if not exts:
            return {"dark": [], "light": []}
        ext = exts[-1]
        pkg_path = ext / "package.json"
        if not pkg_path.is_file():
            return {"dark": [], "light": []}
        pkg = json.loads(pkg_path.read_text(encoding="utf-8"))
        out = {"dark": [], "light": []}
        for t in pkg.get("contributes", {}).get("themes", []):
            tp = ext / t.get("path", "")
            if not tp.is_file():
                continue
            colors = json.loads(tp.read_text(encoding="utf-8")).get("colors", {})
            bg = (colors.get("editor.background") or "")[:7]
            acc = (
                colors.get("button.background")
                or colors.get("activityBarBadge.background")
                or colors.get("focusBorder")
                or colors.get("textLink.foreground")
                or ""
            )[:7]
            if len(bg) == 7 and bg.startswith("#") and len(acc) == 7 and acc.startswith("#"):
                bucket = "light" if rel_lum(bg) >= 0.45 else "dark"
                out[bucket].append((t["label"], bg, acc))
        return out

    state_home = pathlib.Path(os.environ.get("XDG_STATE_HOME") or (pathlib.Path.home() / ".local/state"))
    theme_file = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else (state_home / "noctalia/vscodium-theme.json")
    settings_path = pathlib.Path(
        os.environ.get("VSCODIUM_SETTINGS")
        or (pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or (pathlib.Path.home() / ".config")) / "VSCodium/User/settings.json")
    )

    if not theme_file.is_file() or not settings_path.is_file():
        sys.exit(0)

    theme = json.loads(theme_file.read_text(encoding="utf-8"))
    mode = "light" if str(theme.get("mode", "dark")).lower() == "light" else "dark"
    surface = str(theme["surface"])
    primary = str(theme["primary"])

    candidates = load_bearded_themes().get(mode, [])
    if not candidates:
        sys.exit(0)

    best_theme = min(
        candidates,
        key=lambda item: 1.5 * lab_dist(surface, item[1]) + 1.0 * lab_dist(primary, item[2]),
    )[0]
    icon_theme = (
        "catppuccin-latte"
        if mode == "light"
        else min(CATPPUCCIN_DARK_ICONS, key=lambda k: lab_dist(surface, CATPPUCCIN_DARK_ICONS[k]))
    )

    data = json.loads(settings_path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        sys.exit("VSCodium settings.json is not a JSON object")

    desired = {
        "workbench.colorTheme": best_theme,
        "workbench.iconTheme": icon_theme,
    }
    if all(data.get(k) == v for k, v in desired.items()):
        sys.exit(0)

    data.update(desired)
    mode_bits = settings_path.stat().st_mode & 0o777
    fd, tmp_name = tempfile.mkstemp(dir=settings_path.parent, prefix=".settings.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=4, ensure_ascii=False)
            fh.write("\n")
        os.chmod(tmp_name, mode_bits)
        os.replace(tmp_name, settings_path)
    except Exception:
        pathlib.Path(tmp_name).unlink(missing_ok=True)
        raise
  '';

  konsoleThemeHook = pkgs.writeShellScript "noctalia-konsole-hook" ''
    set -euo pipefail
    PATH="''${PATH:+$PATH:}${
      lib.makeBinPath (
        with pkgs;
        [
          coreutils
          diffutils
          gawk
          gnugrep
          gnused
          procps
        ]
      )
    }"
    output="''${XDG_DATA_HOME:-$HOME/.local/share}/konsole/noctalia.colorscheme"
    backup="''${output}.general.bak"
    extract_general() {
      awk '/^\[General\]$/{f=1; print; next} /^\[/{f=0} f' "$1"
    }

    case "''${1:-}" in
      pre)
        rm -f "$backup"
        if [ -f "$output" ] && grep -qxF '[General]' "$output"; then
          if [ "$(extract_general "$output")" != "$(extract_general "${konsoleColorScheme}")" ]; then
            cp -f "$output" "$backup"
          fi
        fi
        ;;
      post)
        [ -f "$output" ] || exit 1
        changed=1
        if [ -f "$backup" ]; then
          general="$(extract_general "$backup")"
          if ! printf '%s\n' "$general" | grep -q '^Description='; then
            general="$general"$'\nDescription=Noctalia'
          fi
          sed -i --follow-symlinks '/^\[General\]$/,$ d' "$output"
          printf '%s\n' "$general" >> "$output"
          if cmp -s "$output" "$backup"; then
            changed=0
          fi
          rm -f "$backup"
        fi

        if [ "$changed" -eq 1 ]; then
          # Konsole caches .colorscheme files by name in ColorSchemeManager and on NixOS runs
          # under `.konsole-wrappe` (15-char comm of `.konsole-wrapped`), so push live xterm
          # OSC 10/11/4 sequences straight to every Konsole child PTY for instant updates.
          osc_seq="$(
            awk -F= '
              /^\[.*\]$/ { sec = substr($0, 2, length($0) - 2); next }
              /^Color=[0-9]+,[0-9]+,[0-9]+$/ {
                split($2, c, ",")
                hex = sprintf("#%02x%02x%02x", c[1], c[2], c[3])
                if (sec == "Foreground") printf "\033]10;%s\007", hex
                else if (sec == "Background") printf "\033]11;%s\007", hex
                else if (sec ~ /^Color[0-7]$/) printf "\033]4;%d;%s\007", substr(sec, 6) + 0, hex
                else if (sec ~ /^Color[0-7]Intense$/) printf "\033]4;%d;%s\007", substr(sec, 6, 1) + 8, hex
              }
            ' "$output"
          )"
          if [ -n "$osc_seq" ]; then
            uid="$(id -u)"
            ttys=()
            for kpid in $(pgrep -u "$uid" -x '(konsole|\.konsole-wrappe)' 2>/dev/null || true); do
              for child in $(pgrep -u "$uid" -P "$kpid" 2>/dev/null || true); do
                tty="$(ps -o tty= -p "$child" 2>/dev/null | tr -d ' ' || true)"
                case "$tty" in
                  pts/*) ttys+=("/dev/$tty") ;;
                esac
              done
            done
            if [ "''${#ttys[@]}" -gt 0 ]; then
              mapfile -t unique_ttys < <(printf '%s\n' "''${ttys[@]}" | sort -u)
              for tty_path in "''${unique_ttys[@]}"; do
                [ -w "$tty_path" ] && printf '%s' "$osc_seq" >> "$tty_path" 2>/dev/null || true
              done
            fi
          fi
        fi
        ;;
    esac
  '';
in
{
  # Runtime deps for Noctalia's theming hooks:
  # - adw-gtk3: the GTK theme the template's apply.sh looks up and syncs
  #   (adw-gtk3 / adw-gtk3-dark depending on light/dark mode)
  # - glib: provides `gsettings`, used by the GTK apply hook to set
  #   org.gnome.desktop.interface gtk-theme / color-scheme
  home.packages = with pkgs; [
    adw-gtk3
    glib
    kdePackages.qt6ct
  ];

  # GTK theming: use adw-gtk3-dark (matches theme.mode = "dark") so Noctalia's
  # generated CSS applies on top, and give the shell an icon theme (Noctalia
  # resolves app icons through GTK's icon-theme support).
  gtk = {
    enable = true;
    theme.name = "adw-gtk3-dark";
    iconTheme = {
      name = "breeze";
      package = pkgs.kdePackages.breeze-icons;
    };
  };

  qt = {
    enable = true;
    platformTheme.name = "kde"; # Uses native KDE theming/KColorScheme
  };

  # Home Manager's qt module writes systemd.user.sessionVariables.QT_PLUGIN_PATH
  # to ~/.config/environment.d/10-home-manager.conf with only the HM user
  # profile, overriding NixOS's profileRelativeSessionVariables in the systemd
  # user manager. Include /run/current-system/sw so Dolphin discovers
  # system-wide KF6 plugins (Ark's extract/compress/DnD plugins, kio-extras,
  # thumbnailers, Breeze, etc.).
  systemd.user.sessionVariables =
    let
      qtVersions = [
        pkgs.qt5
        pkgs.qt6
      ];
      mkQtPaths =
        attr:
        lib.concatStringsSep ":" (
          lib.concatMap (qt: [
            "${config.home.profileDirectory}/${qt.qtbase.${attr}}"
            "/run/current-system/sw/${qt.qtbase.${attr}}"
          ]) qtVersions
        );
    in
    {
      QT_PLUGIN_PATH = lib.mkForce (mkQtPaths "qtPluginPrefix");
      QML2_IMPORT_PATH = lib.mkForce (mkQtPaths "qtQmlPrefix");
    };

  home.sessionVariables = {
    QT_QPA_PLATFORMTHEME = "kde";
  };

  # Cursor theme: Bibata Modern Ice. HM's pointerCursor module installs the
  # package, links it into ~/.icons & $XDG_DATA_HOME/icons, exports
  # XCURSOR_THEME/XCURSOR_SIZE, and fills gtk.cursorTheme for GTK apps.
  home.pointerCursor = {
    enable = true;
    package = pkgs.bibata-cursors;
    name = "Bibata-Modern-Ice";
    size = 24;
    gtk.enable = true;
  };

  programs.noctalia.settings.theme = {
    builtin = "Tokyo-Night";
    templates = {
      builtin_ids = [
        "gtk3"
        "gtk4"
        "kcolorscheme"
        "umbriel"
      ];
      # Local user templates instead of `community_ids`: Noctalia fetches community
      # templates once at startup and misses fresh autologin boots before Wi-Fi.
      user = {
        brave = {
          input_path = "${braveThemeTemplate}";
          output_path = "$XDG_STATE_HOME/noctalia/brave-theme.json";
          post_hook = "${braveThemeSync}";
        };
        konsole = {
          input_path = "${konsoleColorScheme}";
          output_path = "$XDG_DATA_HOME/konsole/noctalia.colorscheme";
          pre_hook = "${konsoleThemeHook} pre";
          post_hook = "${konsoleThemeHook} post";
        };
        rofi = {
          input_path = "${./rofi-colors.rasi}";
          output_path = "$XDG_CONFIG_HOME/rofi/noctalia.rasi";
        };
        vscodium = {
          input_path = "${vscodiumThemeTemplate}";
          output_path = "$XDG_STATE_HOME/noctalia/vscodium-theme.json";
          post_hook = "${vscodiumThemeSync}";
        };
      };
    };
  };
}
