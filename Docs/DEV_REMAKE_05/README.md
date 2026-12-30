# DEV-REMAKE-05 화면 대조표

[58개 상태를 나란히 비교](compare.html) · [검증 원장](../DEV_REMAKE_05.md)

전체 58개 상태를 구현했다. 원안의 정보 구조와 기능을 기준으로 대조하고 SwiftUI에서 달라진 구성 및 검사 범위를 아래에 적었다. 네이티브 탭과 줄바꿈은 OS 설정을 따른다. 실제 학습 위치·교재·상품·상태는 원안의 예시와 다르다.

[원본](../../design/remake-v2/dist/reference.png) · [프로토타입](../../design/remake-v2/dist/index.html) · [상태 정의](../../design/remake-v2/SCREEN_MAP.json) · [검증 원장](../DEV_REMAKE_05.md)

파일은 Views 폴더 기준이다. 일본어 제목은 원안의 식별용 명칭이다. 앱은 실제 교재와 학습량, iOS 내비게이션 및 사용자 글자 크기를 따른다. U는 시뮬레이터의 실제 SwiftUI 뷰를 XCTest 창에 띄운 상태, SK는 로컬 StoreKit, J는 RemakeJourneyTests, 숫자는 StudyJourneyTests다. 이미지에는 캡처 시점에 보이는 영역이 담겼다.

|번호|상태|SwiftUI|동작 근거|구현·디자인 대조와 작동 근거|원안 · 앱|
|--:|---|---|---|---|---|
|01|ホーム · home|[LearnView](../../Views/LearnView.swift)|J · UI|재개·복습·연속일을 홈의 파도 아래에 모음|[원안](prototype/01.jpg) · [01](01.jpg)|
|02|学習コース · courses|[CurriculumView](../../Views/CurriculumView.swift)|J · UI|코스별 아이콘과 현재 단계 강조, 교재 수는 DB 집계|[원안](prototype/02.jpg) · [02](02.jpg)|
|03|章一覧 · chapters|[VocabularyStudySetsView](../../Views/VocabularyStudySetsView.swift)|23 · UI|장·세트 진행을 분리하고 목록 상단에 전환 추가|[원안](prototype/03.jpg) · [03](03.jpg)|
|04|学習情報 · courseinfo|[VocabularyStudySetsView](../../Views/VocabularyStudySetsView.swift)|J · UI|정보 탭 누락 수정, 실제 코스 어휘 수와 설정 상한 사용|[원안](prototype/04.jpg) · [04](04.jpg)|
|05|開始位置 · placement|[PlacementView](../../Views/PlacementView.swift)|22 · UI|시작점 선택 시 기존 기록 보존 안내|[원안](prototype/05.jpg) · [05](05.jpg)|
|06|レベル診断 · diagnostic|[PlacementView](../../Views/PlacementView.swift)|22 · UI|문항별 진행률과 건너뛰기, 실제 진단 문항 수 사용|[원안](prototype/06.jpg) · [06](06.jpg)|
|07|診断結果 · diagnostic-result|[PlacementView](../../Views/PlacementView.swift)|22 · UI|권장 단계와 진단 한계, 적용 후 재실행|[원안](prototype/07.jpg) · [07](07.jpg)|
|08|続きから · resume-list|[CurriculumResumeView](../../Views/CurriculumResumeView.swift)|23 · UI|목록 신설, 강제 종료 전후 장·문항과 다음 버튼 일치|[원안](prototype/08.jpg) · [08](08.jpg)|
|09|単語：出題 · study|[VocabularyStudySessionView](../../Views/VocabularyStudySessionView.swift)|J · UI|의미 전 평가 비활성, 진행 위치·음성 제공|[원안](prototype/09.jpg) · [09](09.jpg)|
|10|単語：意味の表示 · meaning|[VocabularyStudySessionView](../../Views/VocabularyStudySessionView.swift)|J · UI|접근성 크기에서 입력 연습 복귀 후 뜻이 가려져 순서·초점·스크롤 수정. 평가 버튼 위 뜻이 보임|[원안](prototype/10.jpg) · [10](10.jpg)|
|11|書いて覚える · write|[VocabularyStudySessionView](../../Views/VocabularyStudySessionView.swift)|J · UI|손글씨 그리기·한 획 취소·확인, 채점 기록과 분리. 큰 글자는 스크롤|[원안](prototype/11.jpg) · [11](11.jpg)|
|12|周回結果 · round|[VocabularyStudySessionView](../../Views/VocabularyStudySessionView.swift)|04 · UI|미암기 한 단어만 다음 회차에 진입|[원안](prototype/12.jpg) · [12](12.jpg)|
|13|単語学習完了 · vocab-complete|[VocabularyStudySessionView](../../Views/VocabularyStudySessionView.swift)|04 · UI|회독 종료와 실제 집계 표시|[원안](prototype/13.jpg) · [13](13.jpg)|
|14|ハングルの学習 · hangul|[LessonSessionView](../../Views/LessonSessionView.swift)|03 · UI|기본 자음 항목과 읽는 법, 저장된 레슨 완료 상태 확인|[원안](prototype/14.jpg) · [14](14.jpg)|
|15|発音・パッチム · pronunciation|[LessonSessionView](../../Views/LessonSessionView.swift)|03 · UI|비음화와 표기·발음 비교, 레슨 문항 채점과 재실행|[원안](prototype/15.jpg) · [15](15.jpg)|
|16|確認問題 · lesson-quiz|[LessonSessionView](../../Views/LessonSessionView.swift)|03 · UI|문항과 선택지, 제출 전 해설 비공개|[원안](prototype/16.jpg) · [16](16.jpg)|
|17|確認問題：解答 · lesson-feedback|[LessonSessionView](../../Views/LessonSessionView.swift)|03 · UI|제출 후 정답과 설명, 다음 단계 이동|[원안](prototype/17.jpg) · [17](17.jpg)|
|18|レッスン完了 · lesson-complete|[LessonSessionView](../../Views/LessonSessionView.swift)|03 · UI|과정 완료 후 저장 상태 확인|[원안](prototype/18.jpg) · [18](18.jpg)|
|19|文法：思い出す · grammar-recall|[GrammarLearningViews](../../Views/GrammarLearningViews.swift)|05 · UI|회상 대상과 학습 진행률|[원안](prototype/19.jpg) · [19](19.jpg)|
|20|文法：意味・形 · grammar-explain|[GrammarLearningViews](../../Views/GrammarLearningViews.swift)|05 · UI|의미와 접속 규칙 구분|[원안](prototype/20.jpg) · [20](20.jpg)|
|21|文法：例文 · grammar-example|[GrammarLearningViews](../../Views/GrammarLearningViews.swift)|05 · UI|한일 예문과 발음 조작|[원안](prototype/21.jpg) · [21](21.jpg)|
|22|文法：問題 · grammar-quiz|[GrammarLearningViews](../../Views/GrammarLearningViews.swift)|05 · UI|실제 문법 선택지와 응답|[원안](prototype/22.jpg) · [22](22.jpg)|
|23|文法：解答と解説 · grammar-feedback|[GrammarLearningViews](../../Views/GrammarLearningViews.swift)|05 · UI|채점·정답 해설과 오답 재학습 연결|[원안](prototype/23.jpg) · [23](23.jpg)|
|24|文法：自己評価 · grammar-judge|[GrammarLearningViews](../../Views/GrammarLearningViews.swift)|05 · UI|자기 평가를 채점과 구분|[원안](prototype/24.jpg) · [24](24.jpg)|
|25|文法：周回結果 · grammar-round|[GrammarLearningViews](../../Views/GrammarLearningViews.swift)|16 · UI|미숙 항목 한 건만 다음 회독|[원안](prototype/25.jpg) · [25](25.jpg)|
|26|文法：学習完了 · grammar-complete|[GrammarLearningViews](../../Views/GrammarLearningViews.swift)|05 · UI|완료 후 예정 등록, 오답은 16에서 별도 확인|[원안](prototype/26.jpg) · [26](26.jpg)|
|27|活用・入力練習 · production|[ProductionView](../../Views/ProductionView.swift)|06 · UI|입력 초안 재실행 복원|[원안](prototype/27.jpg) · [27](27.jpg)|
|28|入力：解答・解説 · production-feedback|[ProductionView](../../Views/ProductionView.swift)|06 · UI|활용 판정과 해설|[원안](prototype/28.jpg) · [28](28.jpg)|
|29|入力練習完了 · production-complete|[ProductionView](../../Views/ProductionView.swift)|06 · UI|입력 결과 저장 및 집계|[원안](prototype/29.jpg) · [29](29.jpg)|
|30|リスニング：再生前 · listening|[ListeningView](../../Views/ListeningView.swift)|18 · UI|재생 전 선택지·원문 숨김|[원안](prototype/30.jpg) · [30](30.jpg)|
|31|リスニング：再生後 · listening-played|[ListeningView](../../Views/ListeningView.swift)|18 · UI|정상 재생 완료 뒤 보기 공개|[원안](prototype/31.jpg) · [31](31.jpg)|
|32|書き取り：入力 · dictation|[ListeningView](../../Views/ListeningView.swift)|07 · UI|실제 듣고 받아쓰기. 초안 보존, 입력 도중에도 판정 버튼까지 스크롤|[원안](prototype/32.jpg) · [32](32.jpg)|
|33|聞き取り：解答 · listening-feedback|[ListeningView](../../Views/ListeningView.swift)|18 · UI|오답·정답·번역을 판정 후 공개|[원안](prototype/33.jpg) · [33](33.jpg)|
|34|聞き取り練習完了 · listening-complete|[ListeningView](../../Views/ListeningView.swift)|07 · UI|실제 12문항 집계|[원안](prototype/34.jpg) · [34](34.jpg)|
|35|復習一覧 · review|[CurriculumView](../../Views/CurriculumView.swift)|17 · UI|오늘 예정 0건에서 연습·도래일 구분. 예정 항목은 36~40에서 검증|[원안](prototype/35.jpg) · [35](35.jpg)|
|36|長期復習 · srs|[ReviewSessionView](../../Views/ReviewSessionView.swift)|U · 호스트|뜻 노출 전 등급 제한|[원안](prototype/36.jpg) · [36](36.jpg)|
|37|長期復習：評価 · srs-revealed|[ReviewSessionView](../../Views/ReviewSessionView.swift)|U · 호스트|뜻 공개 후 재접속 상태와 평가|[원안](prototype/37.jpg) · [37](37.jpg)|
|38|復習完了 · srs-complete|[ReviewSessionView](../../Views/ReviewSessionView.swift)|U · 호스트|중복 평가 후 1회 반영과 실제 완료 수|[원안](prototype/38.jpg) · [38](38.jpg)|
|39|文法の復習 · grammar-review|[GrammarReviewView](../../Views/GrammarReviewView.swift)|U · 호스트|선택 문법 퀴즈. 예정 복습과 구분하고 장기 복습 반영 0건 확인|[원안](prototype/39.jpg) · [39](39.jpg)|
|40|聞き取りの復習 · listening-review|[ListeningView](../../Views/ListeningView.swift)|U · 호스트|복습 시작 시 재청취 전 정답 잠금|[원안](prototype/40.jpg) · [40](40.jpg)|
|41|お気に入り・苦手 · saved|[LookupView](../../Views/LookupView.swift)|17 · UI|저장 항목에서 연습 대상을 선택하고 한 단어만 재개. 16·18에서 오답 재연습|[원안](prototype/41.jpg) · [41](41.jpg)|
|42|維持学習 · maintenance|[MaintenanceView](../../Views/MaintenanceView.swift)|22 · UI|유지 학습 진입, 후보는 실제 기록에 의존|[원안](prototype/42.jpg) · [42](42.jpg)|
|43|検索 · search|[LookupView](../../Views/LookupView.swift)|19 · UI|일본어 예문 검색 결과. 02에서 한국어 표제어, 22에서 문법 검색|[원안](prototype/43.jpg) · [43](43.jpg)|
|44|検索結果なし · search-empty|[LookupView](../../Views/LookupView.swift)|19 · UI|일치 항목 없음과 새 검색|[원안](prototype/44.jpg) · [44](44.jpg)|
|45|単語詳細 · detail|[LookupDetailView](../../Views/LookupDetailView.swift)|02 · UI|단어 상세·활용과 저장|[원안](prototype/45.jpg) · [45](45.jpg)|
|46|文法詳細 · grammar-detail|[LookupDetailView](../../Views/LookupDetailView.swift)|22 · UI|문법 검색과 상세 저장|[원안](prototype/46.jpg) · [46](46.jpg)|
|47|例文詳細 · example-detail|[LookupDetailView](../../Views/LookupDetailView.swift)|19 · UI|예문 음성과 저장 후 재진입|[원안](prototype/47.jpg) · [47](47.jpg)|
|48|学習記録 · record|[RecordsView](../../Views/RecordsView.swift)|20 · UI|기간 전환·코스 진행. 기본 글자의 작은 화면에서 집계 기간 버튼 대비를 수정|[원안](prototype/48.jpg) · [48](48.jpg)|
|49|設定 · settings|[SettingsView](../../Views/SettingsView.swift)|21 · UI|홈에서 설정으로 진입|[원안](prototype/49.jpg) · [49](49.jpg)|
|50|学習通知 · notifications|[SettingsView](../../Views/SettingsView.swift)|21 · UI|알림 설정과 시간 선택|[원안](prototype/50.jpg) · [50](50.jpg)|
|51|外観・文字サイズ · appearance|[SettingsView](../../Views/SettingsView.swift)|21 · UI|외관 선택과 재실행 복원|[원안](prototype/51.jpg) · [51](51.jpg)|
|52|広告を削除 · remove-ads|[RemoveAdsView](../../Views/RemoveAdsView.swift)|21 · UI|로컬 상품과 복원 안내|[원안](prototype/52.jpg) · [52](52.jpg)|
|53|購入状態 · purchase-state|[RemoveAdsView](../../Views/RemoveAdsView.swift)|SK · 호스트|로컬 구매 완료·재시작·복원. 미확인·보류 권한은 별도 StoreKit 테스트에서 검증|[원안](prototype/53.jpg) · [53](53.jpg)|
|54|プライバシー・データ · privacy|[SettingsView](../../Views/SettingsView.swift)|21 · UI|데이터 보존과 개인정보 화면|[원안](prototype/54.jpg) · [54](54.jpg)|
|55|音声を利用できない · audio-unavailable|[ListeningView](../../Views/ListeningView.swift)|U · 호스트|한국어 음성 부재를 주입. 정답 잠금·상태 보존과 다시 듣기 동작 확인|[원안](prototype/55.jpg) · [55](55.jpg)|
|56|教材未収録 · empty-course|[CurriculumView](../../Views/CurriculumView.swift)|22 · UI|미수록 단계 설명과 다른 학습 경로|[원안](prototype/56.jpg) · [56](56.jpg)|
|57|教材の保留 · retired|[ReviewSessionView](../../Views/ReviewSessionView.swift)|U · 호스트|미수록 ID 보류 후 일정·완료 수 보존|[원안](prototype/57.jpg) · [57](57.jpg)|
|58|データ読み込みエラー · error|[RootView](../../Views/RootView.swift)|U · 호스트|번들 리소스 누락 안내. 재시도 콜백과 리소스 재조회는 테스트 호스트에서 검사|[원안](prototype/58.jpg) · [58](58.jpg)|
