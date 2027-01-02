{
  description = "Ultix: Modular host-separated NixOS Stable configuration with Umbriel, Noctalia, and Impermanence";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lsfg-vk = {
      url = "github:Daaboulex/lsfg-vk-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-alien = {
      url = "github:thiagokokada/nix-alien";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    windscribe-nix = {
      url = "github:fumoctl/windscribe-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    portal-screen-mirror = {
      url = "github:fumoctl/portal-screen-mirror";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rstream = {
      url = "github:fumoctl/RStream-App/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    bash-autosuggest = {
      url = "github:fumoctl/bash-autosuggest";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    umbriel.url = "github:noctalia-dev/umbriel/cachix";
    noctalia-greeter.url = "github:noctalia-dev/noctalia-greeter";
    quadlet-nix.url = "github:mirkolenz/quadlet-nix/v1";
  };

  nixConfig = {
    extra-substituters = [
      "https://cache.nixos.org"
      "https://noctalia.cachix.org"
      "https://umbriel.cachix.org"
      "https://nyx-cache.chaotic.cx"
    ];
    extra-trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "umbriel.cachix.org-1:JfNq/2yg2S6D6z4Z2dVSZrZlDPQTKtexB6GAVLD98nw="
      "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
    ];
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      disko,
      chaotic,
      ...
    }@inputs:
    let
      system = "x86_64-linux";

      mkHost =
        hostModule:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs; };
          modules = [
            disko.nixosModules.disko
            home-manager.nixosModules.home-manager
            chaotic.nixosModules.nyx-cache
            chaotic.nixosModules.nyx-overlay
            chaotic.nixosModules.nyx-registry
            hostModule
          ];
        };
    in
    {
      nixosConfigurations = {
        ultix-desktop = mkHost ./system/hosts/desktop;
        ultix-laptop = mkHost ./system/hosts/laptop;
      };

      checks.${system}.scripts =
        let
          desktop = self.nixosConfigurations.ultix-desktop;
          inherit (desktop) pkgs;
          inherit (pkgs) lib;
          hmCfg = desktop.config.home-manager.users.fumoctl;
          pluginSources = lib.mapAttrsToList (_: v: v.source) (
            lib.filterAttrs (k: _: lib.hasPrefix ".gemini/config/plugins/" k) hmCfg.home.file
          );
          pluginBuilder = (lib.findFirst (p: p ? pluginBuilder) null pluginSources).pluginBuilder;
          skillsSource = hmCfg.home.file.".gemini/config/skills".source;
          gsRun = lib.findFirst (
            p: (p.pname or p.name or "") == "gs-run"
          ) null desktop.config.environment.systemPackages;
          bwInner =
            (lib.findFirst (
              p: (p.pname or p.name or "") == "bottles-winetricks"
            ) null desktop.config.environment.systemPackages).inner;
          scrollBin = builtins.elemAt (lib.splitString " "
            hmCfg.programs.umbriel.settings.keybinds."Mod+WheelDown"
          ) 1;
          tzGuard = desktop.config.systemd.services.tzupdate.serviceConfig.ExecCondition;
          tzDispatcher = (builtins.head desktop.config.networking.networkmanager.dispatcherScripts).source;
          mcpAct = pkgs.writeShellScript "antigravity-mcp-act" ''
            set -euo pipefail
            ${hmCfg.home.activation.antigravityMcpConfig.data}
          '';
          steamAct = pkgs.writeShellScript "steam-compat-act" ''
            set -euo pipefail
            ${hmCfg.home.activation.syncSteamCompatTools.data}
          '';
          steamActBroken = pkgs.writeShellScript "steam-compat-broken-act" ''
            set -euo pipefail
            ${builtins.replaceStrings
              [ "${pkgs.proton-cachyos-bin_edge.steamcompattool}" ]
              [ "$TMP/missing-proton" ]
              hmCfg.home.activation.syncSteamCompatTools.data
            }
          '';
          bashrcFile = hmCfg.home.file.".bashrc".source;
          inputrcFile = hmCfg.home.file.".inputrc".source;
          userShell = lib.getExe desktop.config.users.users.fumoctl.shell;
          gearleverAct = pkgs.writeShellScript "gearlever-dir-act" ''
            set -euo pipefail
            ${hmCfg.home.activation.configureGearLeverDir.data}
          '';
          cleanRootAct = pkgs.writeShellScript "impermanence-clean-root-act" (
            builtins.replaceStrings [ "/btrfs_tmp" ] [ "$BTRFS_TMP" ]
              desktop.config.boot.initrd.systemd.services.impermanence-clean-root.script
          );
          onlyofficePkg = lib.findFirst (
            p: (p.pname or p.name or "") == "onlyoffice-desktopeditors"
          ) null hmCfg.home.packages;
          noctaliaBin = lib.getExe hmCfg.programs.noctalia.package;
          konsoleTpl = hmCfg.programs.noctalia.settings.theme.templates.user.konsole;
          konsoleHook = builtins.head (lib.splitString " " konsoleTpl.pre_hook);
          rofiTpl = hmCfg.programs.noctalia.settings.theme.templates.user.rofi;
          vscodiumTpl = hmCfg.programs.noctalia.settings.theme.templates.user.vscodium;
          braveTpl = hmCfg.programs.noctalia.settings.theme.templates.user.brave;
          themePickerPkg = lib.findFirst (
            p: (p.pname or p.name or "") == "noctalia-theme-picker"
          ) null hmCfg.home.packages;
          quickMenuPkg = lib.findFirst (
            p: (p.pname or p.name or "") == "noctalia-quick-menu"
          ) null hmCfg.home.packages;
          noctaliaConfigFile = hmCfg.xdg.configFile."noctalia/config.toml".source;
          umbrielConfigFile = hmCfg.xdg.configFile."umbriel/config.toml".source;
          wallpapersDir = hmCfg.home.file."Pictures/Wallpapers".source;
          hydePalettesJson = pkgs.writeText "hyde-palettes-map.json" (
            builtins.toJSON (
              lib.mapAttrs' (
                k: v:
                lib.nameValuePair (lib.removeSuffix ".json" (lib.removePrefix "noctalia/palettes/" k)) "${v.source}"
              ) (lib.filterAttrs (k: _: lib.hasPrefix "noctalia/palettes/" k) hmCfg.xdg.configFile)
            )
          );
          wpLv2Path = desktop.config.systemd.user.services.wireplumber.environment.LV2_PATH;
          blacksharkGraph =
            (builtins.head
              desktop.config.services.pipewire.wireplumber.extraConfig."51-blackshark-volume"."node.software-dsp.rules"
            ).actions.create-filter.filter-path;
          blacksharkKnobBin = desktop.config.systemd.user.services.blackshark-knob.serviceConfig.ExecStart;
        in
        pkgs.runCommandLocal "ultix-checks"
          {
            nativeBuildInputs = [
              pkgs.jq
              pkgs.python3
            ];
          }
          ''
            set -euo pipefail
            unset WAYLAND_DISPLAY UMBRIEL_SOCKET XDG_DATA_HOME XDG_STATE_HOME
            TMP="$(mktemp -d)"

            # 1. Antigravity plugins (npins), builder edge cases, and local skills layout
            for p in ${lib.escapeShellArgs pluginSources}; do
              test -f "$p/plugin.json"
              found=0
              for s in "$p"/skills/*/SKILL.md "$p"/rules/*.md; do
                if [ -f "$s" ]; then found=1; fi
              done
              test "$found" -eq 1
            done
            for d in "${skillsSource}"/* "${skillsSource}"/.[!.]* "${skillsSource}"/..?*; do
              [ -d "$d" ] || continue
              test -f "$d/SKILL.md"
            done

            syn1="$TMP/syn1"
            mkdir -p "$syn1/skills/alpha/scripts" "$syn1/commands"
            printf -- '---\nname: alpha\ndescription: Alpha skill\n---\nBody\n' > "$syn1/skills/alpha/SKILL.md"
            printf '#!/bin/sh\necho ok\n' > "$syn1/skills/alpha/scripts/run.sh"
            chmod 555 "$syn1/skills/alpha/scripts/run.sh"
            chmod 444 "$syn1/skills/alpha/SKILL.md"
            printf -- '---\n---\nEmpty frontmatter body\n' > "$syn1/commands/empty-fm.md"
            printf 'Plain command body\n' > "$syn1/commands/plain.md"
            printf 'description = "TOML command"\nprompt = "Run TOML"\n' > "$syn1/commands/toml-cmd.toml"
            python3 ${pluginBuilder} syn1 "$syn1" "$TMP/out-syn1" v1.2.0
            test -x "$TMP/out-syn1/skills/alpha/scripts/run.sh"
            test ! -x "$TMP/out-syn1/skills/alpha/SKILL.md"
            test "$(grep -c '^---$' "$TMP/out-syn1/skills/empty-fm/SKILL.md")" -eq 2
            test -f "$TMP/out-syn1/skills/plain/SKILL.md"
            test -f "$TMP/out-syn1/skills/toml-cmd/SKILL.md"
            HOME="$TMP/agy-home" ${lib.getExe pkgs.google-antigravity-cli} plugin validate --strict "$TMP/out-syn1"

            syn2="$TMP/syn2"
            mkdir -p "$syn2/scripts"
            printf -- '---\nname: syn2\ndescription: Root skill\n---\nBody\n' > "$syn2/SKILL.md"
            printf '#!/bin/sh\necho root\n' > "$syn2/scripts/helper.sh"
            chmod 555 "$syn2/scripts/helper.sh"
            python3 ${pluginBuilder} syn2 "$syn2" "$TMP/out-syn2" ""
            test -x "$TMP/out-syn2/skills/syn2/scripts/helper.sh"
            HOME="$TMP/agy-home" ${lib.getExe pkgs.google-antigravity-cli} plugin validate --strict "$TMP/out-syn2"

            # 2. gs-run flags, WINEPREFIX forwarding, and Umbriel IPC (outputs --json & scroll)
            gsOut="$(${lib.getExe gsRun} --dry-run --16:9 --fsr --scale 0.75 -- fake-game)"
            [[ "$gsOut" == *"-w 1440 -h 810"* && "$gsOut" == *"-F fsr"* ]]

            mkdir -p "$TMP/bin"
            printf '#!${pkgs.runtimeShell}\nexit 0\n' > "$TMP/bin/wine"
            printf '#!${pkgs.runtimeShell}\necho "$1=''${WINEPREFIX:-}" >> "$TMP/ws.log"\n' > "$TMP/bin/wineserver"
            printf '#!${pkgs.runtimeShell}\nexec "$@"\n' > "$TMP/bin/mangohud"
            chmod +x "$TMP/bin/wine" "$TMP/bin/wineserver" "$TMP/bin/mangohud"
            wineOut="$(${lib.getExe gsRun} --dry-run mangohud env WINEPREFIX=/tmp/custom-pfx "$TMP/bin/wine" game.exe)"
            [[ "$wineOut" == *gs-wine-wait* && "''${wineOut%% mangohud *}" == *"/tmp/custom-pfx"* ]]
            TMP="$TMP" PATH="$TMP/bin:$PATH" eval "''${wineOut#* -- }"
            grep -Fxq -- "-w=/tmp/custom-pfx" "$TMP/ws.log"

            cat > "$TMP/umbriel-state.json" <<'EOF'
            {
              "outputs": [{
                "name": "DP-2",
                "enabled": true,
                "focused": true,
                "hdr_active": true,
                "adaptive_sync": true,
                "transform": "90",
                "logical_size": { "width": 1440, "height": 3440 },
                "modes": [{ "current": true, "preferred": true, "width": 3440, "height": 1440, "refresh_mhz": 164995 }]
              }],
              "workspaces": [{
                "active": true,
                "focused": true,
                "focused_window": "",
                "id": "DP-2:1",
                "index": 1,
                "layout": "scrolling",
                "layout_override": false,
                "name": "1",
                "named": true,
                "occupied": true,
                "output": "DP-2",
                "previous": false,
                "urgent": false,
                "window_count": 1
              }]
            }
            EOF
            python3 - "$TMP/umbriel.sock" "$TMP/umbriel-state.json" "$TMP/umbriel.log" <<'PY' &
            import json, socket, sys
            sock_path, state_file, log_file = sys.argv[1], sys.argv[2], sys.argv[3]
            srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            srv.bind(sock_path)
            srv.listen(16)
            while True:
                conn, _ = srv.accept()
                req = json.loads(conn.makefile().readline())
                with open(log_file, "a") as lf:
                    lf.write(json.dumps(req, sort_keys=True) + "\n")
                with open(state_file) as sf:
                    state = json.load(sf)
                cmd = req.get("cmd")
                resp = {"ok": state["outputs"] if cmd == "outputs" else state["workspaces"] if cmd == "workspaces" else None}
                conn.sendall((json.dumps(resp) + "\n").encode())
                conn.close()
            PY
            umbPid=$!
            trap 'kill "$umbPid" 2>/dev/null || true' EXIT
            while [ ! -S "$TMP/umbriel.sock" ]; do sleep 0.02; done

            gsIpcOut="$(UMBRIEL_SOCKET="$TMP/umbriel.sock" ${lib.getExe gsRun} --dry-run -- true)"
            [[ "$gsIpcOut" == *"-W 1440 -H 3440 -w 1440 -h 3440 -r 165"* && "$gsIpcOut" == *"--hdr-enabled"* && "$gsIpcOut" == *"--adaptive-sync"* ]]

            : > "$TMP/umbriel.log"
            UMBRIEL_SOCKET="$TMP/umbriel.sock" ${scrollBin} previous
            UMBRIEL_SOCKET="$TMP/umbriel.sock" ${scrollBin} next
            jq '.workspaces[0].layout = "dwindle"' "$TMP/umbriel-state.json" > "$TMP/umbriel-state.next"
            mv "$TMP/umbriel-state.next" "$TMP/umbriel-state.json"
            UMBRIEL_SOCKET="$TMP/umbriel.sock" ${scrollBin} previous
            UMBRIEL_SOCKET="$TMP/umbriel.sock" ${scrollBin} next
            grep -Fxq '{"action": "window-focus-left", "cmd": "action"}' "$TMP/umbriel.log"
            grep -Fxq '{"action": "window-focus-right", "cmd": "action"}' "$TMP/umbriel.log"
            grep -Fxq '{"action": "workspace-previous", "cmd": "action"}' "$TMP/umbriel.log"
            grep -Fxq '{"action": "workspace-next", "cmd": "action"}' "$TMP/umbriel.log"
            kill "$umbPid" 2>/dev/null || true
            trap - EXIT

            # 3. bottles-winetricks-inner bottle lookup, vkd3d seeding, and wine shim scoping
            bwData="$TMP/bw-data"
            bottleDir="$bwData/bottles/bottles/SodaDir"
            runnerDir="$bwData/Steam/compatibilitytools.d/Proton-Test/files"
            mkdir -p "$bottleDir/drive_c/windows/system32" "$bottleDir/drive_c/windows/syswow64" \
              "$runnerDir/bin" "$runnerDir/lib64/vkd3d" "$runnerDir/lib/vkd3d" \
              "$runnerDir/lib64/wine" "$runnerDir/lib64/gstreamer-1.0" "$TMP/bw-bin"
            printf 'Name: "Soda Visual"\nRunner: Proton-Test\nRunnerPath: ""\n' > "$bottleDir/bottle.yml"
            printf 'dll64' > "$runnerDir/lib64/vkd3d/libvkd3d-1.dll"
            printf 'dll32' > "$runnerDir/lib/vkd3d/libvkd3d-1.dll"
            cat > "$runnerDir/bin/wine" <<'EOF'
            #!${pkgs.runtimeShell}
            printf 'LD=%s\nDLL=%s\nGST=%s\nLOADER=%s\n' "''${LD_LIBRARY_PATH:-}" "''${WINEDLLPATH:-}" "''${GST_PLUGIN_SYSTEM_PATH_1_0:-}" "''${WINELOADER:-}" > "$SHIM_ENV_OUT"
            EOF
            printf '%s\n' '#!${pkgs.runtimeShell}' 'exit 0' > "$runnerDir/bin/wineserver"
            cat > "$TMP/bw-bin/winetricks" <<'EOF'
            #!${pkgs.runtimeShell}
            set -euo pipefail
            test "$1" = "cjkfonts"
            test "$WINEPREFIX" = "$EXPECTED_PREFIX"
            [[ "''${LD_LIBRARY_PATH:-}" != *"$RUNNER_DIR"* ]]
            "$WINE" --probe
            EOF
            chmod +x "$runnerDir/bin/wine" "$runnerDir/bin/wineserver" "$TMP/bw-bin/winetricks"
            bwList="$(XDG_DATA_HOME="$bwData" PATH="$TMP/bw-bin:$PATH" ${lib.getExe bwInner} --list)"
            [[ "$bwList" == *"Soda Visual (dir: SodaDir, runner: Proton-Test)"* ]]
            SHIM_ENV_OUT="$TMP/wine-shim.env" EXPECTED_PREFIX="$bottleDir" RUNNER_DIR="$runnerDir" \
              XDG_DATA_HOME="$bwData" PATH="$TMP/bw-bin:$PATH" ${lib.getExe bwInner} "Soda Visual" cjkfonts 2>/dev/null
            test -f "$bottleDir/drive_c/windows/system32/libvkd3d-1.dll"
            test -f "$bottleDir/drive_c/windows/syswow64/libvkd3d-1.dll"
            grep -Fq "LD=$runnerDir/lib64" "$TMP/wine-shim.env"
            grep -Fq "DLL=$runnerDir/lib64/wine" "$TMP/wine-shim.env"
            grep -Fq "GST=$runnerDir/lib64/gstreamer-1.0" "$TMP/wine-shim.env"
            grep -Fxq "LOADER=$runnerDir/bin/wine" "$TMP/wine-shim.env"

            # 4. antigravityMcpConfig fresh creation, merge/prune/shape-replace, and corrupt-file guard
            mcpHome="$TMP/mcp-home"
            mcpCfg="$mcpHome/.gemini/config/mcp_config.json"
            mcpState="$mcpHome/.gemini/config/.nix-managed-mcp.json"
            HOME="$mcpHome" ${mcpAct}
            test "$(stat -c '%a' "$mcpCfg")" = "600"
            test -f "$mcpState"

            printf '%s\n' '["staleNix","rivalsearch"]' > "$mcpState"
            cat > "$mcpCfg" <<'EOF'
            {
              "mcpServers": {
                "customUser": { "command": "/bin/custom" },
                "staleNix": { "command": "/bin/stale" },
                "rivalsearch": { "command": "/bin/old-rival", "args": ["--old"] }
              }
            }
            EOF
            HOME="$mcpHome" ${mcpAct}
            test "$(stat -c '%a' "$mcpCfg")" = "600"
            jq -e '
              .mcpServers.customUser.command == "/bin/custom"
              and (.mcpServers | has("staleNix") | not)
              and (.mcpServers.rivalsearch.serverUrl | type == "string" and length > 0)
              and (.mcpServers.rivalsearch | has("command") | not)
              and (.mcpServers.rivalsearch | has("args") | not)
              and .mcpServers."developer-knowledge".authProviderType == "google_credentials"
              and .mcpServers.gcloud.authProviderType == "google_credentials"
              and (.mcpServers.sliplane.args | index("mcp-remote@latest") != null)
              and (.mcpServers.sliplane.args | index("/callback") != null)
            ' "$mcpCfg" >/dev/null

            printf '{malformed\n' > "$mcpCfg"
            cp "$mcpCfg" "$TMP/malformed.orig"
            if HOME="$mcpHome" ${mcpAct} 2>/dev/null; then
              exit 1
            fi
            cmp -s "$mcpCfg" "$TMP/malformed.orig"

            # 5. syncSteamCompatTools stale cleanup, unmanaged preservation, and pre-delete validation
            steamHome="$TMP/steam-home"
            compatDir="$steamHome/.local/share/Steam/compatibilitytools.d"
            mkdir -p "$compatDir/Stale-Proton" "$compatDir/Custom-Proton"
            touch "$compatDir/Stale-Proton/.nix-managed" "$compatDir/Custom-Proton/marker"
            HOME="$steamHome" ${steamAct}
            test ! -e "$compatDir/Stale-Proton"
            test -f "$compatDir/Custom-Proton/marker"
            for r in Proton-CachyOS Proton-GE GE-Proton9-12; do
              test -d "$compatDir/$r" && test ! -L "$compatDir/$r"
              test -f "$compatDir/$r/.nix-managed"
              test -f "$compatDir/$r/compatibilitytool.vdf"
              test -x "$compatDir/$r/proton"
            done
            if TMP="$TMP" HOME="$steamHome" ${steamActBroken} 2>/dev/null; then
              exit 1
            fi
            test -x "$compatDir/Proton-CachyOS/proton"

            # 6. tzupdate VPN guard/dispatcher, Bash autosuggest + Readline, and impermanence-clean-root
            mkdir -p "$TMP/tz-bin"
            printf '#!${pkgs.runtimeShell}\nprintf "%%s\\n" "''${FAKE_ROUTE:-}"\n' > "$TMP/tz-bin/ip"
            printf '#!${pkgs.runtimeShell}\necho "$*" >> "$TMP/systemctl.log"\n' > "$TMP/tz-bin/systemctl"
            chmod +x "$TMP/tz-bin/ip" "$TMP/tz-bin/systemctl"
            if FAKE_ROUTE="9.9.9.9 dev utun420 table 51820 src 100.64.0.1" PATH="$TMP/tz-bin:$PATH" ${tzGuard}; then
              exit 1
            fi
            if FAKE_ROUTE="" PATH="$TMP/tz-bin:$PATH" ${tzGuard}; then
              exit 1
            fi
            FAKE_ROUTE="9.9.9.9 via 192.168.1.1 dev enp9s0 src 192.168.1.10" PATH="$TMP/tz-bin:$PATH" ${tzGuard}

            sed 's|/.*/bin/systemctl|systemctl|' ${tzDispatcher} > "$TMP/tz-disp"
            chmod +x "$TMP/tz-disp"
            : > "$TMP/systemctl.log"
            PATH="$TMP/tz-bin:$PATH" "$TMP/tz-disp" utun420 up
            PATH="$TMP/tz-bin:$PATH" "$TMP/tz-disp" lo up
            CONNECTION_EXTERNAL=1 PATH="$TMP/tz-bin:$PATH" "$TMP/tz-disp" enp9s0 up
            test ! -s "$TMP/systemctl.log"
            PATH="$TMP/tz-bin:$PATH" "$TMP/tz-disp" enp9s0 up
            grep -Fxq "start --no-block tzupdate.service" "$TMP/systemctl.log"

            bashHome="$TMP/bash-home"
            mkdir -p "$bashHome/work"
            touch "$bashHome/work/alpha.txt" "$bashHome/work/beta.txt"
            sed "s|/home/fumoctl|$bashHome|g" ${bashrcFile} > "$bashHome/.bashrc"
            if HOME="$bashHome" ${userShell} -c '. "$HOME/.bashrc"; enable -a | grep -q "bash_autosuggest"'; then
              exit 1
            fi
            python3 - "$bashHome" ${userShell} ${inputrcFile} <<'PY'
            import os, pty, select, sys, time

            home, bash, inputrc = sys.argv[1:4]
            os.makedirs(f"{home}/.local/state/bash", exist_ok=True)
            with open(f"{home}/.local/state/bash/history", "w") as f:
                f.write("echo autosuggest_ok\n")
            pid, fd = pty.fork()
            if pid == 0:
                os.chdir(f"{home}/work")
                os.environ.update({"HOME": home, "INPUTRC": inputrc, "TERM": "xterm-256color", "PS1": "$ "})
                os.execv(bash, [bash, "--noprofile", "--rcfile", f"{home}/.bashrc", "-i"])

            def drain(wait=0.25):
                buf, last = b"", time.monotonic()
                while time.monotonic() - last < wait:
                    r, _, _ = select.select([fd], [], [], 0.02)
                    if r:
                        try:
                            chunk = os.read(fd, 4096)
                        except OSError:
                            break
                        if not chunk:
                            break
                        buf += chunk
                        last = time.monotonic()
                return buf

            drain()
            os.write(fd, b"echo a")
            ghost = drain(0.2)
            assert b"\x1b[32mecho\x1b[0m" in ghost and b"\x1b[38;5;242mutosuggest_ok\x1b[0m" in ghost, ghost
            os.write(fd, b"\x1b[C\n")
            out1 = drain(0.25)
            assert b"autosuggest_ok\r\n" in out1, out1
            os.write(fd, b"echo \t\t\t\x1b[Z\nexit\n")
            out2 = drain(0.35)
            assert b"alpha.txt\r\n" in out2, out2
            os.close(fd)
            os.waitpid(pid, 0)
            PY

            # Verify dpoggi-style prompt: clean/dirty git status, exit code, and TERM=dumb
            gitRepo="$TMP/prompt-repo"
            ${lib.getExe pkgs.git} init -q -b main "$gitRepo"
            ${lib.getExe pkgs.git} -C "$gitRepo" -c user.name=t -c user.email=t@t commit --allow-empty -qm init
            HOME="$bashHome" TERM=xterm-256color ${userShell} --noprofile --rcfile "$bashHome/.bashrc" -ic '
              cd "'"$gitRepo"'"
              _ultix_prompt
              [[ $PS1 == *"(_ultix_branch"* || $_ultix_branch == "main" ]]
              [[ $PS1 == *"○"* && $PS1 != *"*"* ]]
              touch dirty
              _ultix_prompt
              [[ $PS1 == *"*"* ]]
              (exit 7) || _ultix_prompt
              [[ $PS1 == *"7 ↵ "* ]]
              TERM=dumb _ultix_prompt
              [[ $PS1 == "\$ " ]]
            '

            mkdir -p "$TMP/initrd-bin"
            cat > "$TMP/initrd-bin/mountpoint" <<'EOF'
            #!${pkgs.runtimeShell}
            [ -f "$2/.mounted" ]
            EOF
            cat > "$TMP/initrd-bin/mount" <<'EOF'
            #!${pkgs.runtimeShell}
            eval "last=\$$#"
            touch "$last/.mounted"
            mkdir -p "$last/@"
            echo "mount" >> "$BTRFS_LOG"
            EOF
            cat > "$TMP/initrd-bin/umount" <<'EOF'
            #!${pkgs.runtimeShell}
            rm -f "$1/.mounted"
            echo "umount" >> "$BTRFS_LOG"
            EOF
            cat > "$TMP/initrd-bin/btrfs" <<'EOF'
            #!${pkgs.runtimeShell}
            if [ "$1" = "subvolume" ] && [ "$2" = "list" ]; then
              printf 'ID 256 gen 10 top level 5 path @\nID 257 gen 11 top level 256 path @/var/lib/machines\nID 258 gen 12 top level 5 path @persist\n'
            elif [ "$1" = "subvolume" ] && [ "$2" = "delete" ] && [ "''${FAIL_DELETE:-0}" = "1" ]; then
              exit 1
            else
              echo "btrfs $*" >> "$BTRFS_LOG"
            fi
            EOF
            chmod +x "$TMP/initrd-bin"/*
            BTRFS_TMP="$TMP/btrfs_tmp" BTRFS_LOG="$TMP/btrfs.log" PATH="$TMP/initrd-bin:$PATH" ${cleanRootAct}
            grep -Fxq "btrfs property set -ts $TMP/btrfs_tmp/@ ro false" "$TMP/btrfs.log"
            grep -Fxq "btrfs property set -ts $TMP/btrfs_tmp/@/var/lib/machines ro false" "$TMP/btrfs.log"
            ! grep -Fq "@persist" "$TMP/btrfs.log"
            grep -Fxq "btrfs subvolume delete -R $TMP/btrfs_tmp/@" "$TMP/btrfs.log"
            grep -Fxq "btrfs subvolume create $TMP/btrfs_tmp/@" "$TMP/btrfs.log"
            test ! -f "$TMP/btrfs_tmp/.mounted"

            if FAIL_DELETE=1 BTRFS_TMP="$TMP/btrfs_tmp" BTRFS_LOG="$TMP/btrfs-fail.log" PATH="$TMP/initrd-bin:$PATH" ${cleanRootAct} 2>/dev/null; then
              exit 1
            fi
            test ! -f "$TMP/btrfs_tmp/.mounted"

            # 7. configureGearLeverDir fresh creation, keyfile merge/update, idempotency, and corrupt-file guard
            glHome="$TMP/gl-home"
            glKeyfile="$glHome/.var/app/it.mijorus.gearlever/config/glib-2.0/settings/keyfile"
            HOME="$glHome" ${gearleverAct}
            test "$(stat -c '%a' "$glKeyfile")" = "600"
            grep -Fxq "[it/mijorus/gearlever]" "$glKeyfile"
            grep -Fxq "appimages-default-folder='~/Applications'" "$glKeyfile"

            cat > "$glKeyfile" <<'EOF'
            [it/mijorus/gearlever]
            first-run=false
            appimages-default-folder='~/AppImages'

            [other/section]
            flag=true
            EOF
            HOME="$glHome" ${gearleverAct}
            test "$(stat -c '%a' "$glKeyfile")" = "600"
            grep -Fxq "appimages-default-folder='~/Applications'" "$glKeyfile"
            grep -Fxq "first-run=false" "$glKeyfile"
            grep -Fxq "[other/section]" "$glKeyfile"
            grep -Fxq "flag=true" "$glKeyfile"
            ! grep -Fq "AppImages" "$glKeyfile"
            HOME="$glHome" ${gearleverAct}

            printf 'not-valid-ini\n' > "$glKeyfile"
            cp "$glKeyfile" "$TMP/gl-malformed.orig"
            if HOME="$glHome" ${gearleverAct} 2>/dev/null; then
              exit 1
            fi
            cmp -s "$glKeyfile" "$TMP/gl-malformed.orig"

            # 8. onlyoffice-desktopeditors enforces --system-title-bar & Arimo default templates
            ooBwrap="$(readlink -f "${onlyofficePkg}/bin/onlyoffice-desktopeditors")"
            ooInit="$(grep -oE '/nix/store/[^[:space:]]+-onlyoffice-desktopeditors-[^[:space:]]+-init' "$ooBwrap" | head -n1)"
            grep -Fq -- "--system-title-bar" "$ooInit"
            grep -Fq -- "${onlyofficePkg.arimoEmpty}" "$ooBwrap"
            ooDesktop="${onlyofficePkg}/share/applications/onlyoffice-desktopeditors.desktop"
            test "$(grep -c "^Exec=" "$ooDesktop")" -gt 0
            test "$(grep -c "^Exec=" "$ooDesktop")" -eq "$(grep -c "^Exec=${onlyofficePkg}/bin/onlyoffice-desktopeditors" "$ooDesktop")"
            python3 - "${onlyofficePkg.arimoEmpty}" <<'PY'
            import pathlib, sys, xml.etree.ElementTree as ET, zipfile
            root = pathlib.Path(sys.argv[1])
            for loc in ("default", "en-US"):
                for fn, member, expected in (
                    ("new.docx", "word/theme/theme1.xml", 'typeface="Arimo"'),
                    ("new.xlsx", "xl/styles.xml", '<name val="Arimo"/>'),
                    ("new.xlsx", "xl/theme/theme1.xml", 'typeface="Arimo"'),
                    ("new.pptx", "ppt/theme/theme1.xml", 'typeface="Arimo"'),
                ):
                    with zipfile.ZipFile(root / loc / fn) as z:
                        txt = z.read(member).decode("utf-8")
                    ET.fromstring(txt)
                    assert expected in txt, (loc, fn, member)
            PY

            # 9. Noctalia Konsole user template rendering, [General] preservation, and OSC 50 reload
            konsoleData="$TMP/konsole-data"
            konsoleOut="$konsoleData/konsole/noctalia.colorscheme"
            mkdir -p "$konsoleData/konsole" "$TMP/konsole-bin" "$TMP/dev/pts"
            : > "$TMP/dev/pts/7"
            cat > "$TMP/konsole-bin/pgrep" <<'EOF'
            #!${pkgs.runtimeShell}
            case "$*" in
              *"(konsole|\.konsole-wrappe)"*) echo 4242 ;;
              *"-P 4242") echo 4243 ;;
            esac
            EOF
            cat > "$TMP/konsole-bin/ps" <<'EOF'
            #!${pkgs.runtimeShell}
            echo "pts/7"
            EOF
            chmod +x "$TMP/konsole-bin/pgrep" "$TMP/konsole-bin/ps"
            sed "s|/dev/\\\$tty|$TMP/dev/\\\$tty|g" ${konsoleHook} > "$TMP/konsole-hook"
            chmod +x "$TMP/konsole-hook"

            HOME="$TMP/noctalia-home" ${noctaliaBin} theme "${./dotfiles/.fumoctl.jpg}" \
              --render "${konsoleTpl.input_path}:$konsoleOut" >/dev/null
            ! grep -Fq '{{' "$konsoleOut"
            grep -Eq '^Color=[0-9]+,[0-9]+,[0-9]+$' "$konsoleOut"
            grep -Fxq 'Description=Noctalia' "$konsoleOut"

            XDG_DATA_HOME="$konsoleData" "$TMP/konsole-hook" pre
            test ! -e "$konsoleOut.general.bak"

            sed -i -e 's/^Opacity=1$/Opacity=0.85/' -e '/^Description=/d' "$konsoleOut"
            XDG_DATA_HOME="$konsoleData" "$TMP/konsole-hook" pre
            test -f "$konsoleOut.general.bak"
            HOME="$TMP/noctalia-home" ${noctaliaBin} theme "${./dotfiles/.fumoctl.jpg}" \
              --render "${konsoleTpl.input_path}:$konsoleOut" >/dev/null
            PATH="$TMP/konsole-bin:$PATH" XDG_DATA_HOME="$konsoleData" "$TMP/konsole-hook" post
            test ! -e "$konsoleOut.general.bak"
            grep -Fxq 'Opacity=0.85' "$konsoleOut"
            grep -Fxq 'Description=Noctalia' "$konsoleOut"

            : > "$TMP/dev/pts/7"
            XDG_DATA_HOME="$konsoleData" "$TMP/konsole-hook" pre
            HOME="$TMP/noctalia-home" ${noctaliaBin} theme "${./dotfiles/.fumoctl.jpg}" \
              --render "${konsoleTpl.input_path}:$konsoleOut" >/dev/null
            PATH="$TMP/konsole-bin:$PATH" XDG_DATA_HOME="$konsoleData" "$TMP/konsole-hook" post
            test ! -s "$TMP/dev/pts/7"

            XDG_DATA_HOME="$konsoleData" "$TMP/konsole-hook" pre
            HOME="$TMP/noctalia-home" ${noctaliaBin} theme "${./dotfiles/.fumoctl.jpg}" --default-mode light \
              --render "${konsoleTpl.input_path}:$konsoleOut" >/dev/null
            PATH="$TMP/konsole-bin:$PATH" XDG_DATA_HOME="$konsoleData" "$TMP/konsole-hook" post
            grep -Fxq 'Opacity=0.85' "$konsoleOut"
            grep -Fxq 'Description=Noctalia' "$konsoleOut"
            grep -Eq $'\033\\]10;#[0-9a-f]{6}\007' "$TMP/dev/pts/7"
            grep -Eq $'\033\\]11;#[0-9a-f]{6}\007' "$TMP/dev/pts/7"
            grep -Eq $'\033\\]4;0;#[0-9a-f]{6}\007' "$TMP/dev/pts/7"
            grep -Eq $'\033\\]4;15;#[0-9a-f]{6}\007' "$TMP/dev/pts/7"

            # 10. BlackShark WirePlumber LV2 DSP graph port symbols, bounds, enums, and lookahead invariants
            python3 - "${wpLv2Path}" "${blacksharkGraph}" <<'PY'
            import json, pathlib, re, sys

            lv2_dir = pathlib.Path(sys.argv[1]) / "lsp-plugins.lv2"
            graph = json.loads(pathlib.Path(sys.argv[2]).read_text())["filter.graph"]
            expected_enums = {
                "compressor_stereo": {"cm": ("Down", 0), "sct": ("Feed-forward", 0), "scm": ("Peak", 0), "scs": ("Max", 5), "shpm": ("off", 0)},
                "limiter_stereo": {"mode": ("Herm Wide", 1), "ovs": ("Half x2/24 bit", 2)},
            }
            audio_ports = {}
            for node in graph["nodes"]:
                plug_id = node["plugin"].rsplit("/", 1)[1]
                ttl = (lv2_dir / f"{plug_id}.ttl").read_text()
                ports_sec = ttl.split("lv2:port [", 1)[1].split("\n\t]\n\t.", 1)[0]
                ctrl_bounds, enums, a_in, a_out = {}, {}, set(), set()
                for blk in ports_sec.split("\n\t] , [\n"):
                    sym = re.search(r'lv2:symbol\s+"([^"]+)"', blk).group(1)
                    if "lv2:AudioPort" in blk:
                        (a_in if "lv2:InputPort" in blk else a_out).add(f"{node['name']}:{sym}")
                    elif "lv2:InputPort" in blk and "lv2:ControlPort" in blk:
                        lo = float(re.search(r"lv2:minimum\s+([-+0-9.eE]+)", blk).group(1))
                        hi = float(re.search(r"lv2:maximum\s+([-+0-9.eE]+)", blk).group(1))
                        ctrl_bounds[sym] = (lo, hi)
                        enums[sym] = {m.group(1): int(m.group(2)) for m in re.finditer(r'rdfs:label\s+"([^"]+)"\s*;\s*rdf:value\s+(-?\d+)', blk)}
                audio_ports[node["name"]] = (a_in, a_out)
                c = node["control"]
                for k, v in c.items():
                    assert k in ctrl_bounds, (plug_id, k)
                    lo, hi = ctrl_bounds[k]
                    assert lo <= float(v) <= hi, (plug_id, k, v, lo, hi)
                for k, (label, val) in expected_enums[plug_id].items():
                    assert c[k] == val and enums[k].get(label) == val, (plug_id, k, label, val, enums[k])
                if plug_id == "limiter_stereo":
                    assert c["at"] <= c["lk"] and c["rt"] <= 2 * c["lk"], c
            all_in = set().union(*(p[0] for p in audio_ports.values()))
            all_out = set().union(*(p[1] for p in audio_ports.values()))
            assert set(graph["inputs"]) <= all_in and set(graph["outputs"]) <= all_out
            for lnk in graph["links"]:
                assert lnk["output"] in all_out and lnk["input"] in all_in, lnk
            PY

            # 11. HyDE themes bundle (12 dark/light palettes, wallpapers, thumbnails), rofi template, and theme picker
            python3 - "${hydePalettesJson}" "${wallpapersDir}" <<'PY'
            import json, pathlib, re, sys

            palettes = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
            walls_root = pathlib.Path(sys.argv[2])
            assert len(palettes) == 12, len(palettes)

            hex_re = re.compile(r"^#[0-9a-f]{6}$")
            ui_keys = {
                "primary", "on_primary", "secondary", "on_secondary", "tertiary", "on_tertiary",
                "error", "on_error", "surface", "on_surface", "surface_container",
                "on_surface_variant", "outline_variant", "hover", "on_hover",
            }
            ansi_keys = {"black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"}

            def lum(h):
                r, g, b = (int(h[i:i+2], 16) / 255.0 for i in (1, 3, 5))
                return 0.2126 * r + 0.7152 * g + 0.0722 * b

            for name, ppath in palettes.items():
                data = json.loads(pathlib.Path(ppath).read_text(encoding="utf-8"))
                assert data["version"] == 2 and data["base"] == "HyDE", name
                for mode in ("dark", "light"):
                    v = data[mode]
                    for k in ui_keys:
                        assert hex_re.match(v[k]), (name, mode, k, v.get(k))
                    t = v["terminal"]
                    for k in ("background", "foreground", "cursor", "cursor_text", "selection_bg", "selection_fg"):
                        assert hex_re.match(t[k]), (name, mode, k, t.get(k))
                    for grp in ("normal", "bright"):
                        for k in ansi_keys:
                            assert hex_re.match(t[grp][k]), (name, mode, grp, k, t[grp].get(k))
                assert lum(data["dark"]["surface"]) < 0.35, (name, data["dark"]["surface"])
                assert lum(data["light"]["surface"]) > 0.55, (name, data["light"]["surface"])
                wdir = walls_root / "HyDE" / name
                assert wdir.is_dir() and any(wdir.iterdir()), name
            PY

            # Verify Noctalia itself accepts a deployed palette file via `--theme-json`
            # and decodes our AVIF wallpapers cleanly via its libheif wrapper.
            decayPal="$(jq -r '."Decay Green"' "${hydePalettesJson}")"
            decayOut="$TMP/decay-vscodium.json"
            HOME="$TMP/noctalia-home" ${noctaliaBin} theme --theme-json "$decayPal" \
              --render "${vscodiumTpl.input_path}:$decayOut" >/dev/null
            jq -e '.mode == "dark" and .surface == "#151720" and .primary == "#90ceaa"' "$decayOut" >/dev/null

            avifOut="$TMP/avif-vscodium.json"
            HOME="$TMP/noctalia-home" ${noctaliaBin} theme "${wallpapersDir}/HyDE/Tokyo Night/cat_lofi_cafe.avif" \
              --render "${vscodiumTpl.input_path}:$avifOut" >/dev/null
            jq -e '(.surface | test("^#[0-9a-fA-F]{6}$")) and (.primary | test("^#[0-9a-fA-F]{6}$"))' "$avifOut" >/dev/null

            rofiOut="$TMP/rofi-colors.rasi"
            HOME="$TMP/noctalia-home" ${noctaliaBin} theme "${./dotfiles/.fumoctl.jpg}" \
              --render "${rofiTpl.input_path}:$rofiOut" >/dev/null
            ! grep -Fq '{{' "$rofiOut"
            grep -Eq 'bg:.*#[0-9a-fA-F]{8};' "$rofiOut"
            grep -Eq 'accent:.*#[0-9a-fA-F]{6};' "$rofiOut"

            # Verify bar layout (quick_menu replaces control-center slot, tuned font scales) and rofi layer blur rule
            python3 - "${noctaliaConfigFile}" "${umbrielConfigFile}" <<'PY'
            import pathlib, tomllib, sys
            cfg = tomllib.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
            umb = tomllib.loads(pathlib.Path(sys.argv[2]).read_text(encoding="utf-8"))
            bar_end = cfg["bar"]["default"]["end"]
            assert bar_end[-1] == "quick_menu", bar_end
            for hidden in ("control-center", "mirror", "theme_mode", "theme_picker", "wallpaper"):
                assert hidden not in bar_end, hidden
            assert cfg["widget"]["quick_menu"]["glyph"] == "brand-zhihu"
            assert cfg["widget"]["active_window"]["font_scale"] == 1.25
            assert cfg["widget"]["volume"]["font_scale"] == 1.15
            assert cfg["widget"]["brightness"]["font_scale"] == 1.15
            rofi_rules = [r for r in umb["layer_rule"] if r.get("match", {}).get("namespace") == "^rofi$"]
            assert len(rofi_rules) == 1 and rofi_rules[0]["blur_optimized"] is False and rofi_rules[0]["blur_ignore_alpha"] >= 0.5, rofi_rules
            PY

            pickerHome="$TMP/picker-home"
            mkdir -p "$pickerHome/Pictures" "$pickerHome/.config/rofi" "$TMP/picker-bin"
            ln -s "${wallpapersDir}" "$pickerHome/Pictures/Wallpapers"
            cp "$rofiOut" "$pickerHome/.config/rofi/noctalia.rasi"
            cat > "$TMP/picker-bin/fake-rofi" <<'EOF'
            #!${pkgs.runtimeShell}
            set -euo pipefail
            cat > "$ROFI_STDIN"
            for a in "$@"; do
              if [ "''${prev:-}" = "-theme" ]; then
                cp "$a" "$ROFI_THEME_COPY"
              fi
              prev="$a"
            done
            printf '%s\n' "''${FAKE_CHOICE:-}"
            EOF
            cat > "$TMP/picker-bin/fake-noctalia" <<'EOF'
            #!${pkgs.runtimeShell}
            printf '%s\n' "$*" >> "$NOCTALIA_LOG"
            EOF
            chmod +x "$TMP/picker-bin/fake-rofi" "$TMP/picker-bin/fake-noctalia"

            : > "$TMP/noctalia.log"
            HOME="$pickerHome" XDG_CONFIG_HOME="$pickerHome/.config" \
              NOCTALIA_ROFI_BIN="$TMP/picker-bin/fake-rofi" NOCTALIA_BIN="$TMP/picker-bin/fake-noctalia" \
              ROFI_STDIN="$TMP/rofi.in" ROFI_THEME_COPY="$TMP/rofi.theme" NOCTALIA_LOG="$TMP/noctalia.log" \
              FAKE_CHOICE="Graphite Mono [dark]" ${lib.getExe themePickerPkg}
            python3 - "$TMP/rofi.in" <<'PY'
            import pathlib, sys
            entries = pathlib.Path(sys.argv[1]).read_bytes().splitlines()
            assert len(entries) == 12, len(entries)
            for row in entries:
                label, icon = row.split(b"\x00icon\x1f", 1)
                assert label and pathlib.Path(icon.decode()).is_file(), (label, icon)
            PY
            grep -Fq "bg-alt:" "$TMP/rofi.theme"
            grep -Fxq "msg theme-mode-set dark" "$TMP/noctalia.log"
            grep -Fxq "msg color-scheme-set custom Graphite Mono" "$TMP/noctalia.log"
            grep -Fxq "msg config-set wallpaper.directory \"$pickerHome/Pictures/Wallpapers/HyDE/Graphite Mono\"" "$TMP/noctalia.log"
            grep -Fq "msg wallpaper-set $pickerHome/Pictures/Wallpapers/HyDE/Graphite Mono/" "$TMP/noctalia.log"
            grep -Fxq "msg greeter-sync" "$TMP/noctalia.log"

            : > "$TMP/noctalia.log"
            HOME="$pickerHome" XDG_CONFIG_HOME="$pickerHome/.config" \
              NOCTALIA_ROFI_BIN="$TMP/picker-bin/fake-rofi" NOCTALIA_BIN="$TMP/picker-bin/fake-noctalia" \
              ROFI_STDIN="$TMP/rofi.in" ROFI_THEME_COPY="$TMP/rofi.theme" NOCTALIA_LOG="$TMP/noctalia.log" \
              FAKE_CHOICE="Catppuccin Latte [light]" ${lib.getExe themePickerPkg}
            grep -Fxq "msg theme-mode-set light" "$TMP/noctalia.log"
            grep -Fxq "msg color-scheme-set custom Catppuccin Latte" "$TMP/noctalia.log"

            : > "$TMP/noctalia.log"
            HOME="$pickerHome" XDG_CONFIG_HOME="$pickerHome/.config" \
              NOCTALIA_ROFI_BIN="$TMP/picker-bin/fake-rofi" NOCTALIA_BIN="$TMP/picker-bin/fake-noctalia" \
              ROFI_STDIN="$TMP/rofi.in" ROFI_THEME_COPY="$TMP/rofi.theme" NOCTALIA_LOG="$TMP/noctalia.log" \
              FAKE_CHOICE="" ${lib.getExe themePickerPkg}
            test ! -s "$TMP/noctalia.log"

            cat > "$TMP/picker-bin/fake-theme-picker" <<'EOF'
            #!${pkgs.runtimeShell}
            printf 'theme-picker\n' >> "$NOCTALIA_LOG"
            EOF
            chmod +x "$TMP/picker-bin/fake-theme-picker"
            for pair in \
              "HyDE Theme|theme-picker" \
              "Wallpaper|msg panel-toggle wallpaper" \
              "Toggle Light / Dark|msg theme-mode-toggle" \
              "Screen Mirror|msg panel-toggle fumoctl/portal-screen-mirror:controls"; do
              label="''${pair%%|*}"
              expected="''${pair#*|}"
              : > "$TMP/noctalia.log"
              HOME="$pickerHome" XDG_CONFIG_HOME="$pickerHome/.config" \
                NOCTALIA_ROFI_BIN="$TMP/picker-bin/fake-rofi" NOCTALIA_BIN="$TMP/picker-bin/fake-noctalia" \
                NOCTALIA_THEME_PICKER_BIN="$TMP/picker-bin/fake-theme-picker" \
                ROFI_STDIN="$TMP/rofi.in" ROFI_THEME_COPY="$TMP/rofi.theme" NOCTALIA_LOG="$TMP/noctalia.log" \
                FAKE_CHOICE="$label" ${lib.getExe quickMenuPkg}
              grep -Fxq "$expected" "$TMP/noctalia.log"
            done
            grep -Fq "bg-alt:" "$TMP/rofi.theme"
            : > "$TMP/noctalia.log"
            HOME="$pickerHome" XDG_CONFIG_HOME="$pickerHome/.config" \
              NOCTALIA_ROFI_BIN="$TMP/picker-bin/fake-rofi" NOCTALIA_BIN="$TMP/picker-bin/fake-noctalia" \
              NOCTALIA_THEME_PICKER_BIN="$TMP/picker-bin/fake-theme-picker" \
              ROFI_STDIN="$TMP/rofi.in" ROFI_THEME_COPY="$TMP/rofi.theme" NOCTALIA_LOG="$TMP/noctalia.log" \
              FAKE_CHOICE="" ${lib.getExe quickMenuPkg}
            test ! -s "$TMP/noctalia.log"

            # 12. VSCodium Bearded Theme + Catppuccin icon sync, missing-theme guard, idempotency, and corrupt-JSON guard
            vscHome="$TMP/vsc-home"
            vscState="$vscHome/.local/state/noctalia/vscodium-theme.json"
            vscSettings="$vscHome/.config/VSCodium/User/settings.json"
            vscExt="$vscHome/.vscode-oss/extensions/beardedbear.beardedtheme-10.1.0-universal"
            mkdir -p "$(dirname "$vscState")" "$(dirname "$vscSettings")" "$vscExt/themes"

            cat > "$vscExt/package.json" <<'EOF'
            {
              "contributes": {
                "themes": [
                  { "label": "Bearded Theme Aquarelle Hydrangea", "uiTheme": "vs-dark", "path": "./themes/hydrangea.json" },
                  { "label": "Bearded Theme Black & Gold", "uiTheme": "vs-dark", "path": "./themes/gold.json" },
                  { "label": "Bearded Theme Monokai Stone", "uiTheme": "vs-dark", "path": "./themes/stone.json" },
                  { "label": "Bearded Theme Milkshake Mint", "uiTheme": "hc-black", "path": "./themes/mint.json" },
                  { "label": "Bearded Theme Vivid Light", "uiTheme": "vs", "path": "./themes/vlight.json" },
                  { "label": "Bearded Theme Missing", "uiTheme": "vs-dark", "path": "./themes/missing.json" }
                ]
              }
            }
            EOF
            printf '{"colors":{"editor.background":"#22273c","button.background":"#6394f180"}}\n' > "$vscExt/themes/hydrangea.json"
            printf '{"colors":{"editor.background":"#111418","button.background":"#c7910c80"}}\n' > "$vscExt/themes/gold.json"
            printf '{"colors":{"editor.background":"#2a2d33","button.background":"#9aa2a680"}}\n' > "$vscExt/themes/stone.json"
            printf '{"colors":{"editor.background":"#edf3ee","button.background":"#2a9b7d80"}}\n' > "$vscExt/themes/mint.json"
            printf '{"colors":{"editor.background":"#f4f4f4","button.background":"#7e7e7e80"}}\n' > "$vscExt/themes/vlight.json"

            HOME="$TMP/noctalia-home" ${noctaliaBin} theme "${./dotfiles/.fumoctl.jpg}" \
              --render "${vscodiumTpl.input_path}:$vscState" >/dev/null
            jq -e '(.mode == "dark" or .mode == "light") and (.surface | test("^#[0-9a-fA-F]{6}$")) and (.primary | test("^#[0-9a-fA-F]{6}$"))' "$vscState" >/dev/null

            cat > "$vscSettings" <<'EOF'
            {
                "git.autofetch": true,
                "workbench.colorTheme": "Old",
                "workbench.iconTheme": "old"
            }
            EOF
            # Dark Tokyo Night -> Aquarelle Hydrangea + catppuccin-macchiato icons
            printf '{"mode":"dark","surface":"#24283b","primary":"#7aa2f7"}\n' > "$vscState"
            XDG_STATE_HOME="$vscHome/.local/state" VSCODIUM_SETTINGS="$vscSettings" VSCODIUM_EXTENSIONS_DIR="$vscHome/.vscode-oss/extensions" ${vscodiumTpl.post_hook}
            jq -e '."git.autofetch" == true and ."workbench.colorTheme" == "Bearded Theme Aquarelle Hydrangea" and ."workbench.iconTheme" == "catppuccin-macchiato"' "$vscSettings" >/dev/null

            # Idempotent: unchanged mtime on repeat run
            mtime1="$(stat -c '%Y.%y' "$vscSettings")"
            XDG_STATE_HOME="$vscHome/.local/state" VSCODIUM_SETTINGS="$vscSettings" VSCODIUM_EXTENSIONS_DIR="$vscHome/.vscode-oss/extensions" ${vscodiumTpl.post_hook}
            test "$mtime1" = "$(stat -c '%Y.%y' "$vscSettings")"

            # Dark Edge Runner -> Black & Gold + catppuccin-mocha icons
            printf '{"mode":"dark","surface":"#000000","primary":"#fada16"}\n' > "$vscState"
            XDG_STATE_HOME="$vscHome/.local/state" VSCODIUM_SETTINGS="$vscSettings" VSCODIUM_EXTENSIONS_DIR="$vscHome/.vscode-oss/extensions" ${vscodiumTpl.post_hook}
            jq -e '."workbench.colorTheme" == "Bearded Theme Black & Gold" and ."workbench.iconTheme" == "catppuccin-mocha"' "$vscSettings" >/dev/null

            # Light Decay Green -> Milkshake Mint (luminance-classified despite hc-black uiTheme) + catppuccin-latte icons
            printf '{"mode":"light","surface":"#eeeff1","primary":"#459c69"}\n' > "$vscState"
            XDG_STATE_HOME="$vscHome/.local/state" VSCODIUM_SETTINGS="$vscSettings" VSCODIUM_EXTENSIONS_DIR="$vscHome/.vscode-oss/extensions" ${vscodiumTpl.post_hook}
            jq -e '."workbench.colorTheme" == "Bearded Theme Milkshake Mint" and ."workbench.iconTheme" == "catppuccin-latte"' "$vscSettings" >/dev/null

            # Corrupt settings.json guard: fail without modifying file
            printf '{broken\n' > "$vscSettings"
            cp "$vscSettings" "$TMP/vsc-broken.orig"
            if XDG_STATE_HOME="$vscHome/.local/state" VSCODIUM_SETTINGS="$vscSettings" VSCODIUM_EXTENSIONS_DIR="$vscHome/.vscode-oss/extensions" ${vscodiumTpl.post_hook} 2>/dev/null; then
              exit 1
            fi
            cmp -s "$vscSettings" "$TMP/vsc-broken.orig"

            # 13. Brave BrowserThemeColor managed policy template rendering, in-place sync, and idempotency
            braveState="$TMP/brave-state/noctalia/brave-theme.json"
            bravePolicy="$TMP/brave-policy.json"
            mkdir -p "$(dirname "$braveState")"
            printf '{}\n' > "$bravePolicy"
            braveInode="$(stat -c '%i' "$bravePolicy")"

            HOME="$TMP/noctalia-home" ${noctaliaBin} theme --theme-json "$decayPal" \
              --render "${braveTpl.input_path}:$braveState" >/dev/null
            jq -e '.BrowserThemeColor == "#151720"' "$braveState" >/dev/null
            XDG_STATE_HOME="$TMP/brave-state" BRAVE_THEME_POLICY="$bravePolicy" ${braveTpl.post_hook}
            jq -e '.BrowserThemeColor == "#151720"' "$bravePolicy" >/dev/null
            test "$(stat -c '%i' "$bravePolicy")" = "$braveInode"

            bmtime="$(stat -c '%Y.%y' "$bravePolicy")"
            XDG_STATE_HOME="$TMP/brave-state" BRAVE_THEME_POLICY="$bravePolicy" ${braveTpl.post_hook}
            test "$bmtime" = "$(stat -c '%Y.%y' "$bravePolicy")"

            # Missing/unwritable policy file exits 0 cleanly
            XDG_STATE_HOME="$TMP/brave-state" BRAVE_THEME_POLICY="$TMP/missing-policy.json" ${braveTpl.post_hook}

            # 14. blackshark-knob HID wheel coalescing, stale node-ID recovery, mute/media forwarding, and EOF handling
            mkdir -p "$TMP/knob-bin" "$TMP/knob-dev"
            mkfifo "$TMP/knob-dev/usb-1532_BlackShark_V2_Pro_PS_2.4_test-event-if03"
            printf '57\n' > "$TMP/pw-id"
            cat > "$TMP/knob-bin/pw-cli" <<'EOF'
            #!${pkgs.runtimeShell}
            test "$1" = "info" && test "$2" = "effect_output.blackshark_v2_pro"
            echo "remote 0: error id:80 res:-2: no global 84" >&2
            printf '\tid: %s\n\ttype: PipeWire:Interface:Node/3\n' "$(cat "$PW_ID_FILE")"
            EOF
            cat > "$TMP/knob-bin/wpctl" <<'EOF'
            #!${pkgs.runtimeShell}
            cur="$(cat "$PW_ID_FILE")"
            case " $* " in
              *" $cur "*) printf '%s\n' "$*" >> "$WPCTL_LOG"; exit 0 ;;
              *) exit 1 ;;
            esac
            EOF
            cat > "$TMP/knob-bin/playerctl" <<'EOF'
            #!${pkgs.runtimeShell}
            printf '%s\n' "$*" >> "$PLAYERCTL_LOG"
            EOF
            chmod +x "$TMP/knob-bin/pw-cli" "$TMP/knob-bin/wpctl" "$TMP/knob-bin/playerctl"

            : > "$TMP/wpctl.log"
            : > "$TMP/playerctl.log"
            PW_ID_FILE="$TMP/pw-id" WPCTL_LOG="$TMP/wpctl.log" PLAYERCTL_LOG="$TMP/playerctl.log" \
              BLACKSHARK_DEV_GLOB="$TMP/knob-dev/usb-1532_BlackShark_V2_Pro_PS_2.4_*-event-if03" \
              BLACKSHARK_ONCE=1 PATH="$TMP/knob-bin:$PATH" ${blacksharkKnobBin} &
            knobPid=$!

            python3 - "$TMP/knob-dev/usb-1532_BlackShark_V2_Pro_PS_2.4_test-event-if03" "$TMP/pw-id" "$TMP/wpctl.log" <<'PY'
            import os, pathlib, struct, sys, time

            fifo_path, pw_id_path, wpctl_log = sys.argv[1:4]
            ev = struct.Struct("llHHi")
            fd = os.open(fifo_path, os.O_WRONLY)
            # Burst 1: 3 wheel-up ticks (with key releases & EV_SYN) -> coalesced to +6% on node 57
            pkt1 = b"".join(
                ev.pack(0, 0, 1, 115, 1) + ev.pack(0, 0, 0, 0, 0) + ev.pack(0, 0, 1, 115, 0) + ev.pack(0, 0, 0, 0, 0)
                for _ in range(3)
            )
            os.write(fd, pkt1)
            deadline = time.monotonic() + 2.0
            while "set-volume -l 1.0 57 6%+" not in pathlib.Path(wpctl_log).read_text():
                assert time.monotonic() < deadline
                time.sleep(0.01)
            # Simulate WirePlumber restart recycling node ID 57 -> 99 inside the 2s cache window
            pathlib.Path(pw_id_path).write_text("99\n")
            # Burst 2: wheel-down press + autorepeat (-4%), mute press+release+repeat, play-pause, next
            pkt2 = (
                ev.pack(0, 0, 1, 114, 1) + ev.pack(0, 0, 1, 114, 2) + ev.pack(0, 0, 1, 114, 0)
                + ev.pack(0, 0, 1, 113, 1) + ev.pack(0, 0, 1, 113, 2) + ev.pack(0, 0, 1, 113, 0)
                + ev.pack(0, 0, 1, 164, 1) + ev.pack(0, 0, 1, 164, 2) + ev.pack(0, 0, 1, 164, 0)
                + ev.pack(0, 0, 1, 163, 1) + ev.pack(0, 0, 1, 163, 0)
            )
            os.write(fd, pkt2)
            os.close(fd)
            PY
            wait "$knobPid"
            grep -Fxq "set-mute 57 0" "$TMP/wpctl.log"
            grep -Fxq "set-volume -l 1.0 57 6%+" "$TMP/wpctl.log"
            grep -Fxq "set-mute 99 toggle" "$TMP/wpctl.log"
            grep -Fxq "set-volume -l 1.0 99 4%-" "$TMP/wpctl.log"
            test "$(grep -c '^set-mute 99 toggle$' "$TMP/wpctl.log")" -eq 1
            grep -Fxq "play-pause" "$TMP/playerctl.log"
            grep -Fxq "next" "$TMP/playerctl.log"
            test "$(wc -l < "$TMP/playerctl.log")" -eq 2

            touch "$out"
          '';
    };
}
