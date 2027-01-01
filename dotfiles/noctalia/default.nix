{ inputs, ... }:

{
  imports = [
    inputs.noctalia.homeModules.default
    inputs.portal-screen-mirror.homeManagerModules.default
    inputs.umbriel.homeModules.default
    ./shell.nix
    ./bar.nix
    ./theme.nix
    ./hyde.nix
    ./umbriel.nix
  ];

  programs.portal-screen-mirror.enable = true;

  home.file.".fumoctl.jpg".source = ../.fumoctl.jpg;
}
