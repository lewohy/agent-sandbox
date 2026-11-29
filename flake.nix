{
  description = "Reproducible agent sandbox toolchain";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    nvim-config = {
      url = "github:lewohy/nvim";
      flake = false;
    };
  };

  outputs = { nixpkgs, nvim-config, ... }:
    let
      nvimConfigSrc = nvim-config;
      supportedSystems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      toolEnvironment = system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfreePredicate = pkg:
              builtins.elem (nixpkgs.lib.getName pkg) [
                "claude-code"
                "codex"
              ];
          };

          # nixpkgs에 없는 폰트라서 GitHub 릴리스 zip을 직접 받아 설치함
          jetendard = pkgs.stdenvNoCC.mkDerivation rec {
            pname = "jetendard";
            version = "0.1.0";
            src = pkgs.fetchurl {
              url = "https://github.com/kuskhan/jetendard/releases/download/v${version}/Jetendard-TTF.zip";
              hash = "sha256-OZq0FolcAd3B1D21CdeqfO3krSCfWXroY5xtAZTCsTM=";
            };
            nativeBuildInputs = [ pkgs.unzip ];
            sourceRoot = ".";
            installPhase = ''
              install -Dm644 ttf/*.ttf -t $out/share/fonts/truetype
            '';
          };
        in {
          inherit pkgs;
          toolPackages = with pkgs; [
            biome
            claude-code
            clang
            clang-tools
            # - clang-format
            # - clang-tidy
            codex
            cmake
            delta
            fd
            fish
            fzf
            gawk
            # - awk
            (lib.setPrio 20 gcc)
            gh
            git
            gnupg
            gnused
            # - sed
            jq
            kdePackages.qtdeclarative
            less
            lsb-release
            man-db
            meson
            neovim
            ninja
            nodejs_24
            pnpm
            poppler-utils
            procps
            ripgrep
            su-exec
            tinymist
            typst
            typstyle
            unzip
            wget

            # 폰트 (typst/tinymist는 TYPST_FONT_PATHS로 찾음)
            jetbrains-mono
            jetendard
            nanum
            nerd-fonts.jetbrains-mono
            noto-fonts-cjk-sans
            pretendard
          ];
        };
    in {
      packages = forAllSystems (system:
        let env = toolEnvironment system;
        in {
          default = env.pkgs.buildEnv {
            name = "agent-tools";
            paths = env.toolPackages;
          };

          nvim-config = env.pkgs.runCommandLocal "nvim-config" { } ''
            cp -r ${nvimConfigSrc} $out
          '';
        });

      devShells = forAllSystems (system:
        let env = toolEnvironment system;
        in {
          default = env.pkgs.mkShell {
            packages = env.toolPackages;

            shellHook = ''
              export SHELL=${env.pkgs.fish}/bin/fish
              export EDITOR=nvim
              export VISUAL=nvim
              export CLAUDE_CONFIG_DIR="''${CLAUDE_CONFIG_DIR:-$HOME/.config/claude}"
              export CODEX_HOME="''${CODEX_HOME:-$HOME/.config/codex}"
            '';
          };
        });
    };
}
