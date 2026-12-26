# agent-sandbox

Claude Code와 Codex를 돌리는 에이전트용 컨테이너 이미지입니다.

```sh
docker run -it --rm --init \
  -e CLAUDE_CODE_OAUTH_TOKEN \
  -e NTFY_TOKEN -e RUSTYPASTE_TOKEN \
  -v "$HOME/.config/codex:/home/agent/.config/codex-host" \
  -v "$PWD:/workspace" \
  ghcr.io/lewohy/agent-sandbox
```

`--init`은 에이전트가 남긴 좀비 프로세스를 정리합니다. `-e 이름`처럼 값 없이 쓰면 호스트 환경변수를 그대로 넘깁니다.

## GPU

`docker run`에 `--gpus=all`을 붙이면 entrypoint가 NVIDIA 드라이버 경로를 `LD_LIBRARY_PATH`와 `PATH`에 더합니다. entrypoint를 거치지 않는 `docker exec` 셸에는 적용되지 않습니다.

## MCP 서버

`gamut`(`https://mcp.g4mut.com/mcp`)이 Claude와 Codex에 미리 등록되어 있습니다. OAuth 로그인이 필요하므로 Claude는 `/mcp`에서 `gamut`을 골라 인증하고, Codex는 `codex mcp login gamut`을 실행합니다. 로그인 정보는 컨테이너 안에 저장되므로 컨테이너를 새로 띄우면 다시 로그인해야 합니다.

## 스킬

`manim-animation` 스킬이 Claude와 Codex에 들어 있어, 설명용 애니메이션을 mp4, webp, gif로 만들 수 있습니다. 이미지의 manim에는 LaTeX가 없고 수식은 Typst로 그립니다.

## 환경변수

모두 선택입니다. 없으면 해당 기능만 빠집니다.

### 인증

| 이름 | 설명 |
|---|---|
| `CLAUDE_CODE_OAUTH_TOKEN` | Claude Code 로그인 토큰. 호스트에서 `claude setup-token`으로 발급합니다. 없으면 컨테이너 안에서 `/login`을 해야 합니다. |

Codex는 환경변수 대신 호스트의 Codex 설정 폴더(`~/.config/codex`)를 `/home/agent/.config/codex-host`에 마운트해서 로그인합니다. 컨테이너는 그 폴더의 `auth.json`과 세션 기록(`sessions`, `archived_sessions`)만 링크해서 쓰고, `config.toml`이나 훅 같은 설정은 이미지에 들어 있는 것을 씁니다. 토큰이 갱신되면 호스트의 `auth.json`도 함께 바뀝니다.

`auth.json` 파일 하나만 마운트하면 Codex가 갱신한 토큰을 저장하지 못하므로 폴더째 마운트합니다.

Codex의 SQLite DB(스레드 목록, 메모리 등)는 컨테이너 안에 새로 만듭니다. 새 DB는 처음 열 때 세션 기록을 훑어 스레드 목록을 채우므로, 호스트 폴더를 다른 컴퓨터와 동기화해도 컨테이너를 띄울 때마다 모든 세션이 `codex resume` 목록에 들어옵니다. 대신 고정, 이름 변경, 메모리처럼 DB에만 있는 정보는 컨테이너를 새로 띄우면 사라집니다.

### 알림

Claude나 Codex가 응답을 마치거나 권한을 요청하면 ntfy로 알림을 보냅니다. 토픽은 각각 `claude`, `codex`로 고정입니다. 알림 본문에는 앞 100자만 넣고, 전체 메시지는 rustypaste에 올려 첨부합니다.

| 이름 | 기본값 | 설명 |
|---|---|---|
| `NTFY_TOKEN` | | ntfy 액세스 토큰. `claude`, `codex` 토픽 쓰기 권한이 있어야 합니다. 없으면 알림을 보내지 않습니다. |
| `RUSTYPASTE_TOKEN` | | rustypaste 인증 토큰. 없거나 업로드에 실패하면 첨부 없이 앞 900자를 알림 본문으로 보냅니다. ntfy 본문 한도(4KB) 때문에 그보다 긴 내용은 잘립니다. |
| `NTFY_URL` | `https://ntfy.lewohy.me` | ntfy 서버. 다른 서버를 쓸 때만 넘깁니다. |
| `RUSTYPASTE_URL` | `https://paste.lewohy.me` | rustypaste 서버. 다른 서버를 쓸 때만 넘깁니다. |

`NTFY_TOKEN`은 ntfy CLI가 원래 읽는 이름이라서, 컨테이너 안에서 `ntfy pub "$NTFY_URL/claude" "메시지"`처럼 토큰 없이 보낼 수 있습니다.

### 소유권

| 이름 | 설명 |
|---|---|
| `HOST_UID`, `HOST_GID` | 권한을 내릴 UID/GID. 없으면 마운트된 Claude 설정 폴더(`~/.config/claude/projects` 등), Codex 설정 폴더(`~/.config/codex-host` 등), `/workspace` 순으로 찾아 첫 번째 폴더의 소유자를 씁니다. root 소유 마운트는 건너뜁니다. 보통은 넣을 필요가 없습니다. |

`--user` 옵션으로 실행하면 홈 소유권을 맞출 수 없어서 시작하지 않습니다.
