import SwiftUI

@MainActor
struct SettingsView: View {
    @AppStorage(StudyDisplay.repeatOrder) private var repeatOrder = "shuffle"
    @AppStorage(StudyDisplay.newSet) private var chapterWords = VocabularySetCatalog.chapterSize
    @AppStorage(StudyDisplay.start) private var start = 0
    @AppStorage(StudyDisplay.voice) private var speed = AudioSpeed.normal.rawValue
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var preferences: LearningPreferencesStore
    @Environment(\.scenePhase) private var phase
    var body: some View {
        StudyColumn {
            StudySection("学習") {
                if let services = model.container {
                    NavigationLink { PlacementView(services:services) } label: {
                        StudyNavigationLabel(title:"開始位置・レベル診断")
                    }.buttonStyle(.plain)
                }
                Picker("起動時に開く画面",selection:$start) {
                    ForEach(Array(["ホーム","学習","復習","検索","記録"].enumerated()),id:\.offset) { index,title in
                        Text(title).tag(index)
                    }
                }.tint(.primary).frame(minHeight:44)
                Picker("1章の単語数",selection:$chapterWords) {
                    ForEach([10,20,50],id:\.self) { count in Text("\(count)語ずつ").tag(count) }
                }.tint(.primary).frame(minHeight:44)
                StudyLabel(text:"50語の章は20語・20語・10語に分けて学びます。作成済みのセットや学習途中の単語はそのままです。",style:.footnote)
                Picker("次の周の順番",selection:$repeatOrder) {
                    Text("シャッフル").tag("shuffle")
                    Text("前の回と同じ順番").tag("original")
                }.tint(.primary).frame(minHeight:44)
                StudyLabel(text:"まだ覚えていない単語だけを次の周で繰り返します。途中の周の順番は変わりません。",style:.footnote)
            }
            StudySection("短い復習") {
                Picker("新しく始める復習の量",selection:Binding(get:{preferences.value.amount},set:{preferences.setAmount($0)})) {
                    ForEach(StudyAmount.allCases,id:\.rawValue) { Text($0.title).tag($0) }
                }.pickerStyle(.menu).tint(.primary)
                StudyLabel(text:"短い単語復習の目安です。途中で閉じても保存されます。始めている復習の内容は変更しません。",style:.footnote)
            }
            StudySection("学習通知") {
                NavigationLink { ReminderOptionsView() } label: {
                    StudyNavigationLabel(title:"毎日の通知と時間")
                }.buttonStyle(.plain)
                LearningValueRow("通知",value:preferences.value.reminderEnabled ? "オン" : "オフ")
            }
            StudySection("表示・音声") {
                NavigationLink { DisplaySettings() } label: {
                    StudyNavigationLabel(title:"外観と文字サイズ")
                }.buttonStyle(.plain)
                Picker("単語・例文の読み上げ",selection:$speed) {
                    Text("標準").tag(AudioSpeed.normal.rawValue)
                    Text("ゆっくり").tag(AudioSpeed.slow.rawValue)
                }.tint(.primary).frame(minHeight:44)
                StudyLabel(text: "聞き取り問題の速度は問題ごとに選べます。単語と文法は音声なしでも学習できます。個別発音の確認には検証済みの録音を使用します。")
            }
            StudySection {
                NavigationLink {
                    RemoveAdsView()
                } label: {
                    StudyNavigationLabel(title: "広告を削除・購入を復元")
                }
                .buttonStyle(.plain)
            }
            StudySection {
                NavigationLink { LocalDataSettings() } label: {
                    StudyNavigationLabel(title:"プライバシーとデータ")
                }.buttonStyle(.plain)
                StudyLabel(text: "アプリ情報", style: .headline)
                if let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String {
                    LearningValueRow("バージョン",value:version)
                }
                StudyLabel(text: "データ", style: .headline)
                    .accessibilityAddTraits(.isHeader)
                StudyLabel(text: "教材と学習記録はこの端末で利用できます。音声は端末の韓国語音声の利用状況によります。").fixedSize(horizontal: false, vertical: true)
                StudyLabel(text: "アプリを削除すると端末内の記録も削除されます。別の端末への同期はありません。")
                LearningValueRow("教材バージョン",value:String(model.container?.metadata.contentVersion ?? 0),valueIdentifier:"settings-content-version")
                if model.container?.metadata.isFixture == true { FixtureNotice() }
            }
        }
        .navigationTitle("設定").navigationBarTitleDisplayMode(.inline)
            .task { await preferences.reconcile() }
            .onChange(of:phase) { if $0 == .active { Task { await preferences.reconcile() } } }
    }
}

struct DisplaySettings: View {
    @AppStorage(StudyDisplay.appearance) private var appearance = "system"
    @AppStorage(StudyDisplay.text) private var size = "system"
    private func choice(_ label:String, _ value:String, _ selection: Binding<String>) -> some View {
        Button {
            selection.wrappedValue = value
        } label: {
            HStack {
                Text(label).fixedSize(horizontal:false,vertical:true)
                Spacer()
                if selection.wrappedValue == value {
                    Image(systemName:"checkmark").foregroundStyle(StudyTheme.dark).accessibilityHidden(true)
                }
            }.frame(maxWidth:.infinity,minHeight:44,alignment:.leading).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selection.wrappedValue == value ? .isSelected : [])
    }
    var body: some View {
        StudyColumn {
            StudySection("外観") {
                choice("自動","system",$appearance)
                choice("ライト","light",$appearance)
                choice("ダーク","dark",$appearance)
            }
            StudySection("文字サイズ") {
                choice("端末に合わせる","system",$size)
                choice("大きめ","large",$size)
                choice("さらに大きく","larger",$size)
                StudyLabel(text:"iPhoneでこれより大きい文字を選んでいるときは、端末の設定を優先します。",style:.footnote)
            }
            StudySection("表示例") {
                Text("한국어를 공부해요.").font(.title2.bold())
                Text("韓国語を勉強します。")
            }
        }.navigationTitle("外観と文字サイズ").navigationBarTitleDisplayMode(.inline)
    }
}

struct LocalDataSettings: View {
    @AppStorage("dictionary.local.v1") private var data = Data()
    @State private var confirming = false
    var body: some View {
        StudyColumn {
            StudySection("端末内の記録") {
                Text("検索には端末内の教材を使います。学習履歴と保存した項目は、この端末に記録されます。")
                LearningValueRow("最近の検索",value:"\(SearchLibrary.read(data).searches.count)件")
                Button("検索履歴を消去",role:.destructive) { confirming = true }
                    .frame(minHeight:44).disabled(SearchLibrary.read(data).searches.isEmpty)
                    .confirmationDialog("検索履歴だけを消去しますか？",isPresented:$confirming,titleVisibility:.visible) {
                        Button("消去する",role:.destructive) {
                            var copy = SearchLibrary.read(data)
                            copy.searches = []
                            if let updated = try? JSONEncoder().encode(copy) { data = updated }
                        }
                        Button("キャンセル",role:.cancel) {}
                    }
                StudyLabel(text:"保存した項目、途中の学習、復習の予定は残ります。アプリの削除で端末内の学習履歴も消えます。",style:.footnote)
            }
            StudySection("広告と購入") {
                Text("購入情報はApp Storeで確認します。広告の選択や購入状態は次の画面で確認できます。")
                NavigationLink { RemoveAdsView() } label: { StudyNavigationLabel(title:"広告を削除・購入を復元") }
                    .buttonStyle(.plain)
            }
        }.navigationTitle("プライバシーとデータ").navigationBarTitleDisplayMode(.inline)
    }
}


struct ReminderOptionsView: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var preferences: LearningPreferencesStore
    var body: some View {
        StudyColumn {
            StudySection("学習のリマインダー") {
                Toggle("毎日通知する",isOn:Binding(get:{preferences.value.reminderEnabled},set:{enabled in Task { await preferences.setReminder(enabled) }}))
                    .disabled(preferences.busy)
                DatePicker(selection:Binding(get:{preferences.reminderDate},set:{date in Task { await preferences.setTime(date) }}),displayedComponents:.hourAndMinute) { StudyLabel(text:"時間") }
                    .disabled(preferences.busy)
                StudyLabel(text:"端末の時刻で通知します。復習の有無にかかわらず、学習のきっかけをお知らせします。",style:.footnote)
                if preferences.denied {
                    StudyLabel(text:"通知はiPhoneの設定で許可できます。通知なしでもすべての学習を利用できます。",style:.footnote)
                    Button("iPhoneの設定を開く") { if let url = URL(string:UIApplication.openSettingsURLString) { openURL(url) } }.tint(.primary).frame(minHeight:44)
                }
                if let message = preferences.message { Text(message).font(.footnote) }
            }
        }.navigationTitle("学習通知").navigationBarTitleDisplayMode(.inline)
    }
}
