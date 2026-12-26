FROM nixos/nix:latest

ARG TZ=Asia/Seoul
ARG UID=1000
ARG GID=1000
# 전역 Python 버전. 패치 버전은 flake.lock에 고정된 uv가 아는 최신으로 정해짐
ARG PYTHON_VERSION=3.14

ENV TZ=${TZ} \
    HOME=/home/agent \
    USER=agent \
    EDITOR=nvim \
    VISUAL=nvim \
    COLORTERM=truecolor \
    CLAUDE_CONFIG_DIR=/home/agent/.config/claude \
    CODEX_HOME=/home/agent/.config/codex \
    CODEX_HOST_HOME=/home/agent/.config/codex-host \
    TYPST_FONT_PATHS=/opt/agent-profile/share/fonts \
    TZDIR=/opt/agent-profile/share/zoneinfo \
    NIX_LD=/opt/agent-profile/share/nix-ld/lib/ld.so \
    NIX_LD_LIBRARY_PATH=/opt/agent-profile/share/nix-ld/lib \
    PATH=/home/agent/.local/bin:/home/agent/.nix-profile/bin:/opt/agent-profile/bin:/nix/var/nix/profiles/default/bin:${PATH}

# 알림 훅이 쓰는 서버 주소. 비밀이 아니므로 이미지에 넣고, 토큰만 실행 시 환경변수로 받음
ENV NTFY_URL=https://ntfy.lewohy.me \
    RUSTYPASTE_URL=https://paste.lewohy.me

RUN mkdir -p /opt/agent-env /workspace "$CODEX_HOME" "$CLAUDE_CONFIG_DIR" \
    && chown -R "${UID}:${GID}" /workspace "$HOME"

# passwd와 group이 읽기 전용 store로 가는 링크라서, entrypoint가 실행 유저를 추가할 수 있게 실제 파일로 바꿈
RUN for file in /etc/passwd /etc/group; do \
        cp --remove-destination "$(readlink -f "$file")" "$file" && chmod 644 "$file" || exit 1; \
    done

# 컨테이너 안에서 nix shell/profile add를 플래그 없이 쓰도록 flakes를 기본으로 켬
RUN echo 'experimental-features = nix-command flakes' >> /etc/nix/nix.conf

WORKDIR /opt/agent-env
# flake.lock에 고정된 버전으로 설치. 도구 업데이트는 호스트에서 nix flake update 후 커밋
COPY flake.nix flake.lock ./

RUN nix --extra-experimental-features 'nix-command flakes' profile add --profile /opt/agent-profile path:/opt/agent-env

# 시간대 데이터가 없으면 TZ를 지정해도 UTC로 동작함. glibc는 TZDIR을 보지만 Python zoneinfo 등은 표준 경로만 보므로 링크도 둠
# 베이스 이미지의 /usr/share는 없는 폴더를 가리키는 링크라 쓸 수 없어서 /etc/zoneinfo에 둠
RUN ln -s "$TZDIR" /etc/zoneinfo

# git-lfs 필터를 agent 사용자 ~/.gitconfig에 등록함
# nix git의 시스템 설정 파일은 읽기 전용 store 안에 있어서 --system은 쓸 수 없음
RUN git lfs install --skip-repo

# 일반 리눅스용 바이너리가 찾는 로더 경로에 nix-ld를 연결함
# 이미지에는 /lib64 자체가 없어서 덮어쓰는 파일은 없음
RUN case "$(uname -m)" in \
        x86_64) ldso=/lib64/ld-linux-x86-64.so.2 ;; \
        aarch64) ldso=/lib/ld-linux-aarch64.so.1 ;; \
        *) echo "error: 지원하지 않는 아키텍처 $(uname -m)" >&2; exit 1 ;; \
    esac \
    && mkdir -p "$(dirname "$ldso")" \
    && ln -s /opt/agent-profile/share/nix-ld/nix-ld "$ldso"

# 전역 Python은 uv로 설치하고 python/python3 실행 파일을 ~/.local/bin에 둠
RUN uv python install --default "$PYTHON_VERSION" \
    && python3 --version \
    && uv cache clean

# nvim 설정은 flake input으로 받아 홈에 복사
# store 경로를 그대로 링크하면 읽기 전용이라 플러그인 매니저가 lock 파일을 갱신하지 못하므로, 복사한 뒤 쓰기 권한을 줌
RUN nvim_config="$(nix --extra-experimental-features 'nix-command flakes' \
    build --no-link --print-out-paths path:/opt/agent-env#nvim-config)" \
    && mkdir -p "$HOME/.config/nvim" \
    && cp -r "$nvim_config/." "$HOME/.config/nvim/" \
    && chmod -R u+w "$HOME/.config/nvim"

# sync는 lazy-lock.json을 무시하고 최신으로 올리므로, lock 버전대로 설치하는 install을 씀
RUN nvim --headless "+Lazy! install" +qa || true

# 플러그인 폴더는 실행 UID와 소유자가 다를 수 있어 git이 dubious ownership으로 거부하므로 예외로 등록함
RUN git config --global --add safe.directory "$HOME/.local/share/nvim/lazy/*"
# 호스트에서 마운트한 작업 폴더도 소유자가 다를 수 있음. WSL에서는 root 소유로 보임
RUN git config --global --add safe.directory /workspace \
    && git config --global --add safe.directory "/workspace/*"

# entrypoint가 홈 안쪽의 소유자는 바꾸지 않으므로, 어떤 UID로 실행해도 쓸 수 있게 소유자 권한을 그룹과 기타에 똑같이 줌
# 레이어에 같은 파일이 두 번 저장되지 않게 chown과 한 RUN에서 처리함
RUN chown -R "${UID}:${GID}" "$HOME" \
    && chmod -R go=u "$HOME"

COPY --chown=${UID}:${GID} claude-config/ ${CLAUDE_CONFIG_DIR}/
COPY --chown=${UID}:${GID} codex-config/ ${CODEX_HOME}/
# 두 에이전트의 전역 지침은 내용이 같으므로 한 파일을 각 도구가 읽는 이름으로 복사함
COPY --chown=${UID}:${GID} common-config/instructions.md ${CLAUDE_CONFIG_DIR}/CLAUDE.md
COPY --chown=${UID}:${GID} common-config/instructions.md ${CODEX_HOME}/AGENTS.md
# 알림 스크립트도 두 에이전트 훅이 같이 쓰므로 양쪽 설정 폴더에 복사함
COPY --chown=${UID}:${GID} common-config/notify.sh ${CLAUDE_CONFIG_DIR}/notify.sh
COPY --chown=${UID}:${GID} common-config/notify.sh ${CODEX_HOME}/notify.sh
# 스킬 형식이 같으므로 한 벌을 두 에이전트가 읽는 위치에 복사함
COPY --chown=${UID}:${GID} common-config/skills/ ${CLAUDE_CONFIG_DIR}/skills/
COPY --chown=${UID}:${GID} common-config/skills/ ${CODEX_HOME}/skills/
# fontconfig를 쓰는 프로그램이 이미지의 폰트를 찾게 함. typst는 이 파일 대신 TYPST_FONT_PATHS를 씀
COPY common-config/fonts.conf /etc/fonts/fonts.conf
# codex를 훅 승인 없이 실행하는 래퍼. PATH 맨 앞인 ~/.local/bin에 둬서 nix 프로필의 codex보다 먼저 찾게 함
COPY --chown=${UID}:${GID} --chmod=755 bin/codex ${HOME}/.local/bin/codex
# 위에서 복사한 파일은 앞의 chmod 뒤에 들어왔으므로 다시 권한을 맞춤
RUN chmod -R go=u "$CLAUDE_CONFIG_DIR" "$CODEX_HOME" "$HOME/.local/bin/codex"

# root로 시작해 entrypoint에서 마운트된 에이전트 설정 폴더(없으면 /workspace) 소유자 UID/GID로 권한을 내린다
# git 체크아웃 환경에 따라 실행 권한이 빠질 수 있으므로 복사할 때 직접 지정
COPY --chmod=755 entrypoint.sh /usr/local/bin/entrypoint.sh
WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

CMD ["fish"]
