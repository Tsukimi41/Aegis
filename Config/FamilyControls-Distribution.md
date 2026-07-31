# Family Controls Distribution申請チェックリスト

Family Controlsの配布用entitlementは、親アプリへの承認だけではScreen Time API Extensionへ継承されない。Apple DeveloperのCapability Requestsで、次の5つのApp IDをそれぞれ申請する。

| Target | Bundle ID | Family Controls申請 |
| --- | --- | --- |
| Stoica | `com.aegis.stoica` | 必須 |
| StoicaDeviceActivityMonitor | `com.aegis.stoica.device-activity-monitor` | 必須 |
| StoicaDeviceActivityReport | `com.aegis.stoica.device-activity-report` | 必須 |
| StoicaShieldConfiguration | `com.aegis.stoica.shield-configuration` | 必須 |
| StoicaShieldAction | `com.aegis.stoica.shield-action` | 必須 |
| StoicaWidgets | `com.aegis.stoica.widgets` | 不要（Family Controlsを使用しない） |

## 申請・署名手順

1. Certificates, Identifiers & Profilesで上記Bundle IDを個別のApp IDとして登録する。
2. 本体と4つのScreen Time API Extensionについて、Family Controls（Distribution）を同じ用途説明で個別申請する。
3. 5件すべてが`Assigned`になったことを確認する。
4. Xcodeの本体と4つのExtension TargetでFamily Controls capabilityを有効にする。
5. 手動署名の場合は、承認後に各TargetのProvisioning Profileを再生成・再取得する。
6. Archive後、各`.app`／`.appex`の署名済みentitlementに`com.apple.developer.family-controls = true`が含まれることを確認する。
7. TestFlightでDevice Activity Monitor／ReportとShield Action／Configurationを実機確認する。

Widget ExtensionにはApp Groupだけを付与し、Family Controls entitlementは付与しない。

参考: [Apple公式: Requesting the Family Controls entitlement](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement)
