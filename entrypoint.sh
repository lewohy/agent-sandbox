#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "error: --user 옵션이 있으면 소유권을 맞출 수 없음" >&2
    exit 1
fi

uid="${HOST_UID:-$(stat -c %u /workspace)}"
gid="${HOST_GID:-$(stat -c %g /workspace)}"

if [ "$uid" -eq 0 ]; then
    # 마운트가 없거나 root 소유면 빌드 시 홈 소유자를 그대로 씀
    uid="$(stat -c %u "$HOME")"
    gid="$(stat -c %g "$HOME")"
fi

if [ "$(stat -c %u:%g "$HOME")" != "$uid:$gid" ]; then
    # -xdev로 홈 안에 바인드 마운트된 호스트 파일은 소유권을 바꾸지 않음
    find "$HOME" -xdev -exec chown -h "$uid:$gid" {} +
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

# su-exec는 /etc/passwd에서 찾은 홈으로 HOME을 덮어쓰고 못 찾으면 /로 바꾸는데, 이미지의 passwd에는 이 UID가 없으므로 이미지의 HOME을 다시 넘김
exec su-exec "$uid:$gid" env HOME="$HOME" "$@"
