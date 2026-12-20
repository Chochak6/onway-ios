import Foundation
import SwiftUI
import OnwayData
import OnwayDomain
import OnwayUIKit

// MARK: - 首页外壳

// MARK: - 定位注入

private struct LocationProviderKey: EnvironmentKey {
    static let defaultValue: LocationProviding = PreviewLocationProvider()
}

public extension EnvironmentValues {
    var locationProvider: LocationProviding {
        get { self[LocationProviderKey.self] }
        set { self[LocationProviderKey.self] = newValue }
    }
}

/// 建单前的本地校验失败（T739）：只带一条给用户看的文案。
struct SendRequestValidationError: Error {
    let message: String
}

// MARK: - 首页 Send 段：地址详情 / 地图选点目标（T733 · T842）

/// 首页 Send 段地图选点目标（P / D 右侧地图圆钮）。
enum HomeMapTarget: String, Identifiable, Equatable {
    case pickup
    case dropoff
    /// T832：Carrier 三步下单的起点 / 终点（同一 `MapPickerView` 单字段入口）。
    case carryOrigin
    case carryDestination
    var id: String { rawValue }
}


public struct HomeView: View {

    // MARK: 依赖

    private let onSendEntry: () -> Void

    @Environment(\.locationProvider) private var locationProvider

    @State private var path: [HomeRoute] = []

    @State private var ordersSection: OrdersListSection = .active
    @State private var segmentState: HomeSegment = .send

    // MARK: - 首页 Send 段：地址卡 / 联系人 / 服务方式 / 出价（T733 · Sender v3）

    @State private var pickupAddress = HomeSendAddress(name: "")
    @State private var dropoffAddress = HomeSendAddress(name: "")
    @State private var sendServiceMode: SendServiceMode = .pooled
    @State private var addressEditTarget: HomeAddressSide?
    @State private var addressDraft = HomeAddressDetailDraft()
    @State private var addressSearchSide: HomeAddressSide?
    @State private var addressMapSide: HomeAddressSide?
    @State private var pendingAddressMapSide: HomeAddressSide?
    @State private var mapPickerTarget: HomeMapTarget?
    @State private var userOfferedPrice: Money?

    // MARK: - 寄件流程草稿
    @State private var sendPlace: SendPlaceDraft = SendPlaceDraft()
    @State private var sendTime: SendTimeDraft = SendTimeDraft()
    @State private var sendParcel: SendParcelDraft = SendParcelDraft()

    // MARK: - Carrier 三步下单草稿（T832 · Sender 同款三步）

    @State private var carryOrderDraft: CarryOrderDraft = CarryOrderDraft()
    @State private var carryMatchingCardVisible = false
    /// T958：27 可接任务列表（数据源 = `requests.fetchAvailableRequests`，与 `acceptRequest` 同一仓储；
    /// 不再硬编码 GP-2614 / GP-2609）。`.loaded(route:, jobs: [])` → 30 空态。
    @State private var carryAvailableState: CarryAvailableState = .loading
    @State private var isPublishingCarryOrder = false
    @State private var carryOrderPublished = false
    @State private var carryPublishErrorMessage: String?
    @State private var showsCarryPublishError = false


    // MARK: 初始化

    @State private var cancellingOrderId: CancelTarget?
    @State private var cancelReason: CancelOrderReason = .planChanged

    @State private var submittedOrderId: String?

    // MARK: - 建单提交（T739）
    @State private var isSubmittingOrder = false
    @State private var submitErrorMessage: String?
    @State private var showsSubmitError = false

    @State private var isMatchCardCollapsed = false

    @State private var matchCardDragX: CGFloat = 0

    // MARK: T714 M1 呼吸光环动效状态

    @State private var matchCardEntranceOn = false
    @State private var matchCardHasEntered = false
    @State private var matchCardBodyBreathing = false
    @State private var matchCardShadowBloom: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let orders: any OrderRepository

    private let requests: any RequestRepository

    private let routes: any RouteRepository

    @State private var acceptState: AcceptState = .idle

    @State private var acceptingRequestId: String?

    @State private var matchResult: MatchResult = MatchesSample.filled

    @State private var isLoadingMatches = false

    @State private var hasLoadedMatches = false

    @State private var matchRequestId: String = ""

    @State private var showMatchRefreshFailed = false

    @State private var cancelledIds: Set<String> = []

    @State private var cancelledFrom: [String: OrderStatus] = [:]
    @State private var cancelReasons: [String: CancelOrderReason] = [:]

    @State private var isCancelling = false

    @State private var cancelError: String?

    @State private var advancedStatusByOrder: [String: OrderStatus] = [:]

    @State private var isAdvancing = false

    @State private var advanceError: String?

    public init(
        onSendEntry: @escaping () -> Void = {},
        orders: any OrderRepository = OrderDetailSampleData.seededRepository,
        requests: any RequestRepository = RequestRepositoryMock.seeded(),
        routes: any RouteRepository = RouteRepositoryMock.seeded()
    ) {
        self.onSendEntry = onSendEntry
        self.orders = orders
        self.requests = requests
        self.routes = routes
    }

    // MARK: - Send 段·地址详情弹窗 / 地图选点（T733 · T842 接线）

    private func openAddressEdit(_ side: HomeAddressSide) {
        addressDraft = HomeAddressDetailDraft(
            address: side == .pickup ? pickupAddress : dropoffAddress
        )
        pendingAddressMapSide = nil
        addressSearchSide = nil
        addressMapSide = nil
        addressEditTarget = side
    }

    private func dismissAddressEdit() {
        addressSearchSide = nil
        addressMapSide = nil
        pendingAddressMapSide = nil
        addressEditTarget = nil
    }

    private func confirmAddressEdit(for side: HomeAddressSide) {
        let updated = addressDraft.applyingToHomeAddress()
        if side == .pickup {
            pickupAddress = updated
        } else {
            dropoffAddress = updated
        }
        dismissAddressEdit()
    }

    private func applyAddressSearchResult(_ result: AppSearchResult) {
        let coordinate = result.coordinate.flatMap {
            GeoPoint(latitude: $0.latitude, longitude: $0.longitude)
        }
        addressDraft.applyAddressSelection(
            name: result.name,
            region: result.detail ?? "",
            coordinate: coordinate
        )
    }

    private func addressDetailCopy(for side: HomeAddressSide) -> HomeAddressDetailCopy {
        let isPickup = side == .pickup
        return HomeAddressDetailCopy(
            title: L10n.text(isPickup ? "home.address.detail.pickupTitle" : "home.address.detail.dropoffTitle"),
            addressLabel: L10n.text("home.address.detail.addressLabel"),
            addressPlaceholder: L10n.text("home.address.detail.addressPlaceholder"),
            floorLabel: L10n.text("home.address.detail.floorLabel"),
            floorPlaceholder: L10n.text("home.address.detail.floorPlaceholder"),
            contactNameLabel: L10n.text("home.address.detail.contactNameLabel"),
            contactPhoneLabel: L10n.text("home.address.detail.contactPhoneLabel"),
            namePlaceholder: L10n.text("home.address.detail.namePlaceholder"),
            phonePlaceholder: L10n.text("home.address.detail.phonePlaceholder"),
            confirmTitle: L10n.text("home.address.detail.confirm")
        )
    }

    private func addressSearchCopy(for side: HomeAddressSide) -> HomeAddressSearchCopy {
        HomeAddressSearchCopy(
            title: L10n.text(side == .pickup ? "home.address.search.pickupTitle" : "home.address.search.dropoffTitle"),
            searchPlaceholder: L10n.text("home.address.search.placeholder"),
            chooseOnMapTitle: L10n.text("home.address.search.chooseOnMap"),
            emptyPrompt: L10n.text("home.address.search.emptyPrompt"),
            loadingText: L10n.text("home.address.search.loading"),
            noResultsText: L10n.text("home.address.search.noResults"),
            failedText: L10n.text("home.address.search.failed"),
            retryText: L10n.text("home.address.search.retry"),
            closeLabel: L10n.text("home.address.search.close"),
            clearLabel: L10n.text("home.address.search.clear")
        )
    }

    private var addressSearchPresented: Binding<Bool> {
        Binding(
            get: { addressSearchSide != nil },
            set: { if !$0 { addressSearchSide = nil } }
        )
    }

    private func addressSearchSheetConfig(for side: HomeAddressSide) -> AppSheetConfig {
        AppSheetConfig(
            title: addressSearchCopy(for: side).title,
            detents: [.large],
            showsCloseButton: true,
            glass: true
        )
    }

    private func addressEditorSheet(for side: HomeAddressSide) -> some View {
        NavigationStack {
            ZStack(alignment: .topLeading) {
                AppGlassCanvas()
                HomeAddressEditSheet(
                    copy: addressDetailCopy(for: side),
                    side: side,
                    draft: $addressDraft,
                    onTapAddress: {
                        addressSearchSide = side
                    },
                    onTapMap: {
                        addressMapSide = side
                    },
                    onConfirm: {
                        confirmAddressEdit(for: side)
                    }
                )
            }
            .navigationTitle(addressDetailCopy(for: side).title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    AppPlainButton(action: { dismissAddressEdit() }) {
                        AppGlyphView(.close, size: 16, weight: .semibold)
                            .foregroundStyle(AppGlassColor.ink)
                            .frame(width: AppTouchTarget.minimum, height: AppTouchTarget.minimum)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(L10n.text("home.address.search.close"))
                }
            }
            .appSheet(
                isPresented: addressSearchPresented,
                config: addressSearchSheetConfig(for: side),
                onClose: { addressSearchSide = nil }
            ) {
                HomeAddressSearchSheet(
                    copy: addressSearchCopy(for: side),
                    initialQuery: addressDraft.addressName,
                    onPick: { result in
                        applyAddressSearchResult(result)
                        addressSearchSide = nil
                    },
                    onChooseOnMap: {
                        // 先关搜索抽屉；它收起后（onDisappear）再接力开地图。
                        pendingAddressMapSide = side
                        addressSearchSide = nil
                    }
                )
                .onDisappear { presentPendingAddressMap() }
            }
            .sheet(item: $addressMapSide) { mapSide in
                addressMapPicker(for: mapSide)
                    .presentationCornerRadius(AppRadius.sheet)
            }
        }
        .presentationDetents([.large])
        .presentationCornerRadius(AppRadius.sheet)
    }

    private func presentPendingAddressMap() {
        guard let side = pendingAddressMapSide else { return }
        pendingAddressMapSide = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            addressMapSide = side
        }
    }

    private func addressMapPicker(for side: HomeAddressSide) -> some View {
        MapPickerView(
            locationProvider: locationProvider,
            lockedRole: side == .pickup ? .pickup : .dropoff,
            initialPoint: addressDraft.coordinate.map {
                MapPickerPoint(coordinate: $0, address: addressDraft.addressName)
            },
            onConfirmSingle: { point in
                addressDraft.applyAddressSelection(
                    name: point.displayText,
                    region: "",
                    coordinate: point.coordinate
                )
                addressMapSide = nil
            },
            onBack: {
                addressMapSide = nil
            }
        )
        .ignoresSafeArea(edges: .bottom)
    }

    /// 地图选点（复用既有 `MapPickerView` 单字段入口：`lockedRole` + `onConfirmSingle`）： 确认后把 `point.displayText`（有反查地址用地址，否则坐标串）回填地名…
    @ViewBuilder
    private func mapPickerSheet(for target: HomeMapTarget) -> some View {
        switch target {
        case .pickup, .dropoff:
            let address = target == .pickup ? pickupAddress : dropoffAddress
            MapPickerView(
                locationProvider: locationProvider,
                lockedRole: target == .pickup ? .pickup : .dropoff,
                initialPoint: address.coordinate.map {
                    MapPickerPoint(coordinate: $0, address: address.name)
                },
                onConfirmSingle: { point in
                    let name = point.displayText
                    if target == .pickup {
                        pickupAddress.name = name
                        pickupAddress.region = ""
                        pickupAddress.coordinate = point.coordinate
                    } else {
                        dropoffAddress.name = name
                        dropoffAddress.region = ""
                        dropoffAddress.coordinate = point.coordinate
                    }
                    mapPickerTarget = nil
                },
                onBack: {
                    mapPickerTarget = nil
                }
            )
            .ignoresSafeArea(edges: .bottom)

        case .carryOrigin, .carryDestination:
            let isOrigin = target == .carryOrigin
            let name = isOrigin ? carryOrderDraft.origin : carryOrderDraft.destination
            let coordinate = isOrigin ? carryOrderDraft.originPoint : carryOrderDraft.destinationPoint
            MapPickerView(
                locationProvider: locationProvider,
                lockedRole: isOrigin ? .pickup : .dropoff,
                initialPoint: coordinate.map {
                    MapPickerPoint(coordinate: $0, address: name)
                },
                onConfirmSingle: { point in
                    let pickedName = point.displayText
                    if isOrigin {
                        carryOrderDraft.origin = pickedName
                        carryOrderDraft.originPoint = point.coordinate
                    } else {
                        carryOrderDraft.destination = pickedName
                        carryOrderDraft.destinationPoint = point.coordinate
                    }
                    mapPickerTarget = nil
                },
                onBack: {
                    mapPickerTarget = nil
                }
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: - Body

    public var body: some View {
        NavigationStack(path: $path) {
            homeScreen
                .navigationDestination(for: HomeRoute.self) { route in
                    destination(for: route)
                }
                .sheet(item: $cancellingOrderId) { target in
                    cancelSheet(for: target.orderId)
                }
                .onChange(of: submittedOrderId) { _, newValue in
                    if newValue != nil {
                        path.removeAll()
                        isMatchCardCollapsed = false
                    }
                }
                .onChange(of: carryOrderPublished) { _, published in
                    guard published else { return }
                    path.removeAll()
                    carryMatchingCardVisible = true
                    carryOrderPublished = false
                }
        }
        .task(id: matchTaskKey) {
            guard isOnMatchesPage else { return }
            await loadMatches(requestId: pendingMatchRequestId, showSkeleton: !hasLoadedMatches)
        }
        .appToast(
            isPresented: $showMatchRefreshFailed,
            message: L10n.text("common.loadFailed"),
            tone: .info
        )
        .appToast(
            isPresented: $showsSubmitError,
            message: submitErrorMessage ?? L10n.text("send.review.submitFailed"),
            tone: .info
        )
        .appToast(
            isPresented: $showsCarryPublishError,
            message: carryPublishErrorMessage ?? L10n.text("carry.order.publishFailed"),
            tone: .info
        )
        .sheet(item: $mapPickerTarget) { target in
            mapPickerSheet(for: target)
        }
        .sheet(item: $addressEditTarget) { side in
            addressEditorSheet(for: side)
        }
    }

    private var isOnMatchesPage: Bool {
        switch path.last {
        case .matches, .orderMatches: return true
        default: return false
        }
    }

    private var pendingMatchRequestId: String? {
        if case .orderMatches(let orderId) = path.last { return orderId }
        return nil
    }

    private var matchTaskKey: String {
        guard let last = path.last else { return "root" }
        switch last {
        case .matches: return "matches-\(path.count)"
        case .orderMatches(let id): return "orderMatches-\(id)-\(path.count)"
        default: return "idle-\(path.count)"
        }
    }

    private func cancelSheet(for orderId: String) -> some View {
        let detail = OrderDetailSampleData.detail(for: orderId)
        return VStack(alignment: .leading, spacing: AppSpacing.lg) {
            CancelOrderContent(
                orderId: orderId,
                cargoName: detail.cargoName,
                status: detail.status,
                reason: $cancelReason,
                onConfirm: { selected in
                    cancelReason = selected
                    confirmCancel(orderId, reason: selected)
                },
                onKeep: {
                    cancelError = nil
                    cancellingOrderId = nil
                }
            )
            if let cancelError {
                Text(cancelError)
                    .font(AppFont.subheadline)
                    .foregroundStyle(AppColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear {
            if cancelReason != .default {
                cancelReason = .default
            }
        }
    }

    private func confirmCancel(_ orderId: String, reason selected: CancelOrderReason) {
        guard !isCancelling else { return }
        isCancelling = true
        cancelError = nil
        let fromStatus = detail(for: orderId).status
        let reason = selected.rawValue
        Task {
            do {
                _ = try await orders.cancelOrder(id: orderId, reason: reason)
                cancelledFrom[orderId] = fromStatus
                cancelReasons[orderId] = selected
                cancelledIds.insert(orderId)
                cancellingOrderId = nil
            } catch {
                cancelError = L10n.text("order.cancel.failed")
            }
            isCancelling = false
        }
    }

    private func confirmAccept(requestId: String) {
        guard acceptState != .submitting else { return }
        acceptState = .submitting
        acceptingRequestId = requestId
        Task {
            do {
                let accepted = try await requests.acceptRequest(id: requestId)
                acceptState = .accepted(orderId: accepted.orderId)
                advanceError = nil
                // T958：接单成功 → 29 进度页。
                //   · 状态置 accepted（进度页从 Accepted 起步可推进，而不是样例的 inTransit）；
                //   · 把接到的单登记进订单仓储（mock 种子只有 GP-*，不登记 updateStatus 会 notFound）；
                //   · 用 `.carryOrderProgress` 替换 28 的 destination：返回即回 27 列表（此时已空 → 30 空态）。
                registerAcceptedOrderForProgress(accepted)
                advancedStatusByOrder[accepted.orderId] = accepted.status
                if let last = path.last, case .carryTaskDetail = last {
                    path[path.count - 1] = .carryOrderProgress(accepted.orderId)
                } else {
                    path.append(.carryOrderProgress(accepted.orderId))
                }
            } catch AppError.conflict {
                // 409 已被别人原子抢占：留页，内容替换为被抢界面。
                acceptState = .takenByOther
            } catch AppError.notFound {
                acceptState = .gone
            } catch {
                acceptState = .failed
            }
        }
    }

    private func retryAccept() {
        guard let requestId = acceptingRequestId else { return }
        confirmAccept(requestId: requestId)
    }

    private func confirmAdvance(orderNumber: String, to target: OrderStatus) {
        guard !isAdvancing else { return }
        isAdvancing = true
        advanceError = nil
        Task {
            do {
                let result = try await orders.updateStatus(id: orderNumber, to: target, remark: nil)
                advancedStatusByOrder[orderNumber] = result.order.status
            } catch AppError.conflict {
                await refreshAdvancedStatus(orderNumber: orderNumber)
            } catch {
                advanceError = OrderProgressCopy.advanceFailed
            }
            isAdvancing = false
        }
    }

    private func refreshAdvancedStatus(orderNumber: String) async {
        guard let fresh = try? await orders.fetchOrderDetail(id: orderNumber) else { return }
        advancedStatusByOrder[orderNumber] = fresh.status
    }

    private func detail(for orderId: String) -> OrderDetail {
        let base = OrderDetailSampleData.detail(for: orderId)
        if cancelledIds.contains(orderId) {
            return OrderDetailSampleData.cancelled(base)
        }
        if let advanced = advancedStatusByOrder[orderId], advanced != base.status {
            return OrderDetail(
                orderId: base.orderId,
                status: advanced,
                statusText: nil,
                pickupLabel: base.pickupLabel,
                dropoffLabel: base.dropoffLabel,
                distanceText: base.distanceText,
                windowText: base.windowText,
                cargoName: base.cargoName,
                serviceType: base.serviceType,
                weightText: base.weightText,
                itemNote: base.itemNote,
                carrier: base.carrier,
                totalAmount: base.totalAmount
            )
        }
        return base
    }

    // MARK: - T958 · 可接任务（数据源与 acceptRequest 同源）＋ 27 顶部路线

    /// 27 顶部路线卡：用刚发布的 `carryOrderDraft` —— summary = 起点→终点，detail = 出发时间 · 车型。
    /// 不再写死示例路线/示例车名（T951 P2-A）。
    private var carryAvailableRoute: CarryCurrentRoute {
        let summary = CarryOrderDisplay.routeLine(
            origin: carryOrderDraft.origin,
            destination: carryOrderDraft.destination
        )
        let detail = [
            CarryOrderDisplay.departureText(carryOrderDraft),
            // T968：车型展示与设计 25/27 一致（类型 · 档位，如「四轮 · 中型」）。
            CarryOrderDisplay.vehicleSummaryText(
                type: carryOrderDraft.vehicleType,
                size: carryOrderDraft.vehicleSize
            ),
        ].joined(separator: " · ")
        return CarryCurrentRoute(summary: summary, detail: detail)
    }

    /// 一条仓储可接请求 → 27 任务卡。id/报价来自仓储返回的同一请求（可被 `acceptRequest` 接受）；
    /// 货描/取送点等明细 mock 期用 `TaskDetailSampleData`（与 28 详情页同一份样例，不另编）。
    private func carryAvailableJob(for summary: OrderSummary) -> CarryAvailableJob {
        let detail = TaskDetailSampleData.task(for: summary.requestId)
        let payout = summary.suggestedPrice?.displayString
            ?? Money(cents: 1_800)?.displayString
            ?? CarryOrderDisplay.dash
        return CarryAvailableJob(
            id: summary.requestId,
            // T989：设计 27 卡上是「Small parcel · Express」（首字母大写），字段本身仍是样例原文。
            cargo: "\(detail.cargoName) · \(detail.serviceType.capitalized)",
            spec: detail.specText,
            payout: payout,
            detour: detail.detourText ?? CarryOrderDisplay.dash,
            pickup: detail.pickupLabel,
            dropoff: detail.dropoffLabel,
            timing: detail.windowText ?? ""
        )
    }

    /// 拉可接任务。`RequestRepositoryMock.seeded()` 里只有他人发、PENDING、无承运方的 `REQ-SEED-4` 可接；
    /// 接受成功后它不再 pending → 再进 27 就是 `.loaded(route:, jobs: [])` → 30 空态（真实数据驱动，不硬编码）。
    private func loadCarryAvailable() async {
        carryAvailableState = .loading
        guard let page1 = PositiveInt(1), let size = PositiveInt(50) else {
            carryAvailableState = .failed
            return
        }
        do {
            let result = try await requests.fetchAvailableRequests(
                OrderQuery(relationship: .all, group: .pending, page: page1, pageSize: size)
            )
            // 双保险：仅 status PENDING 且尚未被接的请求才可接受（与 acceptRequest 的守卫一致）。
            let jobs = result.items
                .filter { $0.status == .pending && $0.carrierId == nil }
                .map { carryAvailableJob(for: $0) }
            carryAvailableState = .loaded(route: carryAvailableRoute, jobs: jobs)
        } catch {
            carryAvailableState = .failed
        }
    }

    /// T958：把 `acceptRequest` 返回的已接订单登记进订单仓储（`OrderRepositoryMock`），
    /// 让 29 进度页的 `updateStatus` 推进状态（accepted → pickedUp → inTransit → delivered）
    /// 与 `fetchOrderDetail` 都能在这个仓储里查到它。非 mock 仓储时不做任何事。
    private func registerAcceptedOrderForProgress(_ accepted: AcceptedOrder) {
        guard let mock = orders as? OrderRepositoryMock else { return }
        mock.seed(OrderSummary(
            orderId: accepted.orderId,
            requestId: accepted.orderId,
            status: accepted.status,
            hasCandidates: false,
            carrierId: accepted.carrierId,
            senderId: accepted.senderId,
            createdAt: Date(),
            suggestedPrice: nil
        ))
    }

    private func progressJob(for orderNumber: String) -> OrderProgressJob {
        let sample = OrderProgressSampleData.job(for: orderNumber)
        #if DEBUG
        let seededStatus: OrderStatus? = orderNumber == "GP-2614"
            ? UITestProgressStatus.requested
            : nil
        #else
        let seededStatus: OrderStatus? = nil
        #endif
        guard let latest = advancedStatusByOrder[orderNumber] ?? seededStatus,
              latest != sample.status else {
            return sample
        }
        return OrderProgressJob(
            orderNumber: sample.orderNumber,
            status: latest,
            pickup: sample.pickup,
            dropoff: sample.dropoff,
            parcel: sample.parcel,
            collectCash: sample.collectCash,
            senderName: sample.senderName,
            senderDetail: sample.senderDetail,
            senderPhone: sample.senderPhone,
            arrivalText: sample.arrivalText
        )
    }

    private func seedEditDrafts(for orderId: String) {
        let detail = OrderDetailSampleData.detail(for: orderId)
        sendPlace = SendPlaceDraft(pickup: detail.pickupLabel, dropoff: detail.dropoffLabel)
        sendParcel = SendParcelDraft(cargoName: detail.cargoName)
        sendTime = SendTimeDraft()
    }

    private func finishEdit(orderId: String) {
        path.removeAll { route in
            switch route {
            case .editParcel(let id), .editPlace(let id),
                 .editTime(let id), .editReview(let id):
                return id == orderId
            default:
                return false
            }
        }
    }

    private var visibleOrders: [OrdersListOrder] {
        OrdersListSampleData.orders(in: ordersSection)
            .filter { !cancelledIds.contains($0.id) }
    }

    private func timelineEvents(for orderId: String) -> [StatusHistoryEvent] {
        guard let order = OrdersListSampleData.allOrders.first(where: { $0.id == orderId }) else {
            return []
        }
        let status: OrderStatus = cancelledIds.contains(orderId)
            ? .cancelled
            : (advancedStatusByOrder[orderId] ?? order.status)
        if let from = cancelledFrom[orderId], let reason = cancelReasons[orderId] {
            return TimelineDemoHistory.events(
                for: status,
                orderId: orderId,
                cancelledFrom: from,
                cancelReason: reason
            )
        }
        return TimelineDemoHistory.events(for: status, orderId: orderId)
    }

    private var homeScreen: some View {
        ZStack {
            AppGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
            HomeContent(
                segment: segmentState,
                onSelectSegment: { selected in
                    segmentState = selected
                },
                carryContent: {
                    CarryOrderHomeContent(
                        draft: carryOrderDraft,
                        onSwap: {
                            let previousOrigin = carryOrderDraft.origin
                            let previousOriginPoint = carryOrderDraft.originPoint
                            carryOrderDraft.origin = carryOrderDraft.destination
                            carryOrderDraft.originPoint = carryOrderDraft.destinationPoint
                            carryOrderDraft.destination = previousOrigin
                            carryOrderDraft.destinationPoint = previousOriginPoint
                        },
                        onTapOrigin: { mapPickerTarget = .carryOrigin },
                        onTapDestination: { mapPickerTarget = .carryDestination },
                        onSelectDispatchMode: { mode in
                            carryOrderDraft.dispatchMode = mode
                        },
                        onNext: advanceToCarryOrderCapacity,
                        onSwitchToSend: { segmentState = .send },
                        onSavedRoutes: { path.append(.savedRoutes) },
                        onHistory: { path.append(.history) },
                        // T967：发布后「正在匹配订单」浮卡在场时收紧内容节奏，三行快捷区不被浮卡压住。
                        compactForMatchingCard: showsCarryMatchingCard
                    )
                },
                pickup: pickupAddress,
                dropoff: dropoffAddress,
                serviceMode: sendServiceMode,
                onTapPickup: { openAddressEdit(.pickup) },
                onTapDropoff: { openAddressEdit(.dropoff) },
                onPickupMap: { mapPickerTarget = .pickup },
                onDropoffMap: { mapPickerTarget = .dropoff },
                onSwap: {
                    let previousPickup = pickupAddress
                    pickupAddress = dropoffAddress
                    dropoffAddress = previousPickup
                },
                onSelectServiceMode: { mode in
                    sendServiceMode = mode
                },
                onNext: {
                    onSendEntry()
                    path.append(.sendParcel)
                }
            )
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                // T967：匹配浮卡在场时顶部间距 lg(16)→xs(4)，与内容收紧一起把快捷区三行抬到浮卡上方。
                .padding(.top, showsCarryMatchingCard ? AppSpacing.xs : AppSpacing.lg)
                .padding(.bottom, AppSpacing.xxl + AppSpacing.xxl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AppFooterBar { homeFooter }
                // T940：外层 MainTabView 的悬浮玻璃 TabBar 占位没传进 HomeView 的 safeAreaInset
                // （T936 实测 Next/提示与浮条同一 y 带被压住）→ footer 自让出浮条占用。
                .padding(.bottom, Self.glassTabBarClearance)
        }
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    /// T967：首页承运段「正在匹配订单」浮卡是否在场（= 底部 safeAreaInset 里那张 `CarryMatchingCard`）。
    /// 与 `homeFooter` 的显示条件同一判据；布局用它收紧内容，避免浮卡压住快捷区第三行「历史」。
    private var showsCarryMatchingCard: Bool {
        carryMatchingCardVisible && segmentState == .carry
    }

    /// T940：首页底栏要让给悬浮玻璃 TabBar 的底部空间 =
    /// `AppGlassTabBar.height`（68）+ `bottomInset`（18）+ 与浮条的间距 `AppSpacing.sm`（8）。
    /// 复用 `AppGlassTabBar` 既有常量（泛型类型用 `Int` 占位只为取静态常量）。
    static var glassTabBarClearance: CGFloat {
        AppGlassTabBar<Int>.height + AppGlassTabBar<Int>.bottomInset + AppSpacing.sm
    }

    /// T860：首页底部悬浮条（进行中小卡 / 承运匹配卡）。
    @ViewBuilder
    private var homeFooter: some View {
        if submittedOrderId != nil {
            inProgressCard
        }
        // T922（设计 04/05）：寄件段「下一步」+ 空态提示固定贴底（TabBar 上方），不再紧跟寄送方式。
        if segmentState == .send, submittedOrderId == nil {
            HomeSendFooter(
                pickup: pickupAddress,
                dropoff: dropoffAddress,
                onNext: {
                    onSendEntry()
                    path.append(.sendParcel)
                }
            )
        }
        if carryMatchingCardVisible, segmentState == .carry {
            CarryMatchingCard(draft: carryOrderDraft, onTap: { path.append(.carryAvailable) })
        }
    }

    /// 匹配悬浮卡（T697 拆层，T707 放大/可收窗）：状态标题 + 单号路线副行。
    @ViewBuilder
    private var inProgressCard: some View {
        let candidateCount: Int = {
            if case .candidates(let pool) = matchResult { return pool.count }
            return 0
        }()
        let hasCandidates = candidateCount > 0
        let titleText = hasCandidates
            ? HomeCopy.activeCandidates(count: candidateCount)
            : HomeCopy.activeWaiting
        let metaText: String? = {
            guard let orderId = submittedOrderId, !orderId.isEmpty else { return nil }
            let routeParts = [pickupAddress.name, dropoffAddress.name]
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let route = routeParts.joined(separator: " → ")
            return route.isEmpty
                ? orderId
                : HomeCopy.activeMeta(orderId: orderId, route: route)
        }()
        let fullLabel = metaText.map { "\(titleText) · \($0)" } ?? titleText

        if isMatchCardCollapsed {
            collapsedMatchCard(hasCandidates: hasCandidates, label: fullLabel)
        } else {
            expandedMatchCard(
                hasCandidates: hasCandidates,
                titleText: titleText,
                metaText: metaText,
                label: fullLabel
            )
            .scaleEffect(
                reduceMotion ? 1 : (matchCardEntranceOn ? 1 : Self.matchCardEnterScaleFrom),
                anchor: .bottom
            )
            .offset(y: reduceMotion ? 0 : (matchCardEntranceOn ? 0 : Self.matchCardEnterOffsetY))
            .opacity(matchCardEntranceOn ? 1 : 0)
            .scaleEffect(reduceMotion ? 1 : (matchCardBodyBreathing ? Self.matchCardBreathScaleTo : 1))
            .offset(x: matchCardDragX)
            .highPriorityGesture(matchCardDragGesture)
            .transition(expandedMatchCardTransition)
            .onAppear { matchCardDidAppear() }
        }
    }

    // MARK: - T714 M1 动效（T720 去框后：不再有 halo 描边层）

    private var expandedMatchCardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: Self.matchCardCollapseScale, anchor: .leading)
                .combined(with: .opacity),
            removal: .scale(scale: Self.matchCardCollapseScale, anchor: .leading)
                .combined(with: .opacity)
        )
    }

    private var collapsedMatchCardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: Self.matchCardCollapseScale, anchor: .leading)
                .combined(with: .opacity),
            removal: .opacity
        )
    }

    private func matchCardDidAppear() {
        if !matchCardHasEntered {
            matchCardHasEntered = true
            if reduceMotion {
                withAnimation(.easeInOut(duration: Self.matchCardCrossfadeDuration)) {
                    matchCardEntranceOn = true
                }
            } else {
                withAnimation(.spring(
                    response: Self.matchCardEnterResponse,
                    dampingFraction: Self.matchCardEnterDamping
                )) {
                    matchCardEntranceOn = true
                }
            }
        }
        guard !reduceMotion else { return }
        matchCardBodyBreathing = false
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: Self.matchCardBodyBreathPeriod).repeatForever(autoreverses: true)) {
                matchCardBodyBreathing = true
            }
        }
    }

    // MARK: - T707 悬浮卡两态（展开大卡 / 左侧小窗）

    private func matchCardIcon(hasCandidates: Bool) -> some View {
        Image(systemName: hasCandidates ? AppIcon.Field.checkmarkCircle : AppIcon.Field.clock)
            .font(AppFont.body)
            .foregroundStyle(AppColor.primary)
            .frame(width: AppTile.size, height: AppTile.size)
            .background(
                AppColor.tileFill,
                in: RoundedRectangle(cornerRadius: AppTile.radius, style: .continuous)
            )
            .accessibilityHidden(true)
    }

    private func expandedMatchCard(
        hasCandidates: Bool,
        titleText: String,
        metaText: String?,
        label: String
    ) -> some View {
        AppPlainButton(action: {
            path.append(.matches)
        }) {
            HStack(alignment: .top, spacing: AppSpacing.md) {
                matchCardIcon(hasCandidates: hasCandidates)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(titleText)
                        .font(AppFont.body.weight(.semibold))
                        .foregroundStyle(AppColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let metaText {
                        Text(metaText)
                            .font(AppFont.subheadline)
                            .foregroundStyle(AppColor.textSecondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                    }
                }

                Spacer(minLength: AppSpacing.xs)

                Image(systemName: AppIcon.Nav.forward)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: AppTouchTarget.minimum, alignment: .leading)
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, AppSpacing.lg)
            .background(AppColor.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
            .shadow(
                color: AppShadow.mdColor,
                radius: expandedMatchCardShadowRadius,
                x: 0,
                y: AppShadow.mdOffsetY
            )
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
        }
        .padding(.bottom, AppSpacing.sm)
        .accessibilityLabel(label)
    }

    private func collapsedMatchCard(hasCandidates: Bool, label: String) -> some View {
        AppPlainButton(action: { expandMatchCard() }) {
            HStack(spacing: AppSpacing.xs) {
                matchCardIcon(hasCandidates: hasCandidates)

                Image(systemName: AppIcon.Nav.forward)
                    .font(AppFont.caption)
                    .foregroundStyle(AppColor.textDisabled)
                    .accessibilityHidden(true)
            }
            .frame(minWidth: AppTouchTarget.minimum, minHeight: AppTouchTarget.minimum)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.sm)
            .background(AppColor.surface)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
            .shadow(
                color: AppShadow.mdColor,
                radius: AppShadow.mdRadius,
                x: 0,
                y: AppShadow.mdOffsetY
            )
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
        }
        .padding(.bottom, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(label)
        .transition(collapsedMatchCardTransition)
    }

    private var matchCardDragGesture: some Gesture {
        DragGesture(minimumDistance: Self.matchCardDragMinimum)
            .onChanged { value in
                matchCardDragX = min(0, value.translation.width)
            }
            .onEnded { value in
                if value.translation.width <= -Self.matchCardCollapseThreshold {
                    collapseMatchCard()
                } else {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                        matchCardDragX = 0
                    }
                }
            }
    }

    private func collapseMatchCard() {
        if reduceMotion {
            withAnimation(.easeInOut(duration: Self.matchCardCrossfadeDuration)) {
                isMatchCardCollapsed = true
                matchCardDragX = 0
            }
            return
        }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            isMatchCardCollapsed = true
            matchCardDragX = 0
        }
    }

    private func expandMatchCard() {
        if reduceMotion {
            withAnimation(.easeInOut(duration: Self.matchCardCrossfadeDuration)) {
                isMatchCardCollapsed = false
                matchCardDragX = 0
            }
            return
        }
        matchCardShadowBloom = 1
        withAnimation(.easeOut(duration: Self.matchCardBloomDuration)) {
            matchCardShadowBloom = 0
        }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
            isMatchCardCollapsed = false
            matchCardDragX = 0
        }
    }

    private var expandedMatchCardShadowRadius: CGFloat {
        guard !reduceMotion else { return AppShadow.mdRadius }
        let breath: CGFloat = matchCardBodyBreathing ? Self.matchCardShadowBreathDelta : 0
        let bloom: CGFloat = CGFloat(matchCardShadowBloom) * Self.matchCardShadowBloomDelta
        return AppShadow.mdRadius + breath + bloom
    }

    // MARK: T714 M1 动效参数（照 T711 README §3.1，全部具名）

    private static var matchCardEnterScaleFrom: CGFloat { 0.94 }
    private static var matchCardEnterOffsetY: CGFloat { 18 }
    private static var matchCardEnterResponse: Double { 0.48 }
    private static var matchCardEnterDamping: Double { 0.80 }
    private static var matchCardBreathScaleTo: CGFloat { 1.012 }
    private static var matchCardBodyBreathPeriod: Double { 1.6 }
    private static var matchCardShadowBreathDelta: CGFloat { 4 }
    private static var matchCardShadowBloomDelta: CGFloat { 6 }
    private static var matchCardBloomDuration: Double { 0.24 }
    private static var matchCardCrossfadeDuration: Double { 0.2 }

    private static var matchCardCollapseThreshold: CGFloat { AppSpacing.xxl * 2 }

    private static var matchCardDragMinimum: CGFloat { AppSpacing.lg }

    private static var matchCardCollapseScale: CGFloat { 0.55 }



    @ViewBuilder
    private func destination(for route: HomeRoute) -> some View {
        switch route {
        case .sendParcel:
            SendParcelView(
                initial: sendParcel
            ) { draft in
                sendParcel = draft
                path.append(.sendTime)
            }
        case .sendTime:
            SendTimeView(initial: sendTime) { draft in
                sendTime = draft
                path.append(.sendReview)
            }
        case .sendReview:
            SendReviewView(
                draft: reviewDraft(),
                isSubmitting: isSubmittingOrder,
                titleDisplayMode: .inline,
                onAmountChange: { amountRM in
                    userOfferedPrice = SendReviewAmount.offeredPriceMoney(amountRM)
                }
            ) {
                submitSendRequest()
            }
            .modifier(HidesTabBarOnPush())

        case .editParcel(let orderId):
            SendParcelView(
                initial: SendParcelDraft(
                    cargoName: OrderDetailSampleData.detail(for: orderId).cargoName
                )
            ) { draft in
                sendParcel = draft
                path.append(.editPlace(orderId: orderId))
            }
            .id(orderId)
        case .editPlace(let orderId):
            SendPlaceView(
                initial: SendPlaceDraft(
                    pickup: OrderDetailSampleData.detail(for: orderId).pickupLabel,
                    dropoff: OrderDetailSampleData.detail(for: orderId).dropoffLabel
                ),
                locationProvider: locationProvider
            ) { draft in
                sendPlace = draft
                path.append(.editTime(orderId: orderId))
            }
            .id(orderId)
        case .editTime(let orderId):
            SendTimeView(initial: sendTime) { draft in
                sendTime = draft
                path.append(.editReview(orderId: orderId))
            }
        case .editReview(let orderId):
            SendReviewView(
                draft: editReviewDraft(),
                mode: .edit
            ) {
                finishEdit(orderId: orderId)
            }

        case .carryAvailable:
            // T958：数据驱动（`loadCarryAvailable`）—— 列表来自 `requests.fetchAvailableRequests`，
            // 顶部路线来自刚发布的 `carryOrderDraft`；接完所有可接任务后 jobs 为空 → 30 空态。
            CarryAvailableView(
                state: carryAvailableState,
                onRetry: { Task { await loadCarryAvailable() } },
                onChangeRoute: {
                    segmentState = .carry
                    path.removeAll()
                },
                onSelectJob: { id in
                    acceptState = .idle
                    acceptingRequestId = nil
                    path.append(.carryTaskDetail(id))
                }
            )
            .task { await loadCarryAvailable() }
        case .carryTaskDetail(let requestId):
            TaskDetailView(
                task: TaskDetailSampleData.task(for: requestId),
                state: acceptState,
                isActionAvailable: true,
                onAccept: { confirmAccept(requestId: requestId) },
                onRetry: { retryAccept() },
                onBackToJobs: { path.removeAll() }
            )
        case .carryOrderProgress(let orderNumber):
            OrderProgressView(
                job: progressJob(for: orderNumber),
                isActionAvailable: !isAdvancing,
                onAdvance: { confirmAdvance(orderNumber: orderNumber, to: $0) },
                onInvalidAdvance: {
                    Task { await refreshAdvancedStatus(orderNumber: orderNumber) }
                },
                onCall: { phone in
                    #if os(iOS)
                    if let url = URL(string: "tel://\(phone)") {
                        UIApplication.shared.open(url)
                    }
                    #endif
                },
                errorMessage: advanceError
            )
        case .orderDetail(let id):
            OrderDetailView(
                detail: detail(for: id),
                orders: orders,
                onViewTimeline: { path.append(.orderTimeline(id)) },
                onCancel: { cancellingOrderId = CancelTarget(orderId: id) },
                onCallCarrier: { phone in
                    #if os(iOS)
                    if let url = URL(string: "tel://\(phone)") {
                        UIApplication.shared.open(url)
                    }
                    #endif
                },
                onViewMatches: { path.append(.orderMatches(orderId: id)) },
                onEdit: {
                    seedEditDrafts(for: id)
                    path.append(.editParcel(orderId: id))
                }
            )
        case .orderTimeline(let id):
            TimelineView(
                orderId: id,
                events: timelineEvents(for: id)
            )

        case .matches:
            MatchesView(
                result: matchResult,
                pickupName: nonEmpty(pickupAddress.name),
                dropoffName: nonEmpty(dropoffAddress.name),
                isLoading: isLoadingMatches,
                onRefresh: { await loadMatches(showSkeleton: false) },
                onRequest: { carrierId in
                    path.append(.candidateDetail(carrierId: carrierId))
                },
                onRetry: {
                    Task { await loadMatches(showSkeleton: false) }
                }
            )
        case .orderMatches(let orderId):
            let detail = OrderDetailSampleData.detail(for: orderId)
            MatchesView(
                result: matchResult,
                pickupName: nonEmpty(detail.pickupLabel),
                dropoffName: nonEmpty(detail.dropoffLabel),
                isLoading: isLoadingMatches,
                onRefresh: {
                    await loadMatches(requestId: orderId, showSkeleton: false)
                },
                onRequest: { carrierId in
                    path.append(.candidateDetail(carrierId: carrierId))
                },
                onRetry: {
                    Task { await loadMatches(requestId: orderId, showSkeleton: false) }
                }
            )

        case .candidateDetail(let carrierId):
            if let candidate = candidate(withCarrierId: carrierId) {
                CandidateDetailView(
                    candidate: candidate,
                    context: candidateContext(),
                    onRequest: {
                        path.removeAll()
                    },
                    showsRequestButton: false
                )
            } else {
                EmptyView()
            }

        case .carryOrderCapacity:
            CarryOrderStep1View(initial: carryOrderDraft) { draft in
                carryOrderDraft = draft
                path.append(.carryOrderTime)
            }
        case .carryOrderTime:
            CarryOrderStep2View(initial: carryOrderDraft) { draft in
                carryOrderDraft = draft
                path.append(.carryOrderContact)
            }
        case .carryOrderContact:
            CarryOrderContactView(initial: carryOrderDraft) { draft in
                carryOrderDraft = draft
                path.append(.carryOrderReview)
            }
        case .carryOrderReview:
            CarryOrderStep3View(
                draft: carryOrderDraft,
                isPublishing: isPublishingCarryOrder,
                onAmountChange: { amount in
                    carryOrderDraft.offeredPriceRM = amount
                },
                onSubmit: {
                    publishCarryOrder()
                }
            )

        case .allOrders:
            allOrdersView
        case .savedRoutes:
            SavedRoutesLoader(repository: routes)
                // T938：Home 栈 destination 层显式发浮条隐藏偏好（T931 实测：只挂在
                // SavedRoutesView 内部时该路径偏好未传到 MainTabView）。子页内仍保留同名 modifier。
                .modifier(HidesTabBarOnPush())
        case .history:
            HistoryView(orders: OrdersListSampleData.orders(in: .completed))
                // T938：同上 —— Home 栈推入的历史页也要收起悬浮玻璃浮条。
                .modifier(HidesTabBarOnPush())
        }
    }

    private var allOrdersView: some View {
        AppScreen(
            title: OrdersListCopy.title,
            subtitle: OrdersListCopy.countSubtitle(
                visibleOrders.count
            )
        ) {
            OrdersListContent(
                section: ordersSection,
                orders: visibleOrders,
                onSelectSection: { ordersSection = $0 },
                onSelectOrder: { id in path.append(.orderDetail(id)) }
            )
        }
    }

    // MARK: - 匹配数据（T346 / T464 接真数据源）

    private var effectiveMatchRequestId: String {
        if !matchRequestId.isEmpty { return matchRequestId }
        let hasDraft = !pickupAddress.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !dropoffAddress.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasDraft ? "REQ-SEED-2" : "REQ-SEED-1"
    }

    /// 查一次匹配（T464）。
    @discardableResult
    private func loadMatches(requestId: String? = nil, showSkeleton: Bool) async -> Bool {
        if showSkeleton { isLoadingMatches = true }
        defer { if showSkeleton { isLoadingMatches = false } }

        let targetId = requestId ?? effectiveMatchRequestId
        do {
            let result = try await routes.matchCandidates(requestId: targetId)
            matchResult = result
            hasLoadedMatches = true
            return true
        } catch {
            showMatchRefreshFailed = true
            return false
        }
    }

    private func candidate(withCarrierId id: String) -> MatchCandidate? {
        guard case .candidates(let pool) = matchResult else { return nil }
        return pool.first { $0.carrierId == id }
    }

    private func candidateContext() -> CandidateDetailContext {
        CandidateDetailContext(
            pickupName: nonEmpty(pickupAddress.name),
            tripDistance: nil,
            yourWindow: nil,
            carrierRun: nil
        )
    }

    private func nonEmpty(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Carrier 三步下单发布（T832 · 复用既有 publishRoute）

    private func advanceToCarryOrderCapacity() {
        guard carryOrderDraft.isHomeValid else { return }
        path.append(.carryOrderCapacity)
    }

    /// 新草稿 → 既有发布契约 `RouteDraft` 的适配（纯函数，便于单测）。
    func makeCarryOrderRouteDraft(from draft: CarryOrderDraft) -> RouteDraft? {
        guard draft.isReadyToPublish,
              let origin = draft.originPoint,
              let destination = draft.destinationPoint else { return nil }

        let departure: Date
        let window: DateInterval
        switch draft.timeMode {
        case .exact:
            guard let exact = draft.exact else { return nil }
            departure = exact
            window = DateInterval(start: exact, duration: 3600)
        case .window:
            guard let earliest = draft.earliest, let latest = draft.latest, latest > earliest else { return nil }
            departure = earliest
            window = DateInterval(start: earliest, end: latest)
        }

        guard let capacity = draft.capacity,
              let liters = Self.carryOrderCapacityLiters(capacity) else { return nil }

        let restrictions = draft.restrictions.selected.compactMap { item -> String? in
            switch item {
            case .smallCargo: return "SMALL_CARGO"
            case .coldChain: return "COLD_CHAIN"
            case .noFragile: return "NO_FRAGILE"
            case .other, .noLimit: return nil
            }
        }

        return RouteDraft(
            origin: origin,
            destination: destination,
            departureTime: departure,
            arrivalWindow: window,
            transportMode: Self.carryOrderTransportMode(draft.vehicleType),
            capacityLiters: liters,
            restrictions: restrictions
        )
    }

    private static func carryOrderTransportMode(_ type: CarryOrderVehicleType?) -> TransportMode {
        switch type {
        case .motorcycle: return .motorcycle
        case .sedan: return .car
        case .walking: return .walking
        case .cycling: return .bicycle
        default: return .van
        }
    }

    private static func carryOrderCapacityLiters(_ option: CarryOrderCapacityOption) -> PositiveInt? {
        switch option {
        case .under1kg: return PositiveInt(1)
        case .kg5: return PositiveInt(5)
        case .kg20: return PositiveInt(20)
        case .custom:
            guard let kilograms = option.customKilograms else { return nil }
            let roundedUp = Int(kilograms.rounded(.up))
            return PositiveInt(max(1, roundedUp))
        }
    }

    private func publishCarryOrder() {
        guard !isPublishingCarryOrder, !carryOrderPublished else { return }
        guard let routeDraft = makeCarryOrderRouteDraft(from: carryOrderDraft) else {
            carryPublishErrorMessage = L10n.text("carry.order.publishFailed")
            showsCarryPublishError = true
            return
        }

        isPublishingCarryOrder = true
        carryPublishErrorMessage = nil
        Task {
            do {
                _ = try await routes.publishRoute(routeDraft)
                isPublishingCarryOrder = false
                carryOrderPublished = true
            } catch {
                isPublishingCarryOrder = false
                carryPublishErrorMessage = L10n.text("carry.order.publishFailed")
                showsCarryPublishError = true
            }
        }
    }

    // MARK: - 建单提交（T739）

    private func buildRequestDraft() -> Result<RequestDraft, SendRequestValidationError> {
        Self.makeRequestDraft(
            parcel: sendParcel,
            pickup: pickupAddress,
            dropoff: dropoffAddress,
            time: sendTime,
            offeredPrice: userOfferedPrice
        )
    }

    /// 纯装配（internal static，便于单测直接断言映射）。
    static func makeRequestDraft(
        parcel: SendParcelDraft,
        pickup: HomeSendAddress,
        dropoff: HomeSendAddress,
        time: SendTimeDraft,
        offeredPrice: Money?
    ) -> Result<RequestDraft, SendRequestValidationError> {
        let typedName = parcel.parcelName.trimmingCharacters(in: .whitespacesAndNewlines)
        let parcelName = L10n.text(parcel.kind.titleKey)
        guard Self.isValidParcelName(parcelName) else {
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
        }

        let otherNote: String?
        if parcel.kind == .other {
            guard Self.isValidOtherNote(typedName) else {
                return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
            }
            otherNote = typedName
        } else {
            otherNote = nil
        }

        // T971：重量与 Step1 同口径（`ParcelValidation.positiveKilograms`：trim → 十进制字面量 → Double → isFinite → >0 且 ≤500 kg）。
        // 域契约 `RequestDraft.weightKg: PositiveInt` 只收整数 kg → 跟随 Carrier 先例（`carryOrderCapacityLiters`）向上取整：
        // 1.0→1、0.5→1、1.5→2、2.5→3、3.0→3；非法（0/负/非数字/超上限）仍 failure 原提示，不动 Domain/Data。
        guard let kilograms = ParcelValidation.positiveKilograms(parcel.weightText) else {
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
        }
        let roundedUpKilograms = Int(kilograms.rounded(.up))
        guard let weightKg = PositiveInt(max(1, roundedUpKilograms)) else {
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
        }

        let dims = parcel.dimensions
        guard let length = Int(dims.length.trimmingCharacters(in: .whitespaces)),
              let width = Int(dims.width.trimmingCharacters(in: .whitespaces)),
              let height = Int(dims.height.trimmingCharacters(in: .whitespaces)),
              let dimensions = PackageDimensions(length: length, width: width, height: height) else {
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitIncomplete")))
        }

        guard let pickupPoint = pickup.coordinate,
              let dropoffPoint = dropoff.coordinate else {
            return .failure(SendRequestValidationError(message: L10n.text("send.review.submitNeedMapPin")))
        }

        return .success(
            RequestDraft(
                parcelName: parcelName,
                parcelType: Self.parcelType(for: parcel.kind),
                weightKg: weightKg,
                dimensions: dimensions,
                pickup: pickupPoint,
                destination: dropoffPoint,
                expectedPickupWindow: expectedPickupWindow(from: time),
                userOfferedPrice: offeredPrice,
                otherNote: otherNote
            )
        )
    }

    /// 客户端品类 → 服务端 `parcelType` 的**显式映射表**（T743）。
    static func parcelType(for kind: ParcelKind) -> String {
        switch kind {
        case .documents: return "DOCUMENT"
        case .parcel, .box, .fragile, .other: return "GENERAL"
        }
    }

    /// 「其他」说明的长度上限（`docs/backend/10-data-dictionary.md` §6.1：≤500 字符）。
    static let maxOtherNoteLength = 500

    /// 包裹名称的长度上限（`docs/backend/02-delivery-create.md`：`parcelName` trim 后 1–80）。
    static let maxParcelNameLength = 80

    /// `parcelName` 是否合法：trim 后 1...80。
    static func isValidParcelName(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count <= maxParcelNameLength
    }

    /// 「其他」说明是否合法：trim 后 1...500。
    static func isValidOtherNote(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count <= maxOtherNoteLength
    }

    /// B3 时间草稿 → 期望取件窗口（纯函数，同口径可单测）。
    static func expectedPickupWindow(from time: SendTimeDraft) -> DateInterval {
        switch time.mode {
        case .exact:
            return DateInterval(start: time.exact, duration: 3600)
        case .window:
            if time.latest > time.earliest {
                return DateInterval(start: time.earliest, end: time.latest)
            }
            return DateInterval(start: time.earliest, duration: 3600)
        }
    }

    private func submitSendRequest() {
        guard !isSubmittingOrder else { return }

        let draft: RequestDraft
        switch buildRequestDraft() {
        case .success(let value):
            draft = value
        case .failure(let validation):
            submitErrorMessage = validation.message
            showsSubmitError = true
            return
        }

        isSubmittingOrder = true
        Task {
            defer { isSubmittingOrder = false }
            do {
                let summary = try await requests.createRequest(draft)
                submittedOrderId = summary.orderId
            } catch let error as AppError {
                submitErrorMessage = Self.submitFailureMessage(for: error)
                showsSubmitError = true
            } catch {
                submitErrorMessage = L10n.text("send.review.submitFailed")
                showsSubmitError = true
            }
        }
    }

    private static func submitFailureMessage(for error: AppError) -> String {
        switch error {
        case .dependencyUnavailable:
            return L10n.text("send.review.submitOffline")
        case .unauthenticated:
            return L10n.text("send.review.submitNeedSignIn")
        default:
            return L10n.text("send.review.submitFailed")
        }
    }

    // MARK: - 复核页数据（T733 接线）

    private static let sampleRecommendedAmountRM = 20

    private func reviewDraft() -> SendReviewDraft {
        var route: [SendReviewItem] = []
        if let name = nonEmpty(pickupAddress.name) {
            route.append(.init(
                id: "pickup",
                label: L10n.text("send.review.pickup"),
                value: name,
                icon: AppIcon.Field.pickup,
                detail: nonEmpty(pickupAddress.region)
            ))
        }
        if let name = nonEmpty(dropoffAddress.name) {
            route.append(.init(
                id: "dropoff",
                label: L10n.text("send.review.dropoff"),
                value: name,
                icon: AppIcon.Field.dropoff,
                detail: nonEmpty(dropoffAddress.region)
            ))
        }

        return SendReviewDraft(
            route: route,
            when: [pickupTimeItem()],
            cargo: parcelCargoItems(),
            senderContact: pickupAddress.contactLine,
            recipientContact: dropoffAddress.contactLine,
            serviceMode: sendServiceMode,
            quantity: sendParcel.quantity,
            note: sendParcel.note,
            recommendedAmount: Self.sampleRecommendedAmountRM
        )
    }

    private func editReviewDraft() -> SendReviewDraft {
        var route: [SendReviewItem] = []
        if let pickup = nonEmpty(sendPlace.pickup) {
            route.append(.init(
                id: "pickup",
                label: L10n.text("send.review.pickup"),
                value: pickup,
                icon: AppIcon.Field.pickup
            ))
        }
        if let dropoff = nonEmpty(sendPlace.dropoff) {
            route.append(.init(
                id: "dropoff",
                label: L10n.text("send.review.dropoff"),
                value: dropoff,
                icon: AppIcon.Field.dropoff
            ))
        }

        return SendReviewDraft(
            route: route,
            when: [pickupTimeItem()],
            cargo: parcelCargoItems(),
            quantity: sendParcel.quantity,
            note: sendParcel.note
        )
    }

    private func pickupTimeItem() -> SendReviewItem {
        // T959：与 08 Time 的 AppDatePicker 同一 locale-aware formatter（AppDateTimeText），
        // 修掉 zh 下「12 12月 2026, 15:00」混排；设计格式 `2026 年 12 月 12 日，15:00`。
        let value: String
        switch sendTime.mode {
        case .exact:
            value = AppDateTimeText.string(from: sendTime.exact)
        case .window:
            value = "\(AppDateTimeText.string(from: sendTime.earliest)) – \(AppDateTimeText.string(from: sendTime.latest))"
        }
        return .init(
            id: "pickupTime",
            label: L10n.text("send.review.pickup"),
            value: value,
            icon: AppIcon.Field.clock
        )
    }

    private func parcelCargoItems() -> [SendReviewItem] {
        var parts: [String] = [L10n.text(sendParcel.kind.titleKey)]
        if let size = sizeLabel(for: sendParcel.dimensions) {
            parts.append(size)
        }
        let weight = sendParcel.weightText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !weight.isEmpty {
            parts.append("\(weight) kg")
        }
        return [.init(
            id: "item",
            label: L10n.text("send.review.item"),
            value: parts.joined(separator: " · "),
            icon: AppIcon.Field.parcel
        )]
    }

    private func sizeLabel(for dimensions: ParcelDimensions) -> String? {
        guard let parsed = dimensions.parsed else { return nil }
        for preset in ParcelSizePreset.allCases {
            if let dims = preset.dimensions,
               dims.length == String(parsed.length),
               dims.width == String(parsed.width),
               dims.height == String(parsed.height) {
                return preset.shortLabel
            }
        }
        return "Custom"
    }
}

// MARK: - Previews

#Preview("Home · Send") {
    HomeView()
}

/// 已保存路线页的取数外壳（T479/T492）。
struct SavedRoutesLoader: View {
    let repository: any RouteRepository

    private enum LoadState {
        case loading
        case loaded([RouteSummary])
        case failed
    }

    init(repository: any RouteRepository) {
        self.repository = repository
    }

    @State private var state: LoadState = .loading
    @State private var attempt = 0

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
            case .loaded(let routes):
                SavedRoutesView(routes: routes)
            case .failed:
                EmptyStateView(
                    variant: .routeFailure,
                    title: HomeCopy.errorTitle,
                    message: HomeCopy.errorMessage,
                    primaryAction: EmptyAction(
                        title: HomeCopy.errorRetry,
                        handler: { attempt += 1 }
                    )
                )
            }
        }
        .task(id: attempt) {
            do {
                state = .loaded(try await repository.fetchMyRoutes())
            } catch {
                state = .failed
            }
        }
    }
}

// MARK: - UI 自动化进度态接缝（T591）

#if DEBUG
/// DEBUG-only 启动参数：`-uitest-progress-status accepted|pickedUp|inTransit` （或环境变量 `ONWAY_UITEST_PROGRESS_STATUS`）。…
enum UITestProgressStatus {
    static let argument = "-uitest-progress-status"
    static let environmentKey = "ONWAY_UITEST_PROGRESS_STATUS"

    static var requested: OrderStatus? {
        let raw = ProcessInfo.processInfo.environment[environmentKey]
            ?? valueAfterArgument
        guard let raw else { return nil }
        switch raw.lowercased() {
        case "accepted": return .accepted
        case "pickedup", "picked_up": return .pickedUp
        case "intransit", "in_transit": return .inTransit
        default: return nil
        }
    }

    private static var valueAfterArgument: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: argument) else { return nil }
        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else { return nil }
        return arguments[valueIndex]
    }
}
#endif

// MARK: - 推入页隐藏 TabBar（T747）

/// 推入页隐藏底部 TabBar（定稿「推入页无底栏」）。
struct HidesTabBarOnPush: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        // T868：除了隐藏系统栏（旧 TabView 时代），还给 `MainTabView` 的悬浮玻璃栏发偏好信号
        // —— 自绘 `AppGlassTabBar` 不受 `.toolbar(.hidden, for: .tabBar)` 管，只能靠这个。
        content.toolbar(.hidden, for: .tabBar)
            .preference(key: AppTabBarHiddenKey.self, value: true)
        #else
        content
        #endif
    }
}
