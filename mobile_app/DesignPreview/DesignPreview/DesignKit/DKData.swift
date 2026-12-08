import Foundation

// ═══════════════════════════════════════════════════════════════════════════
// DKData —— 预览用统一假数据
// ═══════════════════════════════════════════════════════════════════════════
//
// 全 23 页共用这一份。理由：
//   · 同一个订单在列表页和详情页如果数据不一样，评审时会当成 bug
//   · 地点用报告里的真实吉隆坡地名（Pavilion KL / Mid Valley），
//     不是 Lorem ipsum——假数据越像真的，越早暴露布局问题
//   · 金额一律 RM（马币），重量 kg、容量 m³、长度 m（W14 裁定，不用 L）

enum DKData {

    // MARK: - 地点

    static let pickupName    = "Pavilion KL"
    static let pickupDetail  = "Bukit Bintang, 55100 Kuala Lumpur"
    static let dropName      = "Mid Valley Megamall"
    static let dropDetail    = "Lingkaran Syed Putra, 59200 Kuala Lumpur"
    static let distance      = "9.4 km"
    static let duration      = "18 min"

    // MARK: - 订单样本

    struct Order: Identifiable {
        let id: String
        let cargo: String
        let weight: String
        let service: DKService
        let status: DKStatus
        let price: String
        let meta: String
        let pickup: String
        let drop: String
        var hasCandidates: Bool = false
    }

    static let orders: [Order] = [
        Order(id: "GP-2614", cargo: "Small parcel", weight: "2 kg",
              service: .express, status: .inTransit, price: "RM 18.00",
              meta: "Arriving today, 16:20",
              pickup: pickupName, drop: dropName),
        Order(id: "GP-2609", cargo: "Documents", weight: "0.5 kg",
              service: .sameDay, status: .accepted, price: "RM 12.00",
              meta: "Carrier on the way to pickup",
              pickup: "KL Sentral", drop: "Bangsar South"),
        Order(id: "GP-2603", cargo: "Small parcel", weight: "1.2 kg",
              service: .openBid, status: .pending, price: "RM 15.00",
              meta: "2 carriers matched",
              pickup: pickupName, drop: dropName, hasCandidates: true),
        Order(id: "GP-2588", cargo: "Box", weight: "4 kg",
              service: .scheduled, status: .pickedUp, price: "RM 22.00",
              meta: "Picked up 14:02",
              pickup: "Sunway Pyramid", drop: "Subang Jaya"),
        Order(id: "GP-2571", cargo: "Fragile item", weight: "1 kg",
              service: .priority, status: .delivered, price: "RM 26.00",
              meta: "Delivered Jun 27, 16:22",
              pickup: pickupName, drop: dropName),
        Order(id: "GP-2540", cargo: "Documents", weight: "0.3 kg",
              service: .express, status: .cancelled, price: "RM 10.00",
              meta: "Cancelled by you, Jun 25",
              pickup: "Ampang Park", drop: "Cheras"),
    ]

    // MARK: - 候选

    struct Candidate: Identifiable {
        let id: String
        let name: String
        let vehicle: String
        let detour: String
        let window: String
        let rating: String
        let trips: String
        let price: String
        let matchScore: Int
    }

    static let candidates: [Candidate] = [
        Candidate(id: "C1", name: "Aiman R.", vehicle: "Perodua Bezza",
                  detour: "+1.2 km", window: "Fits your 14:00–18:00",
                  rating: "4.9", trips: "128 trips", price: "RM 18.00", matchScore: 94),
        Candidate(id: "C2", name: "Siti N.", vehicle: "Honda City",
                  detour: "+2.6 km", window: "Fits your 14:00–18:00",
                  rating: "4.8", trips: "96 trips", price: "RM 16.50", matchScore: 88),
        Candidate(id: "C3", name: "Wei J.", vehicle: "Toyota Hilux",
                  detour: "+3.4 km", window: "Tight — 16:30–18:00",
                  rating: "4.7", trips: "212 trips", price: "RM 15.00", matchScore: 76),
    ]

    // MARK: - 承运路线

    static let vehicleModel   = "Perodua Bezza 1.3"
    static let plateNumber    = "WXY 4821"
    static let lengthRange    = "3.8 – 4.3 m"
    static let loadRange      = "1.5 – 2.0 t"
    static let volumeRange    = "12.3 – 19.8 m³"

    // MARK: - 时间线

    struct Event: Identifiable {
        let id = UUID()
        let status: DKStatus
        let title: String
        let time: String
        let note: String?
    }

    static let timeline: [Event] = [
        Event(status: .inTransit, title: "In transit",
              time: "Today, 15:04", note: "Left Pavilion KL"),
        Event(status: .pickedUp, title: "Picked up",
              time: "Today, 14:02", note: "Handed to Aiman R."),
        Event(status: .accepted, title: "Accepted",
              time: "Today, 11:20", note: "Aiman R. accepted your request"),
        Event(status: .pending, title: "Request published",
              time: "Today, 11:02", note: nil),
    ]

    // MARK: - 可接任务（承运方视角）

    struct AvailableJob: Identifiable {
        let id: String
        let cargo: String
        let weight: String
        let detour: String
        let payout: String
        let from: String
        let to: String
        let posted: String
    }

    static let availableJobs: [AvailableJob] = [
        AvailableJob(id: "GP-2614", cargo: "Small parcel", weight: "2 kg",
                     detour: "+1.2 km", payout: "RM 18.00",
                     from: "Pavilion KL", to: "Mid Valley", posted: "2 min ago"),
        AvailableJob(id: "GP-2617", cargo: "Documents", weight: "0.5 kg",
                     detour: "+0.8 km", payout: "RM 12.00",
                     from: "KL Sentral", to: "Bangsar South", posted: "8 min ago"),
        AvailableJob(id: "GP-2619", cargo: "Box", weight: "6 kg",
                     detour: "+2.4 km", payout: "RM 24.00",
                     from: "Bukit Bintang", to: "Cheras", posted: "14 min ago"),
    ]

    // MARK: - 账号

    static let userName  = "Meng Z."
    static let userEmail = "meng@example.com"
    static let userRating = "4.9"
    static let userTrips  = "42 trips"
}
