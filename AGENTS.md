# AGENTS.md

Claude Code와 Codex를 돌리는 에이전트용 컨테이너 이미지(`ghcr.io/lewohy/agent-sandbox`)를 만드는 저장소입니다.

## 구조

| 경로 | 역할 |
|---|---|
| `Dockerfile` | `nixos/nix` 위에 도구, Python, nvim 설정, 에이전트 설정을 올려 이미지를 만듦 |
| `flake.nix`, `flake.lock` | 이미지에 들어가는 도구 목록(`toolPackages`)과 버전 고정 |
| `entrypoint.sh` | root로 시작해 마운트된 에이전트 설정 폴더(`$CLAUDE_CONFIG_DIR/projects`, `$CODEX_HOST_HOME` 등, 없으면 `/workspace`) 소유자 UID/GID에 맞춰 홈 폴더 하나의 소유권만 바꾸고(안쪽은 `Dockerfile`에서 누구나 쓸 수 있게 해 둠) `/etc/passwd`에 실행 유저를 추가하고, `$CODEX_HOST_HOME`이 마운트돼 있으면 `$CODEX_HOME`의 `auth.json`과 세션 폴더를 그쪽으로 링크한 뒤, nix-daemon을 띄우고, GPU가 있으면 드라이버 경로를 `LD_LIBRARY_PATH`와 `PATH`에 더하고 `su-exec`로 권한을 내림 |
| `claude-config/` | 이미지의 `$CLAUDE_CONFIG_DIR`(`/home/agent/.config/claude`)로 통째로 복사됨 |
| `codex-config/` | 이미지의 `$CODEX_HOME`(`/home/agent/.config/codex`)로 통째로 복사됨 |
| `common-config/instructions.md` | 두 에이전트 공통 전역 지침. `$CLAUDE_CONFIG_DIR/CLAUDE.md`와 `$CODEX_HOME/AGENTS.md`로 복사됨 |
| `common-config/fonts.conf` | fontconfig 설정. 이미지의 `/etc/fonts/fonts.conf`로 복사됨 |
| `common-config/skills/` | 두 에이전트 공통 스킬. Codex는 기본값으로 스킬 이름만 모델에 보여주므로 이름만으로 용도가 드러나게 지음. `$CLAUDE_CONFIG_DIR/skills`와 `$CODEX_HOME/skills`로 복사됨. `manim-animation` 스킬은 `flake.nix`에서 LaTeX를 뺀 manim을 전제로 하므로 구성을 바꾸면 함께 고침 |
| `common-config/notify.sh` | 두 에이전트 공통 알림 스크립트. `$CLAUDE_CONFIG_DIR`와 `$CODEX_HOME`에 복사됨 |
| `bin/codex` | `~/.local/bin/codex`로 복사되는 래퍼. 사용자 범위 훅을 승인 없이 실행하려고 `--dangerously-bypass-hook-trust`를 붙여 실제 codex를 부름 |
| `.github/workflows/publish-image.yml` | `v*` 태그를 푸시하면 이미지를 빌드하고 smoke test 후 GHCR에 올림 |
| `README.md` | 이미지 사용법과 컨테이너 실행 시 넘기는 환경변수 정의 |
| `.vscode/tasks.json` | 로컬 `docker build`/`docker run` 작업. `test/`를 `/workspace`로 마운트함 |

`common-config/instructions.md`는 이 저장소 작업 규칙이 아니라 **이미지 안 에이전트의 전역 지침**입니다. Codex가 작업 폴더 안의 `AGENTS.md`를 그 폴더 규칙으로 읽으므로 저장소 안에서는 `AGENTS.md`/`CLAUDE.md` 이름을 쓰지 않습니다. 이 저장소에 대한 규칙은 이 파일에 적습니다.

## 작업 규칙

- 도구 추가나 제거는 `flake.nix`의 `toolPackages`에서 합니다. 버전 업데이트는 호스트에서 `nix flake update` 후 `flake.lock`을 커밋합니다.
- 고정값(경로, 이름, 버전 기본값)은 `Dockerfile`의 `ARG`/`ENV`나 스크립트 상수로 둡니다.
- 이미지 안 설정 경로는 하드코딩하지 말고 `$CLAUDE_CONFIG_DIR`, `$CODEX_HOME`를 씁니다.
- 셸 스크립트는 POSIX `sh`로 작성합니다. 실행 권한이 Windows 체크아웃에서 빠질 수 있으므로 `COPY --chmod`로 지정하거나 `sh 스크립트` 형태로 호출합니다. 줄바꿈은 `.gitattributes`로 LF를 고정합니다.
- 주석은 한국어로 쓰고 `~함`/`~됨`으로 끝냅니다. 왜 그렇게 했는지를 적고, 문장 중간에서 줄을 바꾸지 않습니다.
- `claude-config/settings.json`은 실제 사용자 설정입니다. 기존 훅 같은 내용을 지우거나 다시 포맷하지 말고 필요한 키만 추가합니다.

## 상태줄 (`claude-config/statusline.sh`)

`settings.json`의 `statusLine`이 `sh "$CLAUDE_CONFIG_DIR/statusline.sh"`로 실행합니다. 모델과 effort, git 브랜치, GPU 여부, gh 계정, 컨텍스트 사용률, 5시간/주간 한도를 한 줄로 표시합니다.

- 상태줄은 메시지마다 다시 그려지므로 네트워크나 느린 명령(`gh auth status`, `nvidia-smi`)을 쓰지 않습니다.
- 색은 Catppuccin Mocha 팔레트 변수(`c_*`)만 씁니다.
- 아이콘은 Nerd Font 글자를 소스에 직접 넣지 않고 `printf '\NNN'` UTF-8 바이트로 적고, 주석에 코드와 이름(예: `U+F02A4, nf-md-github`)을 남깁니다. 가능하면 md 세트로 통일합니다.
- 한도 정보(`rate_limits`)는 구독 계정에서 첫 API 응답 뒤에만 들어오므로 없을 때도 출력이 깨지지 않아야 합니다.

## 알림 훅 (`common-config/notify.sh`)

Claude는 `claude-config/settings.json`, Codex는 `codex-config/hooks.json`의 `Stop`, `PermissionRequest` 훅이 메시지를 표준입력으로, 에이전트 이름(`Claude`/`Codex`)을 첫 인자로 넘겨 실행합니다. 이 이름이 알림 제목이 되고, 소문자로 바꾼 값이 토픽이 됩니다. 두 훅 설정은 같은 형식이므로 함께 고칩니다. 전체 메시지는 rustypaste에 올려 첨부하고, 알림 본문에는 앞 100자만 넣습니다.

- 서버 주소는 `Dockerfile`의 `ENV`(`NTFY_URL`, `RUSTYPASTE_URL`)에 기본값으로 두고, 토큰은 이미지에 넣지 않고 컨테이너 실행 시 환경변수로 받습니다. 이름과 동작은 `README.md`의 환경변수 절에 정의하므로, 바꾸면 그쪽도 함께 고칩니다.

## 검증

컨테이너 안에는 `docker`가 없어서 이미지 빌드는 호스트나 CI에서만 확인할 수 있습니다. 컨테이너 안에서는 다음을 확인합니다.

- 셸 스크립트 문법: `sh -n 스크립트`
- JSON 설정: `jq -e . claude-config/settings.json`
- 상태줄: 샘플 JSON을 넣어 출력 확인

  ```sh
  echo '{"model":{"display_name":"Opus 5.5"},"workspace":{"current_dir":"/workspace"},"context_window":{"used_percentage":34}}' \
    | sh claude-config/statusline.sh
  ```

- 지금 컨테이너에 바로 반영해 보려면 바뀐 파일을 `$CLAUDE_CONFIG_DIR`로 복사합니다. 복사는 저장소에서 컨테이너 쪽으로만 합니다.
- `/workspace`는 다른 소유자로 마운트될 수 있어서 이미지에서 git `safe.directory`로 등록합니다. 등록 전의 예전 이미지에서 dubious ownership 오류가 나면 `git -c safe.directory=/workspace ...`로 실행합니다.

## 커밋

- 제목은 `type: 한국어 요약` 형식으로 짧게 씁니다. 요약은 `~추가`, `~수정`, `~제거`, `~개선`, `~이전`처럼 명사로 끝냅니다.
  - `feat`: 도구나 기능 추가 (예: `feat: bun 추가`, `feat: touying 컴파일러 추가`)
  - `fix`: 버그 수정 (예: `fix: smoke test 문제 수정`)
  - `refactor`: 동작은 같고 구조만 바꿈 (예: `refactor: typst 패키지 번들 제거`, `refactor: nix 이전`)
  - `chore`: CI, 설정, 저장소 관리 (예: `chore: free disk space 추가`)
  - `docs`: 문서만 바꿈
- 본문은 보통 쓰지 않습니다. 에이전트가 만든 커밋은 빈 줄 뒤에 `Co-Authored-By:` 줄만 붙입니다.
- 서로 다른 변경은 커밋을 나눕니다.
- 기본 브랜치는 `master`입니다. 릴리스는 `v*` 태그로 합니다.
