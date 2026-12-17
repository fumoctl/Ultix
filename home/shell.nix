{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    inputs.bash-autosuggest.homeManagerModules.default
  ];
  home.packages = with pkgs; [
    # Default Konsole profile discovered via XDG_DATA_DIRS (keeps ~/.local/share/konsole
    # writable for Noctalia's `konsole` colorscheme template and GUI profile edits).
    (writeTextDir "share/konsole/Ultix.profile" ''
      [Appearance]
      ColorScheme=noctalia
      Font=Inconsolata Nerd Font,14,-1,5,700,0,0,0,1,0,0,0,0,0,0,1,Bold

      [General]
      Name=Ultix
      Parent=FALLBACK/
    '')
    btop
    eza
    bat
    fzf
  ];

  # Fastfetch configuration & randomized PNG logos (~/.config/fastfetch)
  xdg.configFile."fastfetch".source = ../dotfiles/fastfetch;

  # SSH client configuration with non-symlink 0600 permission safety.
  # Only github.com sets IdentitiesOnly; Host * leaves SSH_AUTH_SOCK (gpg-agent) usable.
  home.activation.sshConfig =
    let
      sshConfig = pkgs.writeText "ssh-config" ''
        Host github.com
            HostName github.com
            User git
            IdentityFile ~/.ssh/fumossh.key
            IdentitiesOnly yes

        Host *
            IdentityFile ~/.ssh/id_ed25519
      '';
    in
    lib.hm.dag.entryAfter [ "writeBoundary" "linkGeneration" ] ''
      mkdir -p -m 700 ~/.ssh && rm -f ~/.ssh/config_source && install -m 600 ${sshConfig} ~/.ssh/config
    '';

  # Git with commit signing
  programs.git = {
    enable = true;
    signing = {
      key = "35FAC098F119E8FA";
      signByDefault = true;
    };
    settings = {
      user = {
        name = "JuanU";
        email = "juanu@fumoctl.com";
      };
      init.defaultBranch = "main";
      pull.rebase = true;
    };
  };

  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
  };

  programs.bash = {
    enable = true;
    historyFile = "${config.xdg.stateHome}/bash/history";
    historyControl = [
      "ignoredups"
      "ignorespace"
    ];
    initExtra = ''
      [ -f "${config.sops.templates."shell-secrets.sh".path}" ] && source "${
        config.sops.templates."shell-secrets.sh".path
      }"

      # dpoggi-style prompt: user@host:cwd(branch○/*) » (plus exit code on failure)
      _ultix_prompt() {
        local rc=$?
        [[ $TERM == dumb ]] && { PS1='$ '; return; }
        local ucolor=32 pchar='»' err="" git_info="" dirty=0 oid="" line
        (( EUID == 0 )) && ucolor=31 pchar='#'
        (( rc != 0 )) && err="\[\033[31m\]''${rc} ↵ \[\033[0m\]"
        _ultix_branch=""
        if line=$(${lib.getExe pkgs.git} status --porcelain=v2 --branch --ignore-submodules=dirty 2>/dev/null); then
          while IFS= read -r l; do
            case "$l" in
              '# branch.oid '*) oid="''${l#'# branch.oid '}" ;;
              '# branch.head '*) _ultix_branch="''${l#'# branch.head '}" ;;
              '#'*|"") ;;
              *) dirty=1; break ;;
            esac
          done <<< "$line"
          [[ $_ultix_branch == "(detached)" ]] && _ultix_branch="''${oid:0:7}"
          if (( dirty )); then
            git_info='\[\033[33m\](''${_ultix_branch}\[\033[31m\]*\[\033[33m\])\[\033[0m\]'
          else
            git_info='\[\033[33m\](''${_ultix_branch}\[\033[32m\]○\[\033[33m\])\[\033[0m\]'
          fi
        fi
        PS1="''${err}\[\033[''${ucolor}m\]\u\[\033[0m\]@\[\033[36m\]\h\[\033[0m\]:\[\033[35m\]\w\[\033[0m\]''${git_info} \[\033[31m\]''${pchar}\[\033[0m\] "
        PS2='\[\033[31m\]\ \[\033[0m\]'
      }
      if [[ ";''${PROMPT_COMMAND:-};" != *";_ultix_prompt;"* ]]; then
        PROMPT_COMMAND="''${PROMPT_COMMAND:+''${PROMPT_COMMAND%;};}_ultix_prompt"
      fi
    '';
  };

  programs.readline = {
    enable = true;
    # HM wraps non-Control/Meta keys in double quotes in ~/.inputrc; "\t" binds Tab (\C-i),
    # whereas "TAB" would emit `"TAB": menu-complete` and bind the 3-char sequence T-A-B.
    bindings = {
      "\\t" = "menu-complete";
      "\\e[Z" = "menu-complete-backward";
    };
    variables = {
      show-all-if-ambiguous = true;
      menu-complete-display-prefix = true;
      colored-stats = true;
      colored-completion-prefix = true;
      mark-directories = true;
      visible-stats = true;
      completion-ignore-case = true;
    };
  };
}
