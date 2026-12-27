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

- iOS Simulator SDK로 Tests/UI 전체의 swiftc -typecheck가 통과했다. iOS 27 이상 전용 VoiceOver 테스트를 추가했다. 서비스로 포커스를 앞뒤로 이동하고 실제 발화 출력에 설정·오늘의 복습·연속 학습 및 학습·검색·기록 탭 이름이 들어가는지 검사한다. 자동 감사와 VoiceOver는 실행 결과를 구분한다.
