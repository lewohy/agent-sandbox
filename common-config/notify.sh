#!/bin/sh
# 표준입력으로 받은 메시지를 ntfy로 보냄. Claude와 Codex 훅에서 async로 실행됨
# 첫 번째 인자는 알림 제목이며, 어느 에이전트가 보냈는지 구분하려고 받음
# 서버와 토큰은 이미지에 넣지 않고 컨테이너 실행 시 환경변수로 받음
#   NTFY_TOPIC         ntfy 서버와 토픽 (예: ntfy.example.com/claude). ntfy CLI가 직접 읽음
#   NTFY_TOKEN         ntfy 액세스 토큰. ntfy CLI가 직접 읽음
#   RUSTYPASTE_URL     전체 메시지를 올릴 rustypaste 서버 (예: https://paste.example.com)
#   RUSTYPASTE_TOKEN   rustypaste 인증 토큰

# 알림 본문은 앞부분만 보내고 전체는 첨부로 붙임
preview_chars=100
# 첨부 없이 보낼 때의 본문 길이. ntfy는 4096바이트가 넘는 본문을 첨부로 바꾸거나 첨부가 꺼진 서버에서는 거부하고, 4000바이트 근처에서도 CLI가 unexpected EOF로 실패하는 것을 확인함. 글자당 최대 4바이트로 잡아 3600바이트 아래로 맞춤
body_chars=900
attach_name=message.md
title=${1:-Agent}

# 토픽이 없으면 알림을 보낼 곳이 없으므로 조용히 끝냄
[ -n "${NTFY_TOPIC:-}" ] || exit 0

msg=$(cat)
short=$(printf '%s' "$msg" | jq -Rrs --argjson n "$preview_chars" '.[0:$n]')

url=
if [ -n "${RUSTYPASTE_URL:-}" ]; then
    url=$(printf '%s' "$msg" | curl -fsS -F "file=@-;filename=$attach_name" \
        ${RUSTYPASTE_TOKEN:+-H "Authorization: $RUSTYPASTE_TOKEN"} "$RUSTYPASTE_URL" | tr -d '[:space:]')
    # 업로드 실패 시 오류 문구가 URL 자리에 들어가지 않게 함
    case "$url" in
        http://* | https://*) ;;
        *) url= ;;
    esac
fi

if [ -n "$url" ]; then
    ntfy publish --quiet --title "$title" --markdown --attach "$url" --filename "$attach_name" --message "$short"
else
    # 첨부가 없으면 100자로는 내용을 알기 어려우므로 본문 한도까지 보냄
    body=$(printf '%s' "$msg" | jq -Rrs --argjson n "$body_chars" 'if length > $n then .[0:$n] + "…" else . end')
    ntfy publish --quiet --title "$title" --markdown --message "$body"
fi
