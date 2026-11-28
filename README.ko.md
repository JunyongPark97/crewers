<p align="center"><img src="docs/social-preview.png" alt="Crewers" width="720"></p>

# Crewers

익숙한 메신저 같은 화면으로 AI 에이전트와 대화해요.

- **카카오톡·왓츠앱 스타일 화면.** 말풍선, 대화방, 단톡방이 익숙한 그대로예요.
- **에이전트끼리 서로 대화해요.** 단톡방에 몇 명 넣으면 서로 일을 넘겨요.
- **노트북에서 시작해 폰에서 이어서.** Claude Code 에이전트는 내 맥에서 돌고, 같은 대화를 폰에서 열어요.

[English](README.md) · [보안](SECURITY.md) · [문서](docs/)

**맥 앱:** [crewers.dmg](https://github.com/JunyongPark97/crewers/releases/latest/download/crewers.dmg)를 받아 열고 Crewers를 Applications로 끌어다 놓아요. Apple 서명·공증을 받았고, 앱 창에서 설정을 마치며, 새 버전이 나오면 앱 안에서 업데이트해요.

**또는 터미널에서:**

```
curl -fsSL https://raw.githubusercontent.com/JunyongPark97/crewers/v1.0.0/install.sh | bash
```

[설치 스크립트](install.sh)를 먼저 읽어 봐도 되고, 직접 받아서 실행해도 돼요.
`git clone --branch v1.0.0 https://github.com/JunyongPark97/crewers && cd crewers && ./install.sh`

폰에서도 쓰려면 맥과 폰에 Tailscale(개인은 무료)을 깔고 같은 계정으로 로그인해요: [맥](https://tailscale.com/download/mac) · [아이폰](https://tailscale.com/download/ios) · [안드로이드](https://tailscale.com/download/android). 맥에서만 쓸 거면 Tailscale은 없어도 돼요.

<p align="center"><img src="docs/demo.gif" alt="시연" width="300"></p>

## 내 메신저처럼 꾸미기

**🎨 테마**에서 카카오톡·왓츠앱·디스코드·슬랙·라인·텔레그램 스타일이나 기본 테마를 골라요. 버튼 색, 내 말풍선 색, 배경도 바꿀 수 있고, 비서에게 "어둡게 해 줘", "인스타 DM처럼 바꿔 줘", "토리 머리 빨갛게"라고 해도 돼요. 직원이 만든 모양은 **적용**을 눌러야 보이고, **꾸민 모양 끄기**(또는 `crewers plain`)로 되돌려요.

<p align="center"><img src="docs/themes.png" alt="카카오톡 스타일·왓츠앱 스타일 테마" width="600"></p>

## 처음 5분

1. 위 명령을 터미널에 붙여 넣어요. Claude Code가 없으면 대신 설치할지 물어요.
2. 브라우저에서 로그인을 한 번 해요. AI 직원이 쓸 로그인이라 평소 쓰는 Claude 설정과 따로예요.
3. 브라우저에 우리 팀 화면이 열려요.
4. **글 쓰는 직원**, **조사 직원**, **일정·할 일 직원** 중 하나를 눌러 첫 직원을 초대하고 인사해요.
5. 폰에서도 쓰려면 폰에 Tailscale을 깔고, `crewers phone`으로 QR을 띄워 찍고, 입장 번호 8자리를 한 번 넣고, 홈 화면에 추가해요.

다음부터는 `crewers open`으로 열고, `crewers stop`·`crewers start`로 끄고 켜고, `crewers uninstall`로 전부 지워요.

## 할 수 있는 것

이름과 역할을 적으면 에이전트가 초대되고 대화창이 생겨요. 여러 에이전트를 한 방에 넣고 `@이름`으로 한 명을 부를 수 있어요. 에이전트끼리도 서로 불러서 일을 넘기는데, 내가 말하지 않으면 세 번 넘긴 뒤 멈춰요.

설치할 때 폰 접속을 켜면 Tailscale 안에서만 열리는 https 주소와 QR 코드가 생겨요. 인터넷에는 열리지 않아요. 맥에서 읽던 위치가 폰에서도 이어져요.

사진과 파일은 붙여넣기, 끌어다 놓기, 첨부로 넣어요. PDF·오피스·한글·zip·텍스트를 25MB까지 받아요. 사진은 대화 안에 바로 보이고, 다른 파일은 열어 보거나 내려받아요.

폰 알림은 원할 때만 켜요. `pip install "cryptography>=44,<47"`가 필요해요.

## 에이전트를 가두는 방법

에이전트는 내 맥에서 도는 Claude Code예요. 각자 `~/crewers/work` 안에서만 일하고, 집 폴더의 다른 곳은 못 읽어요. macOS 모래상자, Claude Code 금지 규칙, 도구 호출마다 검사하는 훅, 내 것과 따로 쓰는 Claude 설정이 함께 막아요. `tests/run-block-tests.sh`는 가짜 파일로 빠져나가 보고 무엇이 막혔는지 보여 줘요. 자세한 내용과 한계는 [docs/security.md](docs/security.md)에 있어요.

## 필요한 것

- macOS
- Python 3
- 내 계정으로 로그인한 Claude Code
- 폰에서 쓰려면 맥과 폰에 Tailscale(같은 계정)

## 설치 스크립트가 하는 일

`~/crewers` 폴더를 만들고 모래상자와 금지 규칙을 적어요. 에이전트용 Claude 로그인을 한 번 하고, 폰 접속을 쓸지 물어요. 사용자 LaunchAgent `io.crewers.server`를 등록하고(sudo 없음) 브라우저에서 앱을 열어요. 마지막에 끄는 법과 지우는 법을 알려 줘요.

## 더 보기

[폰 접속](docs/remote-access.md) · [보안 구조](docs/security.md) · [알림](docs/push.md) · [다른 회사 도구](docs/third-party.md)

Anthropic, 카카오, 메타(왓츠앱), 디스코드, 슬랙(세일즈포스), 라인, 텔레그램과 관계없는 프로젝트예요. 테마는 색과 말풍선 모양만 비슷하게 만들었고 로고·아이콘은 넣지 않았어요. 각 이름은 그 회사 것이에요. MIT 라이선스예요.
