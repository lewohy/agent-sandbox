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

          # 기본 manim은 LaTeX와 전체 기능판 ffmpeg가 딸려 와 1.7GB가 늘어나므로, 수식은 Typst로 그리게 하고 ffmpeg는 이미지에 있는 headless로 바꿔 약 540MB로 줄임
          # 직접 빌드하게 되므로 오래 걸리고 화면이 필요한 테스트는 건너뜀
          manimPython = pkgs.python3.override {
            packageOverrides = final: prev: {
              pyglet = prev.pyglet.override { ffmpeg-full = pkgs.ffmpeg-headless; };
              pydub = prev.pydub.override { ffmpeg = pkgs.ffmpeg-headless; };
              moderngl-window = prev.moderngl-window.overridePythonAttrs { doCheck = false; };
              manim = (prev.manim.override {
                ffmpeg = pkgs.ffmpeg-headless;
                texliveInfraOnly = { withPackages = _: pkgs.emptyDirectory; };
              }).overridePythonAttrs (old: {
                doCheck = false;
                dependencies = old.dependencies ++ [ final.typst ];
              });
            };
          };
          manim = manimPython.pkgs.toPythonApplication manimPython.pkgs.manim;

          # NixOS의 programs.nix-ld 모듈과 같은 구조를 프로필 안에 만듦
          # 일반 리눅스용 바이너리(uv가 받는 Python, manylinux 휠 등)가 share/nix-ld/lib의 라이브러리를 찾게 됨
          nixLdEnv = pkgs.buildEnv {
            name = "nix-ld-env";
            paths = with pkgs; [
              acl
              attr
              bzip2
              curl
              libsodium
              libssh
              libxml2
              openssl
              stdenv.cc.cc.lib
              util-linux.lib
              xz
              zlib
              zstd
            ];
            extraPrefix = "/share/nix-ld";
            pathsToLink = [ "/lib" ];
            ignoreCollisions = true;
            postBuild = ''
              ln -s ${pkgs.stdenv.cc.bintools.dynamicLinker} $out/share/nix-ld/lib/ld.so
              ln -s ${pkgs.nix-ld}/libexec/nix-ld $out/share/nix-ld/nix-ld
            '';
          };
        in {
          inherit pkgs;
          toolPackages = with pkgs; [
            biome
            bun
            claude-code
            clang
            clang-tools
            # - clang-format
            # - clang-tidy
            codex
            cmake
            delta
            # - diff, cmp
            diffutils
            fd
            # 화면이 없는 컨테이너라 ffplay와 GUI 의존성이 빠진 headless 빌드를 씀
            ffmpeg-headless
            file
            fish
            fzf
            gawk
            # - awk
            (lib.setPrio 20 gcc)
            gh
            git
            git-lfs
            gnumake
            gnupatch
            gnupg
            gnused
            # - sed
            jq
            kdePackages.qtdeclarative
            less
            lsb-release
            man-db
            manim
            meson
            neovim
            ninja
            nodejs_24
            # 훅과 에이전트가 쓰는 알림 CLI. NTFY_TOKEN 환경변수를 직접 읽음
            ntfy-sh
            pnpm
            poppler-utils
            procps
            ripgrep
            su-exec
            tinymist
            # 기본 출력에는 시간대 데이터가 없어 out을 지정함
            tzdata.out
            typst
            typstyle
            # touying 슬라이드를 html/pptx로 내보내는 touying-exporter (touying compile)
            python3Packages.touying
            unzip
            uv
            wget

            # 프로필에 포함해 GC 대상에서 빠지게 함
            nixLdEnv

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
