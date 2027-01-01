{
  programs.noctalia.settings = {
    bar.default = {
      capsule_group = [ ];
      start = [
        "media"
        "audio_visualizer"
        "workspaces"
        "spacer_2"
        "active_window"
      ];
      center = [
        "clock"
        "date"
      ];
      end = [
        "tray"
        "notifications"
        "clipboard"
        "network"
        "bluetooth"
        "volume"
        "brightness"
        "battery"
        "quick_menu"
      ];
      font_family = "Inconsolata LGC";
      font_weight = 500;
      margin_edge = 5;
      margin_ends = 10;
      padding = 10;
    };

    widget = {
      active_window = {
        capsule = true;
        font_scale = 1.25;
        icon_size = 20;
        max_length = 800;
      };
      audio_visualizer = {
        scale = 1.4;
        width = 60;
      };
      media = {
        hide_artist = true;
        hide_when_no_media = true;
        max_length = 800;
        min_length = 0;
        scale = 1.1;
      };
      network = {
        scale = 1.1;
        show_label = false;
      };
      spacer_2.type = "spacer";
      quick_menu = {
        type = "custom_button";
        glyph = "brand-zhihu";
        tooltip = "Theme, Wallpaper & Mirror";
        scale = 1.25;
      };
      volume = {
        font_scale = 1.15;
        glyph = "volume";
        scale = 1.1;
      };
      battery.scale = 1.1;
      brightness = {
        font_scale = 1.15;
        scale = 1.1;
      };
      clipboard.scale = 1.1;
      notifications.scale = 1.1;
      tray.scale = 1.1;
      workspaces = {
        font_scale = 1.1;
        hide_when_empty = true;
        scale = 1.3;
      };
      clock.scale = 1.1;
      date.scale = 1.1;
    };
  };
}
