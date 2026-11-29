FROM nixos/nix:latest

ARG TZ=Asia/Seoul
ARG UID=1000
ARG GID=1000

ENV TZ=${TZ} \
    HOME=/home/agent \
    USER=agent \
    EDITOR=nvim \
    VISUAL=nvim \
    COLORTERM=truecolor \
    CLAUDE_CONFIG_DIR=/home/agent/.config/claude \
    CODEX_HOME=/home/agent/.config/codex \
    TYPST_FONT_PATHS=/opt/agent-profile/share/fonts \
    PATH=/home/agent/.nix-profile/bin:/opt/agent-profile/bin:/nix/var/nix/profiles/default/bin:${PATH}

RUN mkdir -p /opt/agent-env /workspace "$CODEX_HOME" "$CLAUDE_CONFIG_DIR" \
    && chown -R "${UID}:${GID}" /workspace "$HOME"

# 컨테이너 안에서 nix shell/profile add를 플래그 없이 쓰도록 flakes를 기본으로 켬
RUN echo 'experimental-features = nix-command flakes' >> /etc/nix/nix.conf

WORKDIR /opt/agent-env
# flake.lock에 고정된 버전으로 설치. 도구 업데이트는 호스트에서 nix flake update 후 커밋
COPY flake.nix flake.lock ./

RUN nix --extra-experimental-features 'nix-command flakes' profile add --profile /opt/agent-profile path:/opt/agent-env

# nvim 설정은 flake input으로 받아 홈에 복사
# store 경로를 그대로 링크하면 읽기 전용이라 플러그인 매니저가 lock 파일을 갱신하지 못하므로, 복사한 뒤 쓰기 권한을 줌
RUN nvim_config="$(nix --extra-experimental-features 'nix-command flakes' \
    build --no-link --print-out-paths path:/opt/agent-env#nvim-config)" \
    && mkdir -p "$HOME/.config/nvim" \
    && cp -r "$nvim_config/." "$HOME/.config/nvim/" \
    && chmod -R u+w "$HOME/.config/nvim"

# sync는 lazy-lock.json을 무시하고 최신으로 올리므로, lock 버전대로 설치하는 install을 씀
RUN nvim --headless "+Lazy! install" +qa || true

RUN chown -R "${UID}:${GID}" "$HOME"

COPY --chown=${UID}:${GID} claude-config/ ${CLAUDE_CONFIG_DIR}/
COPY --chown=${UID}:${GID} codex-config/ ${CODEX_HOME}/

# root로 시작해 entrypoint에서 /workspace 소유자 UID/GID로 권한을 내린다
# git 체크아웃 환경에 따라 실행 권한이 빠질 수 있으므로 복사할 때 직접 지정
COPY --chmod=755 entrypoint.sh /usr/local/bin/entrypoint.sh
WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

CMD ["fish"]
