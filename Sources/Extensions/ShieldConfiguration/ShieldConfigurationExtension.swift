import ManagedSettings
import ManagedSettingsUI
import UIKit

final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    private var configuration: ShieldConfiguration {
        ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor.black,
            icon: UIImage(systemName: "shield.fill"),
            title: ShieldConfiguration.Label(text: "いま開く必要がありますか？", color: .white),
            subtitle: ShieldConfiguration.Label(
                text: "Stoicaの関門を完了するまで、この対象は解放されません。",
                color: .lightGray
            ),
            primaryButtonLabel: ShieldConfiguration.Label(text: "関門を開始する", color: .white),
            primaryButtonBackgroundColor: .systemRed,
            secondaryButtonLabel: ShieldConfiguration.Label(text: "閉じてタスクへ戻る", color: .systemGreen)
        )
    }
    override func configuration(shielding application: Application) -> ShieldConfiguration { configuration }
    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration { configuration }
    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { configuration }
    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration { configuration }
}
