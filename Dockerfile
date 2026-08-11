FROM nixos/nix:latest

ARG TZ=Asia/Seoul
ARG UID=1000
ARG GID=1000

# Nix가 빌드한 도구 프로필을 PATH에 넣는다. 컨테이너 실행 중에는 Nix를
# 호출하지 않으며, 일반 UID/GID 프로세스가 이 도구들을 직접 실행한다.
ENV TZ=${TZ} \
    HOME=/home/agent \
    USER=agent \
    EDITOR=nvim \
    VISUAL=nvim \
    COLORTERM=truecolor \
    CLAUDE_CONFIG_DIR=/home/agent/.config/claude \
    CODEX_HOME=/home/agent/.config/codex \
    PATH=/opt/agent-profile/bin:/nix/var/nix/profiles/default/bin:${PATH}

RUN mkdir -p /opt/agent-env /workspace "$CODEX_HOME" "$CLAUDE_CONFIG_DIR" \
    && chown -R "${UID}:${GID}" /workspace "$HOME"

WORKDIR /opt/agent-env
COPY flake.nix ./

RUN nix --extra-experimental-features 'nix-command flakes' flake update --flake /opt/agent-env \
    && nix --extra-experimental-features 'nix-command flakes' profile add --profile /opt/agent-profile path:/opt/agent-env

# --chown=UID:GID로 Codex 설정을 일반 실행 UID/GID 소유로 복사한다.
COPY --chown=${UID}:${GID} claude-config/ ${CLAUDE_CONFIG_DIR}/
COPY --chown=${UID}:${GID} codex-config/ ${CODEX_HOME}/

# 호스트와 UID/GID를 맞춘 숫자 사용자로 실행한다. /etc 계정 추가나 별도
# 엔트리포인트 스크립트는 필요하지 않다.
USER ${UID}:${GID}
WORKDIR /workspace

# 별도 명령이 없을 때 profile PATH의 fish를 실행한다.
CMD ["fish"]
