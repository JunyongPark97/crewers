# crewers

내 맥에서 **나만의 Claude Code 직원 팀**과 작은 웹 화면으로 대화하는 '처음 세팅 꾸러미'예요. 직원은 정해진 폴더 밖 파일을 못 봐요.

[English README](README.md)

- **설치 한 번.** `./install.sh`가 `~/crewers` 폴더, 막힘 설정, 직원용 Claude 로그인까지 해 줘요.
- **비서와 보안, 두 직원으로 시작해요.** 첫 대화에서 비서가 하나씩 물어요.
  - 비서 이름
  - 팀 이름
  - 화면 모양(채팅형·채널형·카드형을 그림으로 보여 줌)
  - 얼굴, 색, 글자 크기
  - 그다음 하고 싶은 일에 맞는 직원을 제안하고 만들어 줘요.
- **내 폰에서도, 나만.** 설치할 때 "폰에서도 쓸래요?"라고 물어요. '예'를 고르면 이렇게 돼요.
  - Tailscale Serve로 나만 쓰는 https 주소를 만들어요. 인터넷 공개는 아니에요.
  - 마지막에 **QR 코드**를 보여 줘요. 폰 카메라로 찍으면 바로 열려요.
  - 내 Tailscale 계정이어야 들어올 수 있어요. 새 기기는 처음 한 번 입장 번호도 넣어야 해요.
  - 자세한 내용은 [docs/remote-access.md](docs/remote-access.md)에 있어요.
- **시험할 수 있는 막힘.** 직원용 Claude 설정을 따로 두고, macOS 모래상자, 금지 규칙, 검사 훅으로 막아요. `tests/run-block-tests.sh`가 가짜 파일로 확인해요. 자세한 내용은 [docs/security.md](docs/security.md)에 있어요.
- **화면은 내 것.** 화면은 직원 폴더 안의 HTML 파일 하나예요. 비서나 디자인 직원이 서버를 건드리지 않고 화면을 바꿀 수 있어요.

## 필요한 것
- macOS
- Python 3
- [Claude Code](https://code.claude.com) — **내 계정**으로 로그인. 설치할 때 Anthropic 로그인 창이 한 번 열려요.
- 폰 접속을 쓰려면 맥과 폰에 [Tailscale](https://tailscale.com)을 깔고 같은 계정으로 로그인해요.

## 설치
```
git clone <이 저장소> crewers && cd crewers
./install.sh                          # 폰 접속을 묻고, 끝에 QR을 보여 줘요
~/crewers/server/crewers-server keep &
~/crewers/server/crewers-server url   # 나온 주소를 브라우저에서 한 번 열기(채팅에 붙여 넣지 않기)
./tests/run-block-tests.sh            # 막혀야 할 것이 모두 BLOCKED 인지 확인
```

## 기능
- 직원별 대화
- 사진·파일 넣기(PDF·문서·표·한글·zip·텍스트, 25MB): 📎, 붙여넣기, 끌어다 놓기
- 사진 미리보기, 파일 보기·내려받기
- 링크·굵게·코드 표시
- 실패한 메시지 다시 보내기, 이전 대화 더 보기, 새 메시지 표시
- 직원마다 쓰다 만 글 기억
- 직원 추가·내보내기(6명까지)

## 아직 없는 것
푸시 알림, 반응, 답장 인용, 찾기가 아직 없어요. Windows·Linux도 아직 안 돼요.

## 보안
직원은 내 맥에서 명령을 실행해요. 시험할 수 있는 막힘 안에서만요. 설치 전에 [SECURITY.md](SECURITY.md)를 읽어 주세요.

## 다른 회사 도구
crewers은 다른 회사 도구를 담지 않아요. 표는 [docs/third-party.md](docs/third-party.md)에 있어요. Claude Code는 Anthropic 제품이고, Anthropic 약관에 따라 써요. crewers은 Anthropic과 관계가 없어요.

## 라이선스
MIT — [LICENSE](LICENSE)
