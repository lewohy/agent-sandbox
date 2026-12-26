#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "error: --user 옵션이 있으면 소유권을 맞출 수 없음" >&2
    exit 1
fi

root_dev="$(stat -c %d /)"

# 이미지 안의 폴더는 루트와 장치 번호가 같으므로, 다르면 마운트된 것으로 봄
is_mounted() {
    [ -d "$1" ] && [ "$(stat -c %d "$1")" != "$root_dev" ]
}

# 대화 기록 폴더는 권한이 700이라 소유자가 다르면 읽지도 못하므로, 에이전트 설정 쪽 마운트의 소유자를 먼저 따르고 /workspace는 그런 마운트가 없을 때만 봄
# 마운트되지 않은 폴더의 소유자는 빌드 시 UID라 호스트와 무관하고, root 소유 마운트는 권한을 내릴 대상이 못 되므로 건너뜀
# 기준으로 삼을 마운트가 없으면 빌드 시 홈 소유자를 그대로 씀
owner_uid="$(stat -c %u "$HOME")"
owner_gid="$(stat -c %g "$HOME")"
for dir in "$CLAUDE_CONFIG_DIR/projects" "$CLAUDE_CONFIG_DIR" "${CODEX_HOST_HOME:-}" "$CODEX_HOME" /workspace; do
    if is_mounted "$dir" && [ "$(stat -c %u "$dir")" -ne 0 ]; then
        owner_uid="$(stat -c %u "$dir")"
        owner_gid="$(stat -c %g "$dir")"
        break
    fi
done

uid="${HOST_UID:-$owner_uid}"
gid="${HOST_GID:-$owner_gid}"

if [ "$uid" -eq 0 ]; then
    # HOST_UID로 0을 넘겨도 root로 실행하지 않고 빌드 시 홈 소유자를 씀
    uid="$(stat -c %u "$HOME")"
    gid="$(stat -c %g "$HOME")"
fi

if [ "$(stat -c %u:%g "$HOME")" != "$uid:$gid" ]; then
    # overlayfs에서는 소유자만 바꿔도 파일 내용이 통째로 복사돼 시작이 느려지므로 홈 폴더 하나만 바꿈. 안쪽은 빌드 시 누구나 쓸 수 있는 권한으로 만들어 둠
    # nix가 홈 폴더의 소유자를 확인하므로 이 한 번은 필요함
    chown "$uid:$gid" "$HOME"
fi

# /workspace를 마운트하지 않으면 빌드 시 UID 소유로 남아 쓸 수 없으므로 맞춤. 마운트된 호스트 폴더의 소유권은 바꾸지 않음
if ! is_mounted /workspace; then
    chown "$uid:$gid" /workspace
fi

# ssh처럼 UID로 유저 정보를 찾는 프로그램은 등록되지 않은 UID면 실패하므로 실행 유저를 추가함
if ! cut -d: -f3 /etc/group | grep -qx "$gid"; then
    echo "$USER:x:$gid:" >>/etc/group
fi
if ! cut -d: -f3 /etc/passwd | grep -qx "$uid"; then
    echo "$USER:x:$uid:$gid::$HOME:/bin/sh" >>/etc/passwd
fi

# 호스트 Codex 폴더를 CODEX_HOST_HOME에 마운트했으면 인증과 세션 기록만 그쪽을 쓰고, 설정은 이미지의 CODEX_HOME 것을 그대로 씀
# Codex는 링크를 따라가 실제 파일 옆에서 rename으로 저장하므로, 토큰을 갱신하면 호스트 파일이 바뀌고 링크는 유지됨
# auth.json만 파일로 마운트하면 그 위로 rename을 할 수 없어서 갱신한 토큰을 저장하지 못하므로 폴더째 마운트하게 함
# SQLite DB는 링크하지 않고 컨테이너 안에 새로 만듦. 새 DB는 처음 열 때 sessions를 훑어 스레드 목록을 채우므로, 다른 호스트에서 동기화된 세션도 컨테이너를 띄울 때마다 목록에 들어옴
host_home="${CODEX_HOST_HOME:-}"
if [ -n "$host_home" ] && [ -d "$host_home" ]; then
    for name in auth.json sessions archived_sessions; do
        if [ -e "$CODEX_HOME/$name" ] || [ -L "$CODEX_HOME/$name" ]; then
            continue
        fi
        # 대상 폴더가 없으면 끊긴 링크 위로 Codex가 폴더를 만들려다 File exists로 실패해 대화 기록을 저장하지 못하므로 미리 만듦
        # 호스트에 root 소유 폴더가 생기지 않게 권한을 내려서 만들고, 못 만들면 링크하지 않고 컨테이너 안에 기록하게 둠
        if [ "$name" != auth.json ] && ! su-exec "$uid:$gid" mkdir -p "$host_home/$name"; then
            echo "warning: $host_home/$name 폴더를 만들지 못해 세션 기록을 컨테이너 안에 둠" >&2
            continue
        fi
        ln -s "$host_home/$name" "$CODEX_HOME/$name"
        chown -h "$uid:$gid" "$CODEX_HOME/$name"
    done
fi

# store는 root 소유라 권한을 내린 뒤에는 직접 쓸 수 없으므로, root로 nix-daemon을 띄우고 데몬을 거쳐 쓰게 함
nix_socket=/nix/var/nix/daemon-socket/socket
nix-daemon >/tmp/nix-daemon.log 2>&1 &
i=0
while [ ! -S "$nix_socket" ] && [ "$i" -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
done
if [ -S "$nix_socket" ]; then
    export NIX_REMOTE=daemon
else
    echo "warning: nix-daemon이 시작되지 않음 (/tmp/nix-daemon.log 확인)" >&2
fi

# GPU를 넘기면 NVIDIA 런타임이 드라이버를 아래 폴더에 넣지만 nix 프로그램의 로더는 그곳을 찾지 않으므로 경로를 더함
# WSL 드라이버 폴더 이름은 드라이버마다 달라서 Dockerfile ENV로 고정할 수 없음
if [ -e /dev/nvidiactl ] || [ -e /dev/dxg ]; then
    for dir in /usr/lib64 /usr/lib/wsl/lib /usr/lib/wsl/drivers/nv*; do
        [ -d "$dir" ] || continue
        LD_LIBRARY_PATH="${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}$dir"
        # WSL은 nvidia-smi도 이 폴더에 있음
        if [ -x "$dir/nvidia-smi" ]; then
            PATH="$PATH:$dir"
        fi
    done
    # 리눅스 호스트는 nvidia-smi가 /usr/bin에 들어옴
    PATH="$PATH:/usr/bin"
    export LD_LIBRARY_PATH="${LD_LIBRARY_PATH:-}" PATH
fi

# su-exec는 /etc/passwd에서 찾은 홈으로 HOME을 덮어쓰고 못 찾으면 /로 바꿈. 실행 UID가 nixbld처럼 이미 있던 유저와 겹치면 홈이 다르므로 이미지의 HOME을 다시 넘김
exec su-exec "$uid:$gid" env HOME="$HOME" "$@"
