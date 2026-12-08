import SwiftUI

// C8 任务进度 —— `/orders/:orderId/progress`
// 承运方主流程。三个推进按钮：PICKED_UP → IN_TRANSIT → DELIVERED
// 关键：按钮不是并列的三个，是**当前状态下一步的那一个**。做成一排会点错。

struct C8ProgressScreen: View {
    @State private var status = DKStatus.accepted

    private var nextStatus: DKStatus? {
        switch status {
        case .accepted:  .pickedUp
        case .pickedUp:  .inTransit
        case .inTransit: .delivered
        default:         nil
        }
    }

    private var nextLabel: String? {
        switch status {
        case .accepted:  "I have picked up the parcel"
        case .pickedUp:  "I am on the way"
        case .inTransit: "I have delivered it"
        default:         nil
        }
    }

    var body: some View {
        DKPage(title: "Active job", subtitle: "GP-2614", showsBack: true) {
            // —— 当前状态（大字）——
            DKCard {
                HStack(spacing: DK.Space.sm) {
                    Image(systemName: DKIcon.status(status))
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(DK.Color2.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status.label).font(DK.Font2.title)
                        Text(hint).font(DK.Font2.sub).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }

            // —— 收送信息 ——
            DKCard {
                DKKeyValue(label: "Pick up", value: DKData.pickupName, icon: DKIcon.Field.pickup)
                DKKeyValue(label: "Deliver", value: DKData.dropName, icon: DKIcon.Field.dropoff)
                DKKeyValue(label: "Parcel", value: "Birthday gift · 2 kg", icon: DKIcon.Field.parcel)
                Divider().overlay(DK.Color2.hairline)
                DKKeyValue(label: "Collect cash", value: "RM 18.00", icon: DKIcon.Field.money,
                           valueTint: DK.Color2.accent)
            }

            // —— 寄件人 ——
            DKCard {
                DKRow(icon: "person.crop.circle", title: "Meng Z.",
                      subtitle: "Sender · 4.9 ★", value: "Call", chevron: true)
            }

            // —— 唯一的下一步按钮 ——
            if let next = nextStatus, let label = nextLabel {
                DKCard {
                    Text("Next step").font(DK.Font2.meta).foregroundStyle(.secondary)
                    DKPrimaryButton(title: label, icon: DKIcon.status(next), style: .filled)
                    HStack(spacing: 5) {
                        Image(systemName: DKIcon.Field.info).font(.system(size: 10))
                        Text("Status can only move forward. You cannot undo this.")
                            .font(DK.Font2.meta)
                    }
                    .foregroundStyle(.tertiary)
                }
            } else {
                DKCard {
                    DKStateView(icon: DKIcon.status(.delivered),
                                title: "Job complete",
                                message: "Collect RM 18.00 in cash from the sender.",
                                tint: DK.Color2.success)
                }
            }
        }
    }

    private var hint: String {
        switch status {
        case .accepted:  "Head to Pavilion KL to collect"
        case .pickedUp:  "Deliver to Mid Valley Megamall"
        case .inTransit: "Arriving today, 16:20"
        case .delivered: "Delivered"
        default:         ""
        }
    }
}
