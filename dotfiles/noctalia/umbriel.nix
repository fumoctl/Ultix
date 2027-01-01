{
  config,
  lib,
  pkgs,
  ...
}:

let
  umbrielBin = lib.getExe config.programs.umbriel.package;

  # Layout-aware Mod+Wheel helper: scrolls across windows/columns when the
  # focused workspace uses `scrolling`, and switches workspaces otherwise.
  umbrielWheelScroll = pkgs.writeShellScriptBin "scroll" ''
    case "$("${umbrielBin}" workspaces)"$'\n' in
      *" [scrolling] (focused)"$'\n'*)
        case "$1" in
          previous) exec "${umbrielBin}" msg window-focus-left ;;
          *) exec "${umbrielBin}" msg window-focus-right ;;
        esac
        ;;
      *)
        case "$1" in
          previous) exec "${umbrielBin}" msg workspace-previous ;;
          *) exec "${umbrielBin}" msg workspace-next ;;
        esac
        ;;
    esac
  '';
in
{
  # --- Umbriel Compositor ---
  # `umbriel.service` (installed by `programs.umbriel.enable` in system/desktop-env.nix)
  # exports the Wayland session environment and activates `graphical-session.target`,
  # which starts `noctalia.service` automatically. Do NOT add `"noctalia"` to
  # `general.autostart` or a duplicate shell instance will spawn.
  programs.umbriel = {
    enable = true;
    settings = {
      # Noctalia's built-in `umbriel` template renders dynamic theme colors into
      # `~/.config/umbriel/noctalia.toml`; keeping the entry as `"noctalia.toml"`
      # matches `apply.sh` so it leaves the read-only HM symlink untouched.
      include.optional.files = [ "noctalia.toml" ];

      general = {
        mod_key = "Super";
        xwayland = true;
        show_cheatsheet = false;
        autostart = [
          # shortcut: Umbriel focuses initial unnamed ws-1 before inserting named workspaces 1..9 (pushing ws-1 to 10), remove once fixed upstream
          "${umbrielBin} msg workspace-switch 1"
          "discord --start-minimized"
          "steam -silent"
        ];
      };

      environment = {
        QT_QPA_PLATFORMTHEME = "kde";
        XCURSOR_THEME = "Bibata-Modern-Ice";
        XCURSOR_SIZE = "24";
        _JAVA_AWT_WM_NONREPARENTING = "1";
      };

      input = {
        keyboard = {
          layout = "us";
          variant = "altgr-intl";
          options = "lv3:ralt_switch";
          numlock_toggle = true;
        };
        mouse.accel_profile = "flat";
        touchpad = {
          tap = true;
          natural_scroll = true;
        };
        cursor = {
          theme = "Bibata-Modern-Ice";
          size = 24;
        };
        focus = {
          follows_mouse = "sloppy";
          hover_raises = false;
        };
      };

      layout = {
        mode = "dwindle";
        gap = 10;
        extent_presets = [
          0.333
          0.5
          0.667
        ];
        dwindle = {
          preserve_split = true;
          new_toward_cursor = true;
        };
        scrolling.default_extent_fraction = 0.5;
      };

      # Persistent workspaces 1..9 on every output (never pruned or renumbered when empty)
      workspace = map (n: { name = toString n; }) (lib.range 1 9);

      # shortcut: KMS direct scanout of gamescope RADV buffers artifacts on Linux 7.3 / Mesa 26.3, re-enable once fixed upstream
      output."DP-2".direct_scanout = false;

      appearance = {
        prefer_no_csd = true;
        border_width = 2;
        corner_radius = 12;
        blur = {
          enabled = true;
          optimized = true;
          passes = 2;
          radius = 4;
        };
        shadow = {
          enabled = true;
          softness = 10;
        };
      };

      animation = {
        enabled = true;
        layers.enabled = false;
      };

      hot_corners.top_left = {
        enabled = true;
        delay_ms = 500;
        action = "overview-open";
      };

      window_rule = [
        {
          blur = true;
          vrr = "fullscreen";
        }
        {
          match.is_focused = false;
          opacity = 0.88;
        }
        {
          match.is_focused = true;
          opacity = 0.94;
        }
        {
          match.app_id = "^dev\\.noctalia\\.Noctalia$";
          default_floating = true;
          default_floating_size_px = {
            width = 1020;
            height = 900;
          };
        }
        {
          match.app_id = "^dev\\.noctalia\\.UmbrielSharePicker$";
          default_floating = true;
          default_floating_size_px = {
            width = 800;
            height = 600;
          };
        }
        {
          match.title = "^(Picture-in-Picture|Picture in picture)$";
          default_floating = true;
          default_maximize = false;
          default_position = {
            x = 20;
            y = 20;
            anchor = "bottom_right";
          };
        }
        {
          match.title = "^notificationtoasts_.+_desktop";
          default_position = {
            x = 0;
            y = 0;
            anchor = "bottom_right";
          };
          default_focused = false;
          default_pinned = true;
        }
        {
          match.app_id = "^org\\.freedesktop\\.impl\\.portal\\.desktop\\.kde$";
          default_floating = true;
        }
        {
          match.app_id = "^[Ww]indscribe$";
          default_floating = true;
          border_width = 0;
          blur = false;
          shadow = false;
          corner_radius = 0;
          opacity = 1.0;
        }
        {
          match.app_id = "^(mpv|rstream)$";
          blur = false;
          opacity = 1.0;
        }
        # Keep gamescope (whose Wayland backend clears app_id to "") and
        # Steam/Proton/Bottles/Wine apps opaque and unblurred so game frames are
        # not composited through Kawase blur.
        {
          match.app_id = "^(gamescope|steam_app_.*|steam_proton|.*\\.[Ee][Xx][Ee]|)$";
          blur = false;
          shadow = false;
          opacity = 1.0;
        }
        # gs-run opens gamescope tiled/windowed by default, so enable VRR whenever focused
        {
          match.app_id = "^(gamescope|)$";
          vrr = "always";
        }
      ];

      layer_rule = [
        {
          match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd|desktop-widget-[^\"]*)$";
          blur = true;
          blur_ignore_alpha = 0.5;
          blur_popups = true;
        }
        {
          match.namespace = "^noctalia-(notification|dock|panel|attached-panel|osd)$";
          blur_optimized = false;
        }
        {
          match.namespace = "^gtk-layer-shell$";
          blur = true;
        }
        {
          # Rofi (click-to-exit) maps a fullscreen transparent layer surface over windows,
          # so ignore alpha=0 pixels and disable wallpaper-only optimized blur.
          match.namespace = "^rofi$";
          blur = true;
          blur_ignore_alpha = 0.5;
          blur_optimized = false;
        }
      ];

      keybinds = {
        # Applications & session
        "Mod+Return" = {
          action = "spawn konsole";
          repeat = false;
        };
        "Mod+E" = {
          action = "spawn dolphin";
          repeat = false;
        };
        "Mod+B" = {
          action = "spawn brave --new-window";
          repeat = false;
        };
        "Mod+Q" = {
          action = "window-close";
          repeat = false;
        };
        "Mod+Shift+Ctrl+K" = {
          action = "window-kill";
          repeat = false;
        };
        "Mod+M" = {
          action = "session-quit";
          repeat = false;
        };
        "Mod+Slash" = {
          action = "cheatsheet-toggle";
          repeat = false;
        };
        "Mod+Shift+Escape" = {
          action = "shortcuts-inhibit-toggle";
          allow_when_inhibited = true;
          repeat = false;
        };

        # Window state & layout
        "Mod+F" = {
          action = "window-toggle-fullscreen";
          repeat = false;
        };
        "Mod+T" = {
          action = "window-toggle-floating";
          repeat = false;
        };
        "Mod+Shift+T" = {
          action = "window-focus-switch-floating";
          repeat = false;
        };
        "Mod+P" = {
          action = "window-toggle-pinned";
          repeat = false;
        };
        "Mod+J" = {
          action = "layout-toggle-split";
          repeat = false;
        };
        "Mod+Shift+Tab" = {
          action = "workspace-set-layout toggle dwindle scrolling";
          repeat = false;
        };
        "Mod+Alt+Tab" = {
          action = "overview-toggle";
          repeat = false;
        };

        # Noctalia Shell IPC controls
        "Mod+Space" = "spawn noctalia msg panel-toggle launcher";
        "Mod+V" = "spawn noctalia msg panel-toggle clipboard";
        "Mod+S" = "spawn noctalia msg panel-toggle control-center";
        "Mod+W" = {
          action = "spawn noctalia msg panel-toggle wallpaper";
          repeat = false;
        };
        "Mod+Shift+D" = {
          action = "spawn noctalia msg theme-mode-toggle";
          repeat = false;
        };
        "Mod+Comma" = "spawn noctalia msg settings-toggle";
        "Alt+Tab" = "spawn noctalia msg window-switcher hold";
        "Alt+Shift+Tab" = "spawn noctalia msg window-switcher hold reverse";

        # Screenshots & display mirroring
        "Mod+Shift+S" = {
          action = "spawn noctalia msg screenshot-fullscreen";
          repeat = false;
        };
        "Mod+Shift+Ctrl+S" = {
          action = "spawn noctalia msg screenshot-region";
          repeat = false;
        };
        "Mod+Shift+P" = {
          action = "spawn noctalia msg plugin fumoctl/portal-screen-mirror:mirror-service all toggle";
          repeat = false;
        };
        "Mod+Shift+Ctrl+P" = {
          action = "spawn noctalia msg plugin fumoctl/portal-screen-mirror:mirror-service all region";
          repeat = false;
        };
        "XF86Display" = {
          action = "spawn noctalia msg plugin fumoctl/portal-screen-mirror:mirror-service all toggle";
          repeat = false;
        };

        # Focus & directional movement
        "Mod+Left" = "window-focus-left";
        "Mod+Right" = "window-focus-right";
        "Mod+Up" = "window-focus-up";
        "Mod+Down" = "window-focus-down";
        "Mod+Shift+Left" = "window-move-left";
        "Mod+Shift+Right" = "window-move-right";
        "Mod+Shift+Up" = "window-move-up";
        "Mod+Shift+Down" = "window-move-down";

        # Layout-aware scroll: windows in `scrolling`, workspaces otherwise
        "Mod+WheelDown" = "spawn ${umbrielWheelScroll}/bin/scroll next window or workspace";
        "Mod+WheelUp" = "spawn ${umbrielWheelScroll}/bin/scroll previous window or workspace";

        # Media, audio & brightness (routed through Noctalia for OSDs)
        "XF86AudioRaiseVolume" = {
          action = "spawn noctalia msg volume-up";
          allow_when_locked = true;
        };
        "XF86AudioLowerVolume" = {
          action = "spawn noctalia msg volume-down";
          allow_when_locked = true;
        };
        "XF86AudioMute" = {
          action = "spawn noctalia msg volume-mute";
          allow_when_locked = true;
          repeat = false;
        };
        "XF86AudioMicMute" = {
          action = "spawn noctalia msg mic-mute";
          allow_when_locked = true;
          repeat = false;
        };
        "XF86AudioPlay" = {
          action = "spawn noctalia msg media toggle";
          allow_when_locked = true;
          repeat = false;
        };
        "XF86AudioNext" = {
          action = "spawn noctalia msg media next";
          allow_when_locked = true;
        };
        "XF86AudioPrev" = {
          action = "spawn noctalia msg media previous";
          allow_when_locked = true;
        };
        "XF86MonBrightnessUp" = {
          action = "spawn noctalia msg brightness-up";
          allow_when_locked = true;
        };
        "XF86MonBrightnessDown" = {
          action = "spawn noctalia msg brightness-down";
          allow_when_locked = true;
        };
      }
      // lib.mergeAttrsList (
        map (
          n:
          let
            ws = toString n;
          in
          {
            "Mod+${ws}" = "workspace-switch ${ws}";
            "Mod+Shift+${ws}" = "window-move-to-workspace ${ws}";
          }
        ) (lib.range 1 9)
      );
    };
  };
}
