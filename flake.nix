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

          # typst.withPackages는 TYPST_PACKAGE_CACHE_PATH를 읽기 전용 store로 고정해서 다른 패키지를 내려받지 못하게 됨
          # 그래서 패키지 데이터 경로(TYPST_PACKAGE_PATH) 구조로 따로 만들고, 캐시는 그대로 ~/.cache/typst를 쓰게 함
          typstPackageEnv = pkgs.buildEnv {
            name = "typst-package-env";
            paths = pkgs.lib.closePropagation (with pkgs.typstPackages; [
              touying
            ]);
            pathsToLink = [ "/lib/typst-packages" ];
            postBuild = ''
              mkdir -p $out/share/typst/packages
              mv $out/lib/typst-packages $out/share/typst/packages/preview
              rmdir $out/lib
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
            fd
            fish
            fzf
            gawk
            # - awk
            (lib.setPrio 20 gcc)
            gh
            git
            git-lfs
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
            # typst 패키지 (typst/tinymist는 TYPST_PACKAGE_PATH로 찾음)
            typstPackageEnv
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
