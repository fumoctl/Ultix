{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  baseNoctalia = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
  # Expose libheif on Noctalia's own LD_LIBRARY_PATH so its dlopen("libheif.so.1")
  # loader decodes AVIF/HEIF wallpapers without polluting session LD_LIBRARY_PATH.
  noctaliaWithAvif = pkgs.symlinkJoin {
    name = "${baseNoctalia.name}-avif";
    paths = [ baseNoctalia ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/noctalia" \
        --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ pkgs.libheif ]}"
    '';
    meta = baseNoctalia.meta;
  };
in
{
  programs.noctalia = {
    enable = true;
    package = noctaliaWithAvif;
    systemd.enable = true;
    settings = {
      plugins = {
        auto_update = "all";
        enabled = [ "fumoctl/portal-screen-mirror" ];
        source = [
          {
            name = "official";
            kind = "git";
            location = "https://github.com/noctalia-dev/official-plugins";
          }
          {
            name = "community";
            kind = "git";
            location = "https://github.com/noctalia-dev/community-plugins";
          }
          {
            name = "fumoctl";
            kind = "git";
            location = "https://github.com/fumoctl/noctalia-plugins";
          }
        ];
      };

      shell = {
        avatar_path = "${config.home.homeDirectory}/.fumoctl.jpg";
        polkit_agent = true;
        show_location = false;
        launch_apps_as_systemd_services = true;
        umbriel_overview_type_to_launch_enabled = true;
        umbriel_overview_close_on_launch_enabled = true;
        umbriel_audio_provider_enabled = true;
        greeter_sync.auto_sync = true;

        session = {
          grid = true;
          grid_columns = 3;
          # Route all Noctalia suspend triggers (session menu, lockscreen, IPC,
          # and idle `lock_and_suspend`) through systemd `suspend-then-hibernate`.
          power.suspend = "systemctl suspend-then-hibernate";
          actions = [
            {
              action = "lock";
              shortcut = "1";
            }
            {
              action = "logout";
              shortcut = "2";
            }
            {
              action = "lock_and_suspend";
              shortcut = "3";
            }
            {
              action = "command";
              label = "Hibernate";
              glyph = "hibernate";
              command = "systemctl hibernate";
              shortcut = "4";
            }
            {
              action = "reboot";
              shortcut = "5";
            }
            {
              action = "shutdown";
              shortcut = "6";
              variant = "destructive";
            }
          ];
        };
      };

      location.auto_locate = true;

      brightness.enable_ddcutil = true;

      weather = {
        enabled = true;
        unit = "metric";
      };

      lockscreen = {
        dnd = true;
        blurred_desktop = false;
        blur_intensity = 0.5;
        tint_intensity = 0.3;
        tint_color = "surface";
      };

      lockscreen_widgets = {
        enabled = true;
        schema_version = 2;
        widget_order = [ "clock" ];
        widget.clock = {
          type = "clock";
          cx = 2560.0;
          cy = 720.0;
          placement_width = 5120.0;
          placement_height = 1440.0;
          box_width = 544.0;
          box_height = 304.0;
        };
      };

      hooks.started = [
        "${lib.getExe config.programs.noctalia.package} msg templates-apply"
        "${lib.getExe config.programs.noctalia.package} msg greeter-sync"
      ];

      wallpaper = {
        enabled = true;
        directory = "${config.home.homeDirectory}/Pictures/Wallpapers";
        automation = {
          enabled = true;
          interval_seconds = 300;
          order = "random";
          recursive = true;
          pause_on_fullscreen = true;
        };
      };
    };
  };
}
