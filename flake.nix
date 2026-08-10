{
  description = "Reproducible agent sandbox toolchain";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { nixpkgs, ... }:
    let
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
        in {
          inherit pkgs;
          toolPackages = with pkgs; [
            biome
            claude-code
            clang-tools
            codex
            delta
            fish
            fzf
            gh
            git
            gnupg
            jq
            less
            lsb-release
            man-db
            neovim
            nodejs_24
            pnpm
            procps
            unzip
            wget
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
