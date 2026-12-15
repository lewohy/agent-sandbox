# agent-sandbox

Claude Code와 Codex를 돌리는 에이전트용 컨테이너 이미지입니다.

```sh
docker run -it --rm \
  -e CLAUDE_CODE_OAUTH_TOKEN \
  -e NTFY_URL -e NTFY_TOKEN \
  -e RUSTYPASTE_URL -e RUSTYPASTE_TOKEN \
  -v "$HOME/.config/codex/auth.json:/home/agent/.config/codex/auth.json" \
  -v "$PWD:/workspace" \
  ghcr.io/lewohy/agent-sandbox
```

`-e 이름`처럼 값 없이 쓰면 호스트 환경변수를 그대로 넘깁니다.

## 환경변수

모두 선택입니다. 없으면 해당 기능만 빠집니다.

### 인증

| 이름 | 설명 |
|---|---|
| `CLAUDE_CODE_OAUTH_TOKEN` | Claude Code 로그인 토큰. 호스트에서 `claude setup-token`으로 발급합니다. 없으면 컨테이너 안에서 `/login`을 해야 합니다. |

Codex는 환경변수 대신 호스트의 `~/.config/codex/auth.json`을 마운트해서 로그인합니다.

### 알림

Claude나 Codex가 응답을 마치거나 권한을 요청하면 ntfy로 알림을 보냅니다. 토픽은 각각 `claude`, `codex`로 고정입니다. 알림 본문에는 앞 100자만 넣고, 전체 메시지는 rustypaste에 올려 첨부합니다.

| 이름 | 예시 | 설명 |
|---|---|---|
| `NTFY_URL` | `https://ntfy.example.com` | 알림을 보낼 ntfy 서버. 없으면 알림을 보내지 않습니다. |
| `NTFY_TOKEN` | `tk_...` | ntfy 액세스 토큰. `claude`, `codex` 토픽에 쓰기 권한이 필요할 때만 넣습니다. |
| `RUSTYPASTE_URL` | `https://paste.example.com` | 전체 메시지를 올릴 rustypaste 서버. 없거나 업로드에 실패하면 첨부 없이 앞 900자를 알림 본문으로 보냅니다. ntfy 본문 한도(4KB) 때문에 그보다 긴 내용은 잘립니다. |
| `RUSTYPASTE_TOKEN` | | rustypaste 인증 토큰. 서버에 `auth_tokens`를 설정했을 때만 넣습니다. |

`NTFY_TOKEN`은 ntfy CLI가 원래 읽는 이름이라서, 컨테이너 안에서 `ntfy pub "$NTFY_URL/claude" "메시지"`처럼 토큰 없이 보낼 수 있습니다.

### 소유권

| 이름 | 설명 |
|---|---|
| `HOST_UID`, `HOST_GID` | 권한을 내릴 UID/GID. 없으면 `/workspace` 마운트 소유자를 씁니다. 보통은 넣을 필요가 없습니다. |

`--user` 옵션으로 실행하면 홈 소유권을 맞출 수 없어서 시작하지 않습니다.
