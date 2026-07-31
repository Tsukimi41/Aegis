# Stoica

Stoicaは、予定とタスクを一元管理し、選択したアプリやWebサイトをScreen Time APIで遮断するローカルファーストのiPhoneアプリです。

## 実装済み

- Today、Todo、日・週・月、時間割、バケットリスト、表示テンプレート
- Core Data（App Group内SQLite）による原子的なローカル永続化
- EventKit統合、ローカル通知、JSON入出力と事前検証
- FamilyActivityPicker、ManagedSettings、DeviceActivityによる選択・スケジュール・シールド
- 再開可能な関門、全件監査、3件ごとの待機、理由ルールエンジン、ペースト禁止写経、一時解放
- 峻厳モード用Keychainパスワード、段階的厳格化モデル、StoreKit 2検証済み購入サービス
- Device Activity Monitor/Report、Shield Configuration/Action、Widget Extension
- 直近53週間の日別使用量ヒートマップ、100通りの実績ベース肯定メッセージ、成長ノード、節約時間
- 権限拒否時のフォールバック、保持期間、時刻巻き戻し検知、多段階全削除

## 必要環境

- macOS、Xcode 16以降
- XcodeGen
- Apple Developer ProgramのTeam
- Main Appと4つのScreen Time API Extensionそれぞれに対するFamily Controls entitlement
- App Group `group.com.aegis.stoica`

WindowsではApple SDKが提供されないため、ビルドとシミュレータ/実機試験はできません。

## ビルド

```sh
xcodegen generate
open Stoica.xcodeproj
```

XcodeでDevelopment Teamを設定し、各TargetのBundle IDとApp GroupをDeveloper Portal側に登録してください。その後、`Stoica` Schemeを実機で実行します。Family Controls、Shield、Device Activityはシミュレータだけでは受入試験できません。

配布用Family Controlsは本体だけでなく、Device Activity Monitor／Report、Shield Action／Configurationの各Bundle IDにも個別申請が必要です。手順と申請対象は[申請チェックリスト](Config/FamilyControls-Distribution.md)を参照してください。WidgetはFamily Controlsを使用しないため対象外です。

コマンドラインテスト:

```sh
xcodebuild test \
  -project Stoica.xcodeproj \
  -scheme Stoica \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

Windows上の構成検査:

```powershell
./Scripts/validate-project.ps1
```

## セキュリティとデータ

タスク、監査集計、設定はApp Group内のSQLiteを正本として保存します。峻厳モードのパスワードはKeychainにのみ保存し、解除理由と写経途中の本文は永続化しません。CloudKit、外部DB、分析SDKは使用しません。データベース領域は端末バックアップ対象外として設定します。

個人所有iPhoneでは、利用者本人によるScreen Time認可解除、Stoicaの削除、端末初期化まで技術的に禁止できません。配布前にFamily Controls entitlement、StoreKit商品、実機での再シールド遅延を必ず検証してください。
