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


exec su-exec "$uid:$gid" "$@"
