# DEV-REMAKE-03 · リスニング、復習、維持学習

PR #29의 b0e77c3464b23ac0d4e95e51146babda2bdab789 위에서 codex/dev-remake-03-review 브랜치에서 작업했다. 기존 Team과 서명 설정은 변경 대상에서 제외했다.

## 학습 흐름

- リスニング에서 보통 속도와 느린 속도, 반복, 정지를 제공한다. 재생 요청과 현재 문항이 일치하고 엔진이 재생을 수락한 뒤 성공 콜백을 보낸 경우에만 듣기 완료를 저장한다. 중단과 실패는 공개 권한을 주지 않는다. 선택지와 받아쓰기, 채점 후의 원문·번역·해설, 결과를 구분한다.
- 復習에서 기한이 된 단어와 예정 시각을 확인한다. 뜻을 공개한 뒤에만 기존 단계로 평가한다. 재개할 때 저장한 공개 여부와 순서를 복원한다. 문법 복습에서 콘텐츠 사유로 보류한 문제는 완료 수에 더하지 않는다.
- 즐겨찾기와 취약 항목에서 선택해 연습한다. 듣기 오답은 마지막 정규 첫 판정 기준으로 최근 20개까지 보여준다. 오답 연습을 종료해도 정규 학습과 장기 복습의 판정은 유지한다. 유지 학습에서는 진행 중인 연습과 예정 복습으로 이동할 수 있다.
- Content 29, Schema 4, reader 7, UserProgress 10을 유지한다. 기존 회독·SRS와 음성 서비스를 사용한다.

## 검증 중 수정

첫 portable 실행에서 두 검사가 실패했다. 문법 보류 안내를 복구하고 음성 완료 횟수를 재생 성공 조건 안에서만 늘리도록 정리했다. 신규 UI18은 공용 대기 도중 짧은 재생이 끝나 정지를 누르지 못했다. 재생 직후 정지 버튼 활성화를 확인하고 즉시 누른 뒤 다시 비활성화되는지 검사한다. 기존 검사와 판정 기준을 유지했다.

## 재현 및 실패 기록

- 프로젝트 안에 임시 경로와 DerivedData를 지정했다. Simulator에 ad-hoc 서명하고 jobs 1, parallel-testing-enabled NO로 실행했다. 먼저 로컬 StoreKit 구성 하나를 확인한 후 동일 빌드에서 필터 없는 test-without-building을 실행했다. 구성 확인은 테스트 수에 중복 합산하지 않았다.
- 첫 일괄 실행에서 단위 166건 통과, UI 21건 중 2건 실패(exit 65). VoiceOver의 moveForward 명령이 실패했다(AXVoiceOverAutomationErrorDomain 3). 이때 이전 QA 기기도 실행 중이었다. 기존 작업용 기기를 종료하고 새 시뮬레이터에서 단독 실행했다. 병행 실행이 직접 원인이었는지는 확정할 수 없다.
- UI12에서 소리 재생 상태가 두 버튼 사이에 삽입되어 느린 재생 위치가 30pt 이동했다. 상태 안내를 두 버튼 아래로 옮겼다. 허용 오차 1pt 유지.
- 이 배치 변경 전 Tools/verify.sh --portable 419/419, 실패·오류·건너뜀 0, 1489.203초, exit 0. Production과 fixture에 변경이 없다.

## 재생 버튼 수정 뒤의 일괄 검증

iPhone 17e, iOS 27.2, 일본어, 라이트 모드에서 먼저 로컬 StoreKit 구성을 확인했다. 전체 Debug test-without-building의 exit는 0이었다. 기존 단위 160건에 신규 6건을 더해 166/166(15.441초), 기존 UI 19건에 신규 2건을 더해 21/21(2367.020초)이다. VoiceOver 홈 이동, UI10·14 접근성 감사, UI12 음성 중단, UI07·08 실제 음성·이어하기, UI17·18이 같은 실행에서 통과했다.

Simulator Debug·Release와 generic iOS Release(서명 제외)를 직렬로 빌드했다. 모두 성공했다. Release Simulator 검색 입력 UI11도 통과했다. 실기기 설치, 실기기 VoiceOver와 실제 거래는 DEV-REMAKE-06에서 확인한다.

## DESIGN-02 대조

SCREEN_MAP.json과 dist/extended.js의 화면 전환, 기준 이미지의 구분선과 강조색을 기준으로 아래 시뮬레이터 캡처를 확인했다. 입력은 UI07, 나머지는 UI17·18이다.

| 화면 | 확인한 정보와 차이 |
| --- | --- |
| [재생 전](DEV_REMAKE_03/regular-before.jpg) · [재생 후](DEV_REMAKE_03/regular-choices.jpg) · [받아쓰기](DEV_REMAKE_03/regular-input.jpg) | 상단 진행률, 큰 재생 버튼과 보조 조작 열, 듣기 완료 후 선택지 또는 직접 입력. 실제 시스템 음성 출처를 표시한다. |
| [오답 해설](DEV_REMAKE_03/regular-feedback.jpg) · [오답 선택](DEV_REMAKE_03/regular-missed.jpg) · [결과](DEV_REMAKE_03/regular-result.jpg) | 판정 뒤 원문과 일본어를 읽고 결과에서 연습 건수를 확인한다. 정규 첫 판정으로 만든 오답 목록에서 선택 연습으로 이동한다. |
| [복습](DEV_REMAKE_03/regular-plan.jpg) · [선택](DEV_REMAKE_03/regular-selected.jpg) | 당일 기한과 진행 상황을 분리했다. 저장 목록에서는 선택한 수가 하단 실행 버튼에 반영된다. |
| [뜻 공개 전](DEV_REMAKE_03/regular-hidden.jpg) · [공개 후](DEV_REMAKE_03/regular-meaning.jpg) · [완료](DEV_REMAKE_03/regular-practice.jpg) | 단어 중심 배치, 뜻 공개와 평가, 결과 순서다. 선택 연습에는 복습일을 변경하지 않는다는 안내가 붙는다. |

## 화면 크기별 검사와 조치

iOS 27.2의 SE 3세대에서 다크 모드와 accessibility-extra-extra-extra-large를 적용했다. 첫 실행에서 UI10·14 통과, UI17·18 실패(exit 65). 재연습을 누를 때 고정 하단 동작이 가로막았고, 듣기 오답에서는 621.5pt 안내 다음에 선택 버튼이 y=731.5에 배치되었다. 큰 글자의 복습 완료 화면에서 동작을 본문과 함께 스크롤하도록 수정했다. 오답 목록 헤더를 줄이고 상세 조건을 목록 뒤에 배치했다.

같은 기기에서 UI10·14·17 통과, UI18은 이전 실행에서 첫 문제를 이미 채점한 상태라 재생 전의 聞く를 찾지 못해 실패했다(exit 65). 기기 기록을 지우지 않고 시작 상태가 맞는 새 QA 기기에서 똑같은 4개를 실행했다.

- [SE 3세대](DEV_REMAKE_03/compact-plan.jpg) · [자기평가](DEV_REMAKE_03/compact-meaning.jpg) · [결과](DEV_REMAKE_03/compact-practice.jpg) · [재생](DEV_REMAKE_03/compact-before.jpg) · [해설](DEV_REMAKE_03/compact-feedback.jpg) · [항목 선택](DEV_REMAKE_03/compact-missed.jpg) — 4/4, 530.505초. 큰 글씨에서 제목 일부가 줄임표로 보이고 본문 전체를 읽으려면 스크롤한다. 뜻 공개 전후와 재연습 버튼을 모두 조작했다.
- [18 Pro Max](DEV_REMAKE_03/wide-plan.jpg) · [뜻 공개](DEV_REMAKE_03/wide-meaning.jpg) · [선택지](DEV_REMAKE_03/wide-choices.jpg) · [오답 연습](DEV_REMAKE_03/wide-missed.jpg) — 라이트, 기본 크기 4/4, 507.619초. 본문 폭과 진행 표시, 하단 선택 버튼을 비교했다.
- UI10·14는 시스템 자동 감사이며 UI17·18은 조작·복원·화면 캡처다. 58개 전체의 픽셀 일치나 새 화면 각각의 VoiceOver 발화는 검증 범위에 포함되지 않았다.

## 최종 코드 재검사

두 레이아웃 수정까지 포함해 같은 portable 명령으로 다시 검사했다. 419건 통과, 실패·오류·건너뜀 0, 1291.864초, exit 0. 수정 직전 반복 검사도 419/419, 783.406초, exit 0이다. Content·Resources·Tests/Fixtures 추적 파일 114개에 변경이 없다.

최종 Debug 시뮬레이터 일괄 실행은 StoreKit 로컬 설정 사전 확인 뒤 단위 166/166(16.421초), UI 21/21(2292.426초), exit 0이었다. 전체 테스트에서 실패·건너뜀 0이다. 복습 단어의 뜻 공개·종료·재개·재연습과 듣기 재생·오답·앱 종료·정답 해설 복원을 포함한다. 추가 화면 크기 검사는 위의 21개에 중복 합산하지 않았다.

PR #24~29는 확인 시 모두 열린 초안이었다. #29는 #28 위에 있으며 이번 PR의 비교 기준을 #29 브랜치로 두었다. 리뷰·커밋 상태·Actions 실행 내역은 모두 0개였다. 선행 승인을 대기하며 main에 병합하지 않았다.

최종 buildC에서도 세 빌드(Debug Simulator, Release Simulator, 서명 없는 generic iOS Release)와 Release UI11이 성공했다(exit 0). 시뮬레이터 StoreKit은 로컬 구성만 사용했다. UI 테스트의 화면 첨부는 일괄 실행에서 추출했다. 받아쓰기 입력 화면은 배치 수정 전 UI07에서 캡처했다.
