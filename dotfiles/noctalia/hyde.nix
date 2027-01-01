{
  config,
  lib,
  pkgs,
  ...
}:

let
  noctaliaBin = lib.getExe config.programs.noctalia.package;
  rofiBin = lib.getExe pkgs.rofi;

  # Each entry maps to `./palettes/<name>.json` and `../Wallpapers/HyDE/<name>/`.
  hydeThemes = [
    {
      name = "Catppuccin Mocha";
      mode = "dark";
    }
    {
      name = "Catppuccin Latte";
      mode = "light";
    }
    {
      name = "Rosé Pine";
      mode = "dark";
    }
    {
      name = "Tokyo Night";
      mode = "dark";
    }
    {
      name = "Material Sakura";
      mode = "light";
    }
    {
      name = "Graphite Mono";
      mode = "dark";
    }
    {
      name = "Decay Green";
      mode = "dark";
    }
    {
      name = "Edge Runner";
      mode = "dark";
    }
    {
      name = "Frosted Glass";
      mode = "light";
    }
    {
      name = "Gruvbox Retro";
      mode = "dark";
    }
    {
      name = "Synth Wave";
      mode = "dark";
    }
    {
      name = "Nordic Blue";
      mode = "dark";
    }
  ];

  themesSpecJson = pkgs.writeText "hyde-themes-spec.json" (builtins.toJSON hydeThemes);

  hydeThumbBuilder = pkgs.writeText "build-hyde-thumbs.py" ''
    import json, pathlib, subprocess, sys

    spec_path, repo_hyde_walls, out_dir = (
        sys.argv[1],
        pathlib.Path(sys.argv[2]),
        pathlib.Path(sys.argv[3]),
    )
    specs = json.loads(pathlib.Path(spec_path).read_text(encoding="utf-8"))
    IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".avif", ".gif", ".bmp", ".jxl"}

    (out_dir / "thumbs").mkdir(parents=True)
    rows = []

    for spec in specs:
        name, mode = spec["name"], spec["mode"]
        wall_dir = repo_hyde_walls / name
        assert wall_dir.is_dir(), f"Missing repo wallpapers dir: {wall_dir}"
        walls = sorted(
            [p for p in wall_dir.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXTS],
            key=lambda p: p.name.lower(),
        )
        assert walls, f"No wallpapers found in {wall_dir}"

        # Prefer a static image for the picker thumbnail & lead wallpaper when available
        lead = next((w for w in walls if w.suffix.lower() != ".gif"), walls[0])
        thumb_path = out_dir / "thumbs" / f"{name}.png"
        subprocess.run(
            [
                "magick",
                f"{lead}[0]",
                "-auto-orient",
                "-filter",
                "Lanczos",
                "-resize",
                "480x270^",
                "-gravity",
                "center",
                "-extent",
                "480x270",
                "+repage",
                "-strip",
                str(thumb_path),
            ],
            check=True,
        )
        rows.append((mode, name, thumb_path, lead.name))

    lines = [f"{mode}\t{name}\t{thumb_path}\t{lead_name}" for mode, name, thumb_path, lead_name in rows]
    (out_dir / "themes.tsv").write_text("\n".join(lines) + "\n", encoding="utf-8")
  '';

  hydeThemesBundle =
    pkgs.runCommandLocal "hyde-themes-bundle"
      {
        nativeBuildInputs = [
          pkgs.imagemagick
          pkgs.python3
        ];
      }
      ''
        python3 ${hydeThumbBuilder} ${themesSpecJson} ${../Wallpapers/HyDE} "$out"
      '';

  rofiGridTheme = pkgs.writeText "noctalia-theme-picker.rasi" ''
    configuration {
        modi: "dmenu";
        show-icons: true;
        font: "Inconsolata LGC 11";
    }

    * {
        bg: #1a1b26e6;
        bg-alt: #24283bf0;
        fg: #c0caf5;
        fg-muted: #9aa5ce;
        accent: #7aa2f7;
        accent-fg: #16161e;
        border-col: #353d57;
    }

    window {
        width: 1120px;
        border: 2px;
        border-color: @border-col;
        border-radius: 16px;
        background-color: @bg;
        padding: 18px;
    }

    mainbox {
        background-color: transparent;
        spacing: 14px;
        children: [ inputbar, listview ];
    }

    inputbar {
        background-color: @bg-alt;
        border-radius: 10px;
        padding: 10px 14px;
        spacing: 10px;
        children: [ prompt, entry ];
    }

    prompt {
        background-color: transparent;
        text-color: @accent;
    }

    entry {
        background-color: transparent;
        text-color: @fg;
        placeholder: "Search themes...";
        placeholder-color: @fg-muted;
    }

    listview {
        background-color: transparent;
        columns: 4;
        lines: 3;
        spacing: 12px;
        cycle: true;
        fixed-height: false;
        flow: horizontal;
    }

    element {
        orientation: vertical;
        background-color: @bg-alt;
        border: 2px;
        border-color: transparent;
        border-radius: 12px;
        padding: 10px;
        spacing: 8px;
    }

    element selected.normal {
        background-color: @accent;
        border-color: @accent;
    }

    element-icon {
        background-color: transparent;
        size: 140px;
        horizontal-align: 0.5;
    }

    element-text {
        background-color: transparent;
        text-color: @fg;
        horizontal-align: 0.5;
    }

    element-text selected.normal {
        text-color: @accent-fg;
    }
  '';

  themePicker = pkgs.writeShellScriptBin "noctalia-theme-picker" ''
    set -euo pipefail
    rofi_bin="''${NOCTALIA_ROFI_BIN:-${rofiBin}}"
    noctalia_bin="''${NOCTALIA_BIN:-${noctaliaBin}}"
    manifest="${hydeThemesBundle}/themes.tsv"
    wall_root="''${HOME}/Pictures/Wallpapers"
    colors_rasi="''${XDG_CONFIG_HOME:-$HOME/.config}/rofi/noctalia.rasi"

    theme_args=(-theme "${rofiGridTheme}")
    if [ -r "$colors_rasi" ]; then
      # Append rendered Noctalia palette overrides so the picker matches live dark/light theme
      merged_rasi="$(mktemp --suffix=.rasi)"
      trap 'rm -f "$merged_rasi"' EXIT
      cat "${rofiGridTheme}" "$colors_rasi" > "$merged_rasi"
      theme_args=(-theme "$merged_rasi")
    fi

    choice="$(
      while IFS=$'\t' read -r mode name thumb lead; do
        printf '%s [%s]\0icon\x1f%s\n' "$name" "$mode" "$thumb"
      done < "$manifest" | "$rofi_bin" -dmenu -i -show-icons -p "Theme" "''${theme_args[@]}" || true
    )"
    [ -n "$choice" ] || exit 0

    selected_name="''${choice% \[*}"
    matched=0
    while IFS=$'\t' read -r mode name thumb lead; do
      if [ "$name" = "$selected_name" ]; then
        matched=1
        "$noctalia_bin" msg theme-mode-set "$mode"
        "$noctalia_bin" msg color-scheme-set custom "$name"
        "$noctalia_bin" msg config-set wallpaper.directory "\"$wall_root/HyDE/$name\""
        if [ -n "$lead" ] && [ -e "$wall_root/HyDE/$name/$lead" ]; then
          "$noctalia_bin" msg wallpaper-set "$wall_root/HyDE/$name/$lead"
        else
          "$noctalia_bin" msg wallpaper-random
        fi
        "$noctalia_bin" msg greeter-sync || true
        break
      fi
    done < "$manifest"
    [ "$matched" -eq 1 ]
  '';

  rofiMenuTheme = pkgs.writeText "noctalia-quick-menu.rasi" ''
    configuration {
        modi: "dmenu";
        show-icons: false;
        font: "Inconsolata LGC 11";
    }

    * {
        bg: #1a1b26e6;
        bg-alt: #24283bf0;
        fg: #c0caf5;
        fg-muted: #9aa5ce;
        accent: #7aa2f7;
        accent-fg: #16161e;
        border-col: #353d57;
    }

    window {
        location: northeast;
        anchor: northeast;
        x-offset: 12px;
        y-offset: 8px;
        width: 260px;
        border: 2px;
        border-color: @border-col;
        border-radius: 14px;
        background-color: @bg;
        padding: 10px;
    }

    mainbox {
        background-color: transparent;
        children: [ listview ];
    }

    listview {
        background-color: transparent;
        columns: 1;
        lines: 4;
        spacing: 6px;
        cycle: true;
        fixed-height: false;
    }

    element {
        background-color: @bg-alt;
        border-radius: 8px;
        padding: 9px 12px;
    }

    element selected.normal {
        background-color: @accent;
    }

    element-text {
        background-color: transparent;
        text-color: @fg;
    }

    element-text selected.normal {
        text-color: @accent-fg;
    }
  '';

  quickMenu = pkgs.writeShellScriptBin "noctalia-quick-menu" ''
    set -euo pipefail
    rofi_bin="''${NOCTALIA_ROFI_BIN:-${rofiBin}}"
    noctalia_bin="''${NOCTALIA_BIN:-${noctaliaBin}}"
    theme_picker_bin="''${NOCTALIA_THEME_PICKER_BIN:-${lib.getExe themePicker}}"
    colors_rasi="''${XDG_CONFIG_HOME:-$HOME/.config}/rofi/noctalia.rasi"

    theme_args=(-theme "${rofiMenuTheme}")
    if [ -r "$colors_rasi" ]; then
      merged_rasi="$(mktemp --suffix=.rasi)"
      trap 'rm -f "$merged_rasi"' EXIT
      cat "${rofiMenuTheme}" "$colors_rasi" > "$merged_rasi"
      theme_args=(-theme "$merged_rasi")
    fi

    choice="$(
      printf '%s\n' \
        "HyDE Theme" \
        "Wallpaper" \
        "Toggle Light / Dark" \
        "Screen Mirror" | "$rofi_bin" -dmenu -i -p "Quick Menu" "''${theme_args[@]}" || true
    )"
    case "$choice" in
      "HyDE Theme") exec "$theme_picker_bin" ;;
      "Wallpaper") exec "$noctalia_bin" msg panel-toggle wallpaper ;;
      "Toggle Light / Dark") exec "$noctalia_bin" msg theme-mode-toggle ;;
      "Screen Mirror") exec "$noctalia_bin" msg panel-toggle fumoctl/portal-screen-mirror:controls ;;
      "") exit 0 ;;
      *) exit 1 ;;
    esac
  '';
in
{
  home.packages = [
    pkgs.rofi
    themePicker
    quickMenu
  ];

  home.file."Pictures/Wallpapers".source = ../Wallpapers;

  # Link directly via xdg.configFile: noctalia's `customPalettes` calls `isString`
  # before `isStorePath`, turning `"${./palettes}/..."` into a text file containing the path.
  xdg.configFile = lib.listToAttrs (
    map (
      t:
      lib.nameValuePair "noctalia/palettes/${t.name}.json" {
        source = "${./palettes}/${t.name}.json";
      }
    ) hydeThemes
  );

  systemd.user.services.noctalia.Unit.X-Restart-Triggers = map (
    t: "${config.xdg.configFile."noctalia/palettes/${t.name}.json".source}"
  ) hydeThemes;

  programs.noctalia.settings.widget.quick_menu.actions.left = "exec ${lib.getExe quickMenu}";

  programs.umbriel.settings.keybinds."Mod+Shift+W" = {
    action = "spawn ${lib.getExe themePicker}";
    repeat = false;
  };
}
