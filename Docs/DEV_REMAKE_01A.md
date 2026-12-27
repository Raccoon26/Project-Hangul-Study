# DEV-REMAKE-01A 통합 검증 기록

검증 대상은 main 59d3bc7에서 출발한 [통합 후보 #27](https://github.com/Raccoon26/Project-Hangul-Study/pull/27)의 69ece2b다. 통합 승인과 DEV-REMAKE-02 착수는 보류 중이다.

## 변경 범위와 병합 순서

1. #24 dcd1017은 활용, 구매 캐시, Release 기동, 초안 저장, 접근성과 네이티브 테스트를 수정한다.
2. #25 8f5ca69는 DESIGN-02 화면·상태 58개를 제공한다. #26의 조상이다. 별도 중복 적용 없이 세 커밋을 모두 포함했다.
3. #26 e7a5835는 다섯 탭, 홈 설정, 코스·챕터, 단어 공개·판정·회독·재개를 연결한다. #24와 RootView, LearnView, CurriculumView, LookupView가 충돌했다. 공통 오디오 행, 확장형 검색창, 큰 글씨에 맞춰 줄바꿈하는 학습 행을 유지하고 중복 학습 메뉴를 정리했다.

프로젝트 생성기로 두 UI 테스트 파일을 등록했다. #24의 15개 경로는 홈과 탭, 코스, 설정, 단어 판정의 새 진입점에 연결했다. #26의 두 테스트는 카드 종료·복원과 탭 탐색을 담당한다. 기존 접근성 감사 항목을 유지한다.

## 기록과 회귀

main 대비 Content, Resources, Tests/Fixtures의 114개 파일 변경 0건. 배포 SQLite 31개 테이블, quick_check 정상, foreign_key_check 위반 0건. Content 29, Schema 4, reader 7, UserProgress 10. 통합 과정에서 진도 스키마와 저장 엔진 변경은 없다.

| 이전 실패 | 원인 및 #24 수정 |
|---|---|
| ListeningTests.testData06RealItemsGradingAndAudioPolicy | 후속 문항이 80개 집계에 유입됐다. 기존 registry의 문항과 후속 항목을 구분해 검사한다. |
| ListeningTests.testDATA08AllLowerIntermediateDictationBatchesAndAnswers | 1,821개에 신규 360개와 다른 추가분이 포함됐다. 당시 집합 및 현재 전체의 페이지 순회를 검사한다. |
| PronunciationTests.testListeningGateAndPronunciationProgressReopen | 코스 위치가 달라져 다른 레슨을 조회했다. 기존 발음 코스 UUID로 이력과 재시작을 확인한다. |
| PronunciationTests.testPronunciationCourseQueriesAndQuizAnswers | 배열 앞부분을 고정하던 조회를 원래 코스 ID 기준으로 변경했다. |
| ReleaseAuditTests.testConjugationOeContractsToWaeAndWaeStaysWae | 엔진이 ㅚ와 ㅙ를 잘못 변환했다. ㅚ→ㅙ, ㅙ 유지로 교정하고 꿰다의 과거형 뀄어요를 검증한다. |

## 실행 환경

arm64 Mac, Xcode 27.3, iOS 27.2 Simulator. 프로젝트의 .build/remake/DD를 재사용하고 .build/remake01a에 로그를 저장한다. 전용 QA 시뮬레이터에서만 학습 판정 데이터를 생성한다. 실제 기기에 대한 접근성 탐색은 자동 감사와 별개다.


## 통합 후보 첫 실행

- Tools/verify.sh --portable로 광고 설정과 데이터 검사를 실행했다. 419/419 PASS, 실패·오류·건너뜀 0, 3085.339초.
- 전용 iPhone 17e의 Debug 호스트 및 UI Runner 컴파일·링크·시작 성공. 기존 다섯 실패가 모두 PASS했다. 첫 단위 실행 156개 중 155 PASS, 1 FAIL. StoreKitPurchaseTests의 로컬 광고 제거 상품이 nil이었다. 번들의 RemoveAds.storekit과 설정의 상품 ID는 일치했다. StoreKit 로그의 빈 응답만으로 원인을 확정하지 않는다.
- RemakeJourneyTests.testJourney PASS. 큰 글씨에서 실제 입문 어휘 세트를 열어 뜻 공개 전 판정 차단, 종료·재실행 뒤 한국어 표제어와 전체 수·위치 및 공개 상태 복원, 오답 뒤 2번으로 이동을 확인했다. testNavigation PASS. 설정·다섯 탭과 Dynamic Type, 텍스트 잘림, 설명 감사를 실행했다.
- UI01 첫 실행에서 장 번호가 붙은 실제 버튼과 이전 선택자가 달랐다. 기존 기본 모음 ① 레슨을 가리키도록 전체 레이블을 제2장과 제목으로 맞췄다. UI02는 두 번째 사전 검색 입력 시 키보드 초점 획득 실패. 검색 행의 44pt 터치 영역과 포커스 설정을 추가했다. 두 실패는 재검증 전까지 유지한다.

## DESIGN-02 비교

SE 3세대의 기본 글씨 라이트·다크, 최대 접근성 글씨 다크에서 홈을 확인했다. 원본 reference.png와 HTML의 홈 및 캡처를 대조하면 왼쪽 제목과 설정, 파도 아래 세 줄의 학습·복습·연속 기록, 다섯 탭 순서가 대응한다. 원본의 24건·12일 대신 이력이 없는 기기에는 0건·0일이 나타났다. 실제 앱의 불꽃은 주황색이고 iOS 탭 배경이 둥글다. 가장 큰 글씨에서 제목과 인사말이 여러 줄로 감기고 첫 학습 행이 하단 탭 뒤에 일부 가려졌다. 스크롤 접근성과 초점 순서는 독립적으로 확인한다.


## 재현과 차단 조건

- QA 기기에서 HangulStudy scheme을 -configuration Debug -parallel-testing-enabled NO -jobs 1로 실행한다. 첫 두 여정은 2/2 통과했다. UI03은 자모·받침·발음 세 레슨을 완료하고 종료 뒤 완료 표시까지 검증했다. UI04는 두 번째 단어 세트의 4번째 판정 뒤 시작 화면에서 AX snapshot 요청이 시간 초과됐다. 첫 화면 재개 성공과 별도로 이 실패를 유지한다.
- 17e에서 두 번째 세트의 뜻 공개 전 화면을 캡처했다. 앱의 상단 진행률과 표제어, 예문, 하단 뜻 공개와 두 판정의 순서는 HTML study와 대응한다. 시스템 음성·느리게·정지 컨트롤이 한국어와 예문 아래에 두 줄로 들어가 원본의 음성 아이콘보다 공간을 더 쓴다. 앱은 1/20, 원형은 1/50이며 엔진의 제한을 유지한다.
- 실기기 페어링과 VoiceOver 초기 꺼짐을 읽었다. 저장소 기준 기존 Team과 전용 QA 번들로 HangulStudy-DeviceUI Release 빌드를 시도했다. No Account for Team, No profiles for QA ID로 서명에 실패했다. 앱 설치와 실기기 VoiceOver 탐색은 실행하지 못했다. 기존 앱과 사용자 진도 저장소, 구매 캐시, VoiceOver 설정은 변경하지 않았다. 계정·기기 식별자는 기록하지 않는다.
- GitHub의 #24, #25, #26, #27은 모두 Draft, 승인 0건이다. 커밋 상태 및 Actions 실행은 각각 0건으로 확인했다. 각 PR에서 승인을 확인하고 순서대로 main과 다시 대조해야 한다.


### 중단된 세트의 점검

UI04 종료 이후 전용 QA 컨테이너의 SQLite를 mode=ro로 조회했다. 활성 세션은 2건이다. 첫 세트는 1회차 20개 중 position 1, 모름 1건, 공개 전이다. 두 번째는 position 4, 기억 3건, 모름 1건, 노출 5건, 공개 전이다. 저장한 진행과 화면에서 버튼을 다시 눌러 재개하는 경로를 별도로 판정했다.

UI05 문법 설명·문제 풀이·저장·재실행은 PASS했다. 테스트 도중 QA와 대형 시뮬레이터를 함께 실행했고 UI04에서 앱 실행 화면의 로딩 표시를 캡처했다. 앱 코드와 호스트 환경의 영향은 재실행과 별도로 기록한다.

- iOS Simulator SDK로 Tests/UI 전체의 swiftc -typecheck가 통과했다. iOS 27 이상 전용 VoiceOver 테스트를 추가했다. 서비스로 포커스를 앞뒤로 이동하고 발화 문자열 출력에 설정·오늘의 복습·연속 학습 및 학습·검색·기록 탭 이름이 들어가는지 검사한다. 자동 감사와 VoiceOver는 실행 결과를 구분한다.

## 빌드와 재실행

검증용 시뮬레이터에서 단위 156건을 같은 조건으로 전수 재실행했다. 156/156 PASS, 누락·예외 0건. RemoveAds.storekit 로컬 거래, 새 인스턴스의 구매 권한, 복원이 0.794초에 통과했다. 초기 상품 조회 실패와 후속 성공을 모두 기록한다. 실제 결제는 실행하지 않았다.

첫 Debug 통합 실행은 173건 중 167 PASS, 6 FAIL로 exit 65였다. 호스트 단위 156건과 UI 17건이다. UI07의 실제 TTS 속도 전환·받아쓰기 12문제와 UI08의 Content 29 듣기 5문제 종료·재개, UI09 통계·유지학습·설정, UI11 검색 결과 보존, UI12 백그라운드 중단과 정답 비노출, UI13 응답 가능한 홈 콜드 런치, UI15 사전 동작의 실제 표시가 통과했다.

- UI01에서 제2장 전체 접근성 이름을 사용해 기본 모음 레슨을 선택했다. 저장된 위치에서 닫고 재실행한 후 재개 PASS.
- UI02 최초 재검사는 홈에 고정한 설정 버튼 자체를 스크롤 영역 위로 판정해 멈췄다. 화면 경계 계산에서 헤더 자체와 그 아래의 가려질 수 있는 행을 구분했다. 검색·활용·즐겨찾기·재기동·설정 변경·재기동·두 번째 검색 전 경로 PASS.
- UI04가 동일 QA에서 세 번째 세트 10개에 진입해 원래 1/20 조건이 실패했다. 두 세트 20+20과 마지막 10개, position 1/4/0을 DB에서 확인했다. 청크 길이와 기대값을 유지해 별도 기기에서 첫 세트를 재시험한다.
- Release 시뮬레이터 빌드와 DeviceUI의 UI11 재실행 PASS. 일반 iPhone Release 서명 제외 빌드 PASS. Debug Simulator 빌드 PASS. 최종 반영 시점의 결과는 아래에 구분한다.
- 접근성 감사의 필터와 실패 판정을 유지했다. 홈 바로가기 3개의 높이는 18pt로 보고돼 라벨에 44pt 터치 영역을 추가했다. 홈은 숨은 내비게이션 바 대신 실제 고정 헤더를 기준으로 스크롤하고 각 스크롤 영역의 마지막 콘텐츠 가시성을 확인한다. 첫 수정 뒤 홈에서 연속 학습 잘림이 남았다. 입문 화면에서 가변 글꼴 4건과 하단 탭 뒤 설명의 대비가 실패했다. 기록·설정도 대비 오류가 남았다. 러너 시작 전 종료와 자동 감사 지연은 성공으로 세지 않는다.
- iOS 27.2 시뮬레이터에서 XCUIDevice.voiceOverService로 VoiceOver 실행·실제 서비스의 발화 문자열과 포커스 전진 및 후진을 검사했다. 홈 설정·복습·기록·학습·검색의 일본어 발화 확인 PASS(51.251초). 이와 별도로 실기기 손동작과 TTS를 이용한 탐색은 기존 Team으로 서명이 되어야 한다.

### DESIGN-02와 통합 앱 캡처

| HTML | 실제 화면 | 대조 |
|---|---|---|
| [홈](DEV_REMAKE_01/web-home.png) | [SE 기본 라이트](DEV_REMAKE_01A/compact-light.jpg) · [다크](DEV_REMAKE_01A/compact-dark.jpg) | 실제 0건과 학습 시작 동작. 푸른 파도, 설정, 3개 행, 5개 탭을 확인했다. |
| [코스](DEV_REMAKE_01/web-courses.png) | [입문 코스 선택](DEV_REMAKE_01A/courses-large-type.jpg) | 책 아이콘과 단계 순서는 연결된다. SwiftUI는 단원 박스 대신 구분선과 체크 표시, 실제 교재별 단어 수를 사용한다. |
| [뜻 공개](DEV_REMAKE_01/web-meaning.png) | [종료 후 재개](DEV_REMAKE_01A/resume-large-type.jpg) | 재개한 단어·품사·뜻·회차와 판정 UI를 확인했다. 큰 글씨에서는 두 판정이 위아래로 배열되고 예문은 스크롤 아래에 있다. |

## 시나리오 재검사

- UI06 불규칙 활용·입력 초안·종료 후 복구·판정, UI07 듣기 네 유형 12문항·TTS·받아쓰기 재개, UI08 Content29 듣기 5문항, UI09 통계·설정, UI11 키보드 닫기, UI12 음성 중단, UI13 기동, UI15 사전 버튼 모두 PASS.
- UI01 107.624초 PASS. UI02 검색 행 전체에서 입력 포커스를 얻고 홈 버튼이 헤더 자체일 때 실제 프레임을 확인해 2회 재실행을 포함한 1/1 PASS. 최초 단원·사전 실패 기록은 위에 남겼다.
- SE에서 UI04의 10번째 단어 뜻이 저장된 뒤 XCUIElement.isHittable이 잘못된 터치 위치를 보고했다. 첨부 이미지에서 실제 두 버튼과 레이아웃을 확인했다. 저장소는 1세트 20개 중 9개 판정, 10번째 공개 상태, 기억 8개, 모름 1개로 보존됐다. 뜻 공개가 기록돼 판정 버튼이 활성화될 때까지 기다리고 뜻 버튼이 사라진 것까지 검증한다. 첫 QA 시도와 같은 20개, 판정 결과, 재시작, 복습·통계의 모든 검사를 유지했다.
- 전용 SE의 두 번째 20개 세트를 실제 종료·재실행해 5/20 재개, 첫 회의 미암기 한 건만 2회에서 재표시, 전체 완료와 재실행 뒤 기록을 검증했다. UI04 PASS(263.022초). 기존 세트와 기기 이력을 지우지 않았다.
- [18 Pro Max 라이트](DEV_REMAKE_01A/max-light.jpg)와 [다크](DEV_REMAKE_01A/max-dark.jpg)는 전용 대형 기기에서 다시 기동해 캡처했다. [뜻 공개](DEV_REMAKE_01A/meaning-large-type.jpg)와 재개 때 가게 표제어·의미·판정 버튼이 같다. SE·17e·18 Pro Max의 결과는 캡처 화면에 한정한다. 압축한 검증용 이미지만 보관한다.

## 최종 재실행과 판정

| 경로 | 실행 및 판정 |
|---|---|
| 단어·과정 | 회독·탭 두 시나리오와 UI01~09·11~13·15 각각 PASS를 확인했다. 최초 실패와 후속 개별 실행을 합쳐 15개 시나리오의 통과 증거가 있다. 한 번의 전체 UI 실행은 여전히 실패다. |
| 홈·학습 진입 UI10 | 기존 바로가기 터치 영역 세 건과 내비게이션 바 부재 오류는 재현되지 않았다. 18 Pro Max 재실행에서 연속 학습 글자 잘림 1건, 강의 안내와 복습 행의 Dynamic Type 3건, 제1장 및 레슨 제목의 대비 2건으로 FAIL. |
| 검색·기록·설정 UI14 | 별도 기기의 재실행에서 기록 화면의 기간 제목과 수치, 설정의 설명에 대한 Dynamic Type 1건, 글자 잘림 3건, 대비 6건으로 FAIL. 건너뛴 항목과 예외 처리한 항목은 없다. |
| 실기기 | 사용자의 실제 iPhone을 직접 destination으로 지정해 확인했다. 기존 Team으로 컴파일을 요청하면 Apple 계정 없음과 발급할 프로파일 없음이 발생했다. Team을 변경하지 않고 중단했다. Xcode에서 열어 저장한 개인 서명 설정은 원격 변경에 넣지 않았다. |

18 Pro Max의 두 감사는 총 275.225초, 종료 코드 65, 16개 이슈다. Audit의 이슈 수와 실패한 테스트 개수는 다르다. 실제 발화 검사 통과와 구별한다. 텍스트 크기와 탭 영역이 변할 때 화면 끝의 항목을 포함해 재검사해야 한다. 최초 대비 실패를 목록 스타일만으로 해결했다고 판정하지 않는다.

[18 Pro Max 홈](DEV_REMAKE_01A/max-light.jpg) · [기록의 하단 탭과 대비](DEV_REMAKE_01A/audit-records.jpg) · [큰 글씨의 홈](DEV_REMAKE_01A/home-large-type.jpg)

### 재현 명령

프로젝트 루트에서 Content Builder와 동일한 SQLite 환경을 PATH에 놓고 `sh Tools/verify.sh --portable`을 실행했다. QA_SIM은 이 작업만을 위한 iOS 27.2 시뮬레이터다. 사용자 iPhone을 QA_SIM에 지정하지 않는다.

```sh
xcodebuild -scheme HangulStudy -derivedDataPath .build/remake/DD -destination "id=$QA_SIM" -jobs 1 -parallel-testing-enabled NO -disableAutomaticPackageResolution CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES -configuration Debug test
xcodebuild -scheme HangulStudy -derivedDataPath .build/remake/DD -destination 'generic/platform=iOS Simulator' -jobs 1 -configuration Release CODE_SIGNING_ALLOWED=NO build
xcodebuild -scheme HangulStudy -derivedDataPath .build/remake/DD -destination 'generic/platform=iOS' -jobs 1 -configuration Release CODE_SIGNING_ALLOWED=NO build
```

운영 콘텐츠와 fixtures를 보존한다. 새 세트 테스트는 기존 세션을 삭제하지 않으므로 20개 세트 할당이 가능한 전용 시뮬레이터에서 실행한다. 큰 단어 세션의 엔진 제한과 복습 판정을 변경하지 않았다. 영상·기기 로그·인증 파일은 Git에 넣지 않았다.

## 통합 종료 지점

- 마지막 수정 후 iPhone Simulator Debug, iPhone Simulator Release, iOS Release 서명 제외 빌드가 모두 exit 0이었다. 광고 ID 미설정 Release에서 광고 SDK를 제외한 구성을 유지했다. Release UI11 PASS는 전용 시뮬레이터의 앞선 단일 실행이다.
- iPhone 18 Pro Max 전용 시뮬레이터에서 단위 156건을 재실행했다. 새 기기의 첫 실행은 155 PASS / 1 FAIL로 상품 조회 시 Product가 없었다. 해당 상품 테스트를 제외한 155건과 VoiceOver 홈 탐색 1/1(40.016초)은 통과했다. 해당 시뮬레이터에서 코드나 테스트 조건을 바꾸지 않고 단위 156건을 다시 실행하면 156 PASS, 실패 0건, 6.642초, exit 0이었다. 차가운 상태의 상품 조회 실패가 재발하므로 안정화 미완료다.
- 직전 버전에서 17e에 대해 1차 155/156 후 156/156 및 VoiceOver 1/1, 이후 18 Pro Max의 결과를 구분해 남긴다. 자동 감사인 UI10·14는 최신 소스에서 다시 FAIL했다. 세트 20개 재개는 SE의 2번째 세트에서 종료 코드 0이다. 모르는 단어를 다시 본 후 판정 버튼을 누르는 것까지 총 21번을 실제로 판정했다.
- iPhone 18 Pro Max의 접근성 검사에는 홈의 연속 학습, 오늘의 복습, 제1장, 최근 30일, 학습 성과 수치, 설정의 안내가 포함된다. SE에서 접근성 글자를 최대로 설정하고 다크 모드를 확인한 결과는 17e의 UI04 타임아웃과 별도다.
- 실기기의 VoiceOver 설정은 바꾸지 않았다. 18 Pro Max에서 검사 종료 후 꺼짐을 다시 확인했다. Xcode에서 조회한 저장소 Team은 Unknown Name 상태였고, 원래 Team을 명시한 전용 앱의 실기기 설치 단계에 진입하지 못했다. 다른 Team, 별도 개인 계정, 기존 앱 ID 설치를 사용하지 않았다.
- 승인된 서버 병합은 0건이다. 선행 PR과 이 후보를 열어 둔다. 단일 커밋 전체 재검사, 접근성 감사 2종, 전용 Team의 개발 프로파일, 실제 iPhone 탐색·발화와 승인 검토가 남아 있다. DEV-REMAKE-02를 시작하지 않는다.
