#!/bin/sh
# Claude Code 상태줄 스크립트. stdin으로 받은 세션 JSON을 한 줄로 요약해 출력함
# 예: Opus 5.5 high │  master* │ 󰢮 GPU │ 󰊤 lewohy │ ctx ███▍░░░░░░ 34% │ 5h ██████▏░░░ 62% 󰑓 10:46 · 7d ████████▊░ 88% 󰑓 12/16

# 구독 한도(rate_limits)는 구독 계정에서 첫 API 응답 뒤에만 들어오므로 없으면 그 부분을 생략함
fields=$(jq -r '[
  .model.display_name // "",
  .effort.level // "",
  .workspace.current_dir // .cwd // "",
  (.context_window.used_percentage // "" | tostring),
  (.rate_limits.five_hour.used_percentage // "" | tostring),
  (.rate_limits.five_hour.resets_at // "" | tostring),
  (.rate_limits.seven_day.used_percentage // "" | tostring),
  (.rate_limits.seven_day.resets_at // "" | tostring)
] | join("\u001f")')

# 빈 필드가 합쳐지지 않도록 공백이 아닌 구분자(US, 0x1f)로 나눔
IFS=$(printf '\037') read -r model effort dir ctx five five_reset week week_reset <<EOF
$fields
EOF

# Catppuccin Mocha 팔레트. 다른 flavor를 쓰려면 아래 hex 값만 바꾸면 됨
# https://catppuccin.com/palette
c_mauve=cba6f7
c_pink=f5c2e7
c_blue=89b4fa
c_green=a6e3a1
c_yellow=f9e2af
c_red=f38ba8
c_subtext0=a6adc8
c_overlay1=7f849c
c_overlay0=6c7086
c_surface1=45475a

# hex 색을 24비트 전경색 이스케이프로 바꿈
fg() {
    h=$1
    rest=${h#??}
    printf '\033[38;2;%d;%d;%dm' "0x${h%????}" "0x${rest%??}" "0x${h#????}"
}

reset=$(printf '\033[0m')
sep=" $(fg $c_overlay0)│${reset} "

# 막대 칸 수. 10칸이라 한 칸이 10%임. 한 칸을 8단계 블록 문자로 나눠 1/8칸 단위로 그림
bar_width=10

# 브랜치 앞 아이콘. Nerd Font의 git 브랜치 기호(U+E0A0)임
branch_icon=$(printf '\356\202\240')

# 리셋 시각 앞 아이콘. Nerd Font의 reload 기호(U+F0453, nf-md-reload)임
reset_icon=$(printf '\363\260\221\223')

# GPU 아이콘. Nerd Font의 expansion card 기호(U+F08AE, nf-md-expansion_card)임
gpu_icon=$(printf '\363\260\242\256')

# GitHub 아이콘. Nerd Font의 github 기호(U+F02A4, nf-md-github)임
gh_icon=$(printf '\363\260\212\244')

# 사용률을 막대와 숫자로 그림. 색은 50% 미만 초록, 80% 미만 노랑, 그 이상 빨강
bar() {
    p=${1%.*}
    [ "$p" -gt 100 ] && p=100
    if [ "$p" -ge 80 ]; then c=$c_red; elif [ "$p" -ge 50 ]; then c=$c_yellow; else c=$c_green; fi
    c=$(fg "$c")
    eighths=$((p * bar_width * 8 / 100))
    filled=""
    i=0
    while [ "$i" -lt $((eighths / 8)) ]; do
        filled="$filled█"
        i=$((i + 1))
    done
    case $((eighths % 8)) in
        1) part="▏" ;; 2) part="▎" ;; 3) part="▍" ;; 4) part="▌" ;;
        5) part="▋" ;; 6) part="▊" ;; 7) part="▉" ;; *) part="" ;;
    esac
    [ -n "$part" ] && i=$((i + 1))
    empty=""
    while [ "$i" -lt "$bar_width" ]; do
        empty="$empty░"
        i=$((i + 1))
    done
    printf '%s%s%s%s%s%s %s%s%%%s' "$c" "$filled" "$part" "$(fg $c_surface1)" "$empty" "$reset" "$c" "$p" "$reset"
}

# 막대 앞의 항목 이름
label() {
    printf '%s%s%s' "$(fg $c_subtext0)" "$1" "$reset"
}

out="$(fg $c_mauve)$model$reset"
[ -n "$effort" ] && out="$out $(fg $c_overlay1)$effort$reset"

if [ -n "$dir" ]; then
    # /workspace가 다른 사용자 소유로 마운트되면 dubious ownership 오류가 남. 하위 폴더에서도 저장소 루트를 읽을 수 있도록 이 조회에서만 검사를 끔
    branch=$(git -c safe.directory="*" -C "$dir" --no-optional-locks branch --show-current 2>/dev/null)
    # 커밋이 없는 새 저장소에서는 HEAD가 없어 실패하므로 비어 있으면 해시를 생략함
    head=$(git -c safe.directory="*" -C "$dir" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
    # detached HEAD면 브랜치 이름이 비므로 해시만 보여 줌
    if [ -n "$branch" ] || [ -n "$head" ]; then
        dirty=$(git -c safe.directory="*" -C "$dir" --no-optional-locks status --porcelain 2>/dev/null | head -n 1)
        [ -n "$dirty" ] && branch="$branch*"
        out="$out$sep$(fg $c_pink)$branch_icon $branch$reset"
        [ -n "$head" ] && out="$out $(fg $c_overlay1)$head$reset"
    fi
fi

# docker run --gpus로 GPU를 넘기면 장치 파일이 생기므로 그 존재만 확인함. WSL2는 /dev/dxg, 리눅스는 /dev/nvidia0임
# 상태줄은 메시지마다 다시 그려지므로 nvidia-smi처럼 느린 조회는 하지 않음
if [ -e /dev/nvidia0 ] || [ -e /dev/dxg ]; then
    out="$out$sep$(fg $c_green)$gpu_icon GPU$reset"
fi

# gh 로그인 계정. gh auth status는 토큰을 확인하려고 네트워크를 쓰므로, 로컬 설정에 저장된 계정 이름만 읽음
# 그래서 만료되거나 취소된 토큰도 로그인된 것으로 보임
gh_user=$(gh config get -h github.com user 2>/dev/null)
if [ -n "$gh_user" ]; then
    out="$out$sep$(fg $c_blue)$gh_icon $gh_user$reset"
elif [ -n "$GH_TOKEN" ] || [ -n "$GITHUB_TOKEN" ]; then
    # 환경변수 토큰은 계정 이름을 알려면 API를 불러야 하므로 토큰 방식이라는 것만 표시함
    out="$out$sep$(fg $c_blue)$gh_icon token$reset"
else
    out="$out$sep$(fg $c_red)$gh_icon$reset"
fi

[ -n "$ctx" ] && out="$out$sep$(label ctx) $(bar "$ctx")"

limits=""
if [ -n "$five" ]; then
    limits="$(label 5h) $(bar "$five")"
    [ -n "$five_reset" ] && limits="$limits $(fg $c_overlay1)$reset_icon $(date -d "@$five_reset" +%H:%M)$reset"
fi
if [ -n "$week" ]; then
    [ -n "$limits" ] && limits="$limits $(fg $c_overlay0)·$reset "
    limits="$limits$(label 7d) $(bar "$week")"
    [ -n "$week_reset" ] && limits="$limits $(fg $c_overlay1)$reset_icon $(date -d "@$week_reset" +%m/%d)$reset"
fi
[ -n "$limits" ] && out="$out$sep$limits"

printf '%s\n' "$out"
