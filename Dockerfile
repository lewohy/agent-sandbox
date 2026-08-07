FROM node:24-trixie

ARG TZ=Asia/Seoul
# claude 버전
ARG CLAUDE_CODE_VERSION=latest
# clang-format 버전
ARG CLANG_FORMAT_VERSION=22

ENV TZ="$TZ"
ENV SHELL=/usr/bin/fish
ENV EDITOR=nvim
ENV VISUAL=nvim
ENV COLORTERM=truecolor

# claude config 경로
ENV CLAUDE_CONFIG_DIR=/home/node/.config/claude

# codex config 경로
ENV CODEX_HOME=/home/node/.config/codex

# pnpm 전역 설치 경로 및 PATH 설정 (pnpm으로 설치한 전역 바이너리  경로)
ENV PNPM_HOME=/home/node/.local/share/pnpm
ENV PATH=$PATH:$PNPM_HOME:$PNPM_HOME/bin

RUN apt-get update && apt-get install -y --no-install-recommends \
    less \
    git \
    procps \
    sudo \
    fzf \
    fish \
    man-db \
    unzip \
    gnupg2 \
    gh \
    jq \
    neovim \
    git-delta \
    wget \
    lsb-release \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# LLVM 공식 저장소를 통한 최신 안정 버전 clang-format 설치 (https://apt.llvm.org)
RUN wget -qO- https://apt.llvm.org/llvm-snapshot.gpg.key | tee /etc/apt/trusted.gpg.d/apt.llvm.org.asc >/dev/null \
    && echo "deb http://apt.llvm.org/trixie/ llvm-toolchain-trixie-${CLANG_FORMAT_VERSION} main" >/etc/apt/sources.list.d/llvm.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends clang-format-${CLANG_FORMAT_VERSION} \
    && update-alternatives --install /usr/bin/clang-format clang-format /usr/bin/clang-format-${CLANG_FORMAT_VERSION} 100 \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# node 유저에 passwordless sudo 설정
RUN echo "node ALL=(ALL) NOPASSWD:ALL" >/etc/sudoers.d/node \
    && chmod 0440 /etc/sudoers.d/node

# corepack enable은 /usr/local/bin에 심볼릭 링크를 생성하므로 root 권한으로 미리 실행
RUN corepack enable pnpm

# workspace 생성 및 권한 부여
RUN mkdir -p /workspace && chown -R node:node /workspace
WORKDIR /workspace

USER node

RUN mkdir -p "$CODEX_HOME" "$CLAUDE_CONFIG_DIR"

# tool
RUN pnpm add -g --dangerously-allow-all-builds \
    @biomejs/biome

# agent
RUN pnpm add -g --dangerously-allow-all-builds \
    @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION} \
    @openai/codex

CMD ["/usr/bin/fish"]
