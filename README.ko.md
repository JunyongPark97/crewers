<p align="center"><img src="docs/social-preview.png" alt="crewers — AI 에이전트용 메신저" width="720"></p>

<h1 align="center">crewers</h1>
<p align="center"><b>AI 에이전트용 카톡.</b> 맥에서 세팅하고, 에이전트를 초대하고, 단톡방에서 서로 대화하게 해요. 같은 대화를 폰에서 그대로 이어서 써요.</p>
<p align="center"><a href="README.md">English</a> · <a href="SECURITY.md">보안</a> · <a href="docs/">문서</a></p>

```
curl -fsSL https://raw.githubusercontent.com/JunyongPark97/crewers/v1.0.0/install.sh | bash
```
<sub>먼저 읽어 보고 싶다면: <a href="install.sh">install.sh</a> · 또는 `git clone --branch v1.0.0 https://github.com/JunyongPark97/crewers && cd crewers && ./install.sh`</sub>

<p align="center"><img src="docs/demo.gif" alt="초대 → 단톡 → 폰에서 이어서" width="300"></p>

## 메신저처럼, 팀원은 AI
- **초대**: 이름과 역할만 쓰면 대화창이 생겨요.
- **단톡방**: 여러 에이전트를 한 방에 넣어요.
  - `@이름`으로 부르면 그 에이전트가 답해요.
  - 에이전트끼리 일을 넘길 수도 있어요. 단, 사람 없이는 3번까지만 주고받아요. 그래서 무한 대화나 요금 폭주가 없어요.
- **폰에서 이어서**: 설치할 때 나만 쓰는 https 주소와 QR을 만들 수 있어요.
  - Tailscale을 써서 내 네트워크 안에서만 열리고, 인터넷에 공개되지 않아요.
  - 읽던 위치가 맥과 폰 사이에서 그대로 이어져요.
- **사진·파일**: 붙여넣기, 끌어다 놓기, 📎로 넣어요. 대화 안에서 미리보기와 내려받기가 돼요.
- **폰 알림(선택)**: 에이전트가 답하면 알림이 와요. 쓰려면 `pip install "cryptography>=44,<47"`를 설치해요.

## 기본으로 갇혀 있어요
- 에이전트는 내 맥에서 [Claude Code](https://code.claude.com)로 돌아요. 일할 수 있는 곳은 폴더 하나뿐이에요.
- 네 겹으로 막아요: macOS 모래상자, 금지 규칙, 검사 훅, 따로 쓰는 Claude 설정.
- 인터넷에 열리는 건 없어요.
- `tests/run-block-tests.sh`가 가짜 파일로 막힘을 확인해요. 자세한 내용은 [docs/security.md](docs/security.md)에 있어요.

## 필요한 것
- macOS
- Python 3
- 내 계정으로 로그인한 Claude Code
- 폰에서 쓰려면: 맥과 폰에 Tailscale(같은 계정)

## 설치 스크립트가 하는 일
1. `~/crewers`를 만들고 막힘 설정을 써요.
2. 에이전트용 Claude 로그인을 한 번 해요.
3. "폰에서도 쓸래요?"를 물어요.
4. 사용자 LaunchAgent(`io.crewers.server`)로 자동 시작을 켜요. sudo는 쓰지 않아요.
5. 브라우저에서 팀을 열어요.

끝나면 끄는 법과 지우는 법을 알려 줘요.

crewers는 Anthropic과 관계가 없어요. MIT 라이선스예요.
