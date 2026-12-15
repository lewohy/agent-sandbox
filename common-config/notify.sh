#!/bin/sh
# 표준입력으로 받은 메시지를 ntfy로 보냄. Claude와 Codex 훅에서 async로 실행됨
# 첫 번째 인자는 에이전트 이름(Claude, Codex)이며 알림 제목으로 쓰고, 소문자로 바꿔 토픽으로 씀
# 서버 주소는 Dockerfile ENV 기본값을 쓰고, 토큰은 이미지에 넣지 않고 컨테이너 실행 시 환경변수로 받음
#   NTFY_URL           ntfy 서버
#   NTFY_TOKEN         ntfy 액세스 토큰. ntfy CLI가 직접 읽음
#   RUSTYPASTE_URL     전체 메시지를 올릴 rustypaste 서버
#   RUSTYPASTE_TOKEN   rustypaste 인증 토큰

# 알림 본문은 앞부분만 보내고 전체는 첨부로 붙임
preview_chars=100
# 첨부 없이 보낼 때의 본문 길이. ntfy는 4096바이트가 넘는 본문을 첨부로 바꾸거나 첨부가 꺼진 서버에서는 거부하고, 4000바이트 근처에서도 CLI가 unexpected EOF로 실패하는 것을 확인함. 글자당 최대 4바이트로 잡아 3600바이트 아래로 맞춤
body_chars=900
attach_name=message.md
title=${1:-Agent}
topic=$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]')

# 두 서버 모두 토큰 없이는 거부하므로, 토큰이 없으면 요청을 보내지 않고 조용히 끝냄
[ -n "${NTFY_URL:-}" ] && [ -n "${NTFY_TOKEN:-}" ] || exit 0
# ntfy CLI는 NTFY_TOPIC이 있으면 위치 인자를 토픽이 아닌 메시지로 읽으므로, 예전 설정이 남아 있어도 토픽이 바뀌지 않게 지움
unset NTFY_TOPIC

msg=$(cat)
short=$(printf '%s' "$msg" | jq -Rrs --argjson n "$preview_chars" '.[0:$n]')

url=
if [ -n "${RUSTYPASTE_URL:-}" ] && [ -n "${RUSTYPASTE_TOKEN:-}" ]; then
    url=$(printf '%s' "$msg" | curl -fsS -F "file=@-;filename=$attach_name" \
        -H "Authorization: $RUSTYPASTE_TOKEN" "$RUSTYPASTE_URL" | tr -d '[:space:]')
    # 업로드 실패 시 오류 문구가 URL 자리에 들어가지 않게 함
    case "$url" in
        http://* | https://*) ;;
        *) url= ;;
    esac
fi

if [ -n "$url" ]; then
    ntfy publish --quiet --title "$title" --markdown --attach "$url" --filename "$attach_name" --message "$short" "${NTFY_URL%/}/$topic"
else
    # 첨부가 없으면 100자로는 내용을 알기 어려우므로 본문 한도까지 보냄
    body=$(printf '%s' "$msg" | jq -Rrs --argjson n "$body_chars" 'if length > $n then .[0:$n] + "…" else . end')
    ntfy publish --quiet --title "$title" --markdown --message "$body" "${NTFY_URL%/}/$topic"
fi
