# DESIGN-02 화면 대조표

[원본 화면표](../../design/remake-v2/SCREEN_MAP.json)의 58개 항목은 화면과 상태를 함께 센다. 이 표는 소스 대조 범위이며 시뮬레이터 검증 결과는 [실행 기록](../DEV_REMAKE_01.md)을 따른다.

| 디자인 ID | 원본 연결 제안 | 이번 단계의 대응 |
|---|---|---|
| home | RootView | LearnView · 설정, 현재 학습, 복습, 연속 학습 |
| courses | LearnView | CurriculumView · 실제 레벨과 어휘 수 |
| chapters | CurriculumView | CurriculumLevelView / VocabularyStudySetsView · 완료 표시와 50개 단위 진행률 |
| courseinfo | CurriculumView | CurriculumLevelView · 실제 레슨 설명과 종류별 진행률 |
| placement | PlacementView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| diagnostic | PlacementView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| diagnostic-result | PlacementView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| resume-list | CurriculumResumeView | 홈 최근 경로 및 레벨별 진행 중 세트. 통합 재개 목록은 미구현 |
| study | VocabularyStudySessionView / VocabularyCardContentView | VocabularyStudySessionView · 한국어, 음성, 공개 전 판정 차단 |
| meaning | VocabularyStudySessionView / VocabularyCardContentView | VocabularyCardContentView · 뜻과 예문 번역 공개 |
| write | VocabularyStudySessionView / LessonSessionView | 기존 글자 쓰기 경로 유지. 단어 카드의 필기 전환은 미구현 |
| round | VocabularyStudySessionView | 저장된 회차의 판정 결과와 보류한 단어 수 |
| vocab-complete | VocabularyStudySessionView | 완료 세트의 단어 수, 회차, 재학습 및 다음 세트 |
| hangul | LessonSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| pronunciation | LessonSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| lesson-quiz | LessonSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| lesson-feedback | LessonSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| lesson-complete | LessonSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-recall | GrammarLearningViews | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-explain | GrammarLearningViews | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-example | GrammarLearningViews | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-quiz | GrammarLearningViews | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-feedback | GrammarLearningViews | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-judge | GrammarLearningViews | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-round | GrammarLearningViews | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-complete | GrammarLearningViews | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| production | ProductionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| production-feedback | ProductionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| production-complete | ProductionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| listening | ListeningView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| listening-played | ListeningView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| dictation | ListeningView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| listening-feedback | ListeningView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| listening-complete | ListeningView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| review | VocabularyListView / VocabularyStudySetsView | 복습 탭 → CurriculumReviewView |
| srs | ReviewSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| srs-revealed | ReviewSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| srs-complete | ReviewSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-review | GrammarReviewView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| listening-review | ListeningView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| saved | VocabularyStudySetsView / VocabularyListView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| maintenance | MaintenanceView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| search | LookupView | 검색 탭 → LookupView |
| search-empty | LookupView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| detail | LookupDetailView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| grammar-detail | LookupDetailView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| example-detail | LookupDetailView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| record | RecordsView | 기록 탭 → RecordsView |
| settings | SettingsView | 홈 설정 버튼 → SettingsView |
| notifications | SettingsView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| appearance | SettingsView | 시스템 밝기 및 Dynamic Type 연동. 별도 테마 설정은 미구현 |
| remove-ads | RemoveAdsView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| purchase-state | RemoveAdsView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| privacy | SettingsView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| audio-unavailable | ListeningView / LessonSessionView | 기존 모듈 경로 확인 · 개별 디자인 및 상태 검증 보류 |
| empty-course | CurriculumView | 등록된 단계별 수량을 조회하고 미수록 안내 유지 |
| retired | MaintenanceView / CurriculumView | 기존 오류 처리 유지. 별도 은퇴 상태 화면 미검증 |
| error | RootView / affected view | RootView 로딩 재시도와 기존 각 모듈의 오류 처리 |
