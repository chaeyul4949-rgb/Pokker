# 잔디를 만지고 아우라로 대결하세요! 🌱

잔디를 만져 아우라를 모으고, 다른 플레이어와 연타 대결을 하는 로블록스 게임입니다.

## Roblox Studio에 넣는 법

1. Studio에서 **Baseplate** 템플릿을 엽니다.
2. `ServerScriptService`에 **Script**를 만들고 `src/ServerScriptService/GrassServer.server.lua` 내용을 붙여넣습니다.
3. `StarterPlayer > StarterPlayerScripts`에 **LocalScript**를 만들고 `src/StarterPlayer/StarterPlayerScripts/GrassClient.client.lua` 내용을 붙여넣습니다.
4. **Play**를 누릅니다. 맵과 화면은 스크립트가 자동으로 만듭니다.

대결은 2명이 필요합니다. Studio의 **Test** 탭에서 플레이어 2명으로 로컬 서버를 시작하세요.

## 규칙

- 잔디 위에서 버튼(또는 F)을 누르면 아우라를 얻습니다.
- 다른 플레이어에게 다가가 대결을 신청합니다. 상대가 수락하면 5초 동안 연타합니다.
- 진 사람은 아우라의 10%를 이긴 사람에게 빼앗깁니다.

숫자는 서버 스크립트 맨 위의 설정에서 바꿀 수 있습니다.

## 저장

아우라, 최고 아우라, 승리 수가 자동으로 저장됩니다. 게시한 게임에서만 동작합니다. Studio에서 시험하려면 게임을 게시한 뒤 게임 설정의 보안 항목에서 Studio의 API 서비스 접근을 켜세요.
