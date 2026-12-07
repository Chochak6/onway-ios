import SwiftUI

/// 组件画廊：把 iOS 26 原生控件与玻璃效果集中展示，用于确认整体视觉方向。
/// 原则：一切使用系统原生控件，不自绘按钮/输入框/开关/导航栏。
struct GalleryScreen: View {
    // 说明：当前构建沙箱内 SwiftUI 的 @State 宏（swift-plugin-server）无法运行，
    // 因此静态预览统一用 .constant() 绑定。设计预览不需要真实交互状态。
    private var searchText: Binding<String> { .constant("") }
    private var pickerValue: Binding<String> { .constant("Small") }
    private var toggleOn: Binding<Bool> { .constant(true) }
    private var dateValue: Binding<Date> { .constant(Date()) }
    private var sliderValue: Binding<Double> { .constant(0.4) }

    private let bodyClasses = ["Motorcycle", "Car", "Small", "4-Wheel", "Mini Van", "Van"]

    var body: some View {
        NavigationStack {
            List {
                glassCardSection
                nativeControlsSection
                formSection
                buttonsSection
                statusSection
                emptyStateSection
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(GlassBackdrop())
            .navigationTitle("Gallery")
            .searchable(text: searchText, prompt: "Search components")
            .refreshable {
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    // MARK: - 玻璃卡片

    private var glassCardSection: some View {
        Section {
            // 单个玻璃卡片：真实背景采样 + 边缘高光
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Cold Van · WQK 8184")
                        .font(.headline)
                    Spacer()
                    Text("RM 189")
                        .font(.title3)
                        .monospacedDigit()
                }
                Text("18 min away · 96% match")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            // 多个玻璃元素共享形变：GlassEffectContainer
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Label("Side", systemImage: "door.left.hand.open")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                    Label("Cold", systemImage: "snowflake")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular.tint(.cyan), in: .capsule)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)

            // 更透明的玻璃
            Text("Clear glass surface")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .glassEffect(.clear, in: .rect(cornerRadius: 20))
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        } header: {
            Text("Liquid Glass")
        }
    }

    // MARK: - 原生控件

    private var nativeControlsSection: some View {
        Section {
            TextField("Email address", text: .constant("name@example.com"))
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)

            SecureField("Password", text: .constant("password"))

            Picker("Vehicle class", selection: pickerValue) {
                ForEach(bodyClasses, id: \.self) { Text($0) }
            }

            Toggle("Notifications", isOn: toggleOn)

            DatePicker("Schedule pickup", selection: dateValue, displayedComponents: [.date, .hourAndMinute])

            Slider(value: sliderValue)
        } header: {
            Text("Native Controls")
        }
    }

    // MARK: - Form

    private var formSection: some View {
        Section {
            Form {
                Section("Parcel") {
                    TextField("Weight", text: .constant("2.5 kg"))
                    Picker("Service", selection: pickerValue) {
                        Text("Express").tag("Small")
                        Text("Same Day").tag("4-Wheel")
                    }
                }
            }
            .frame(height: 200)
            .listRowInsets(EdgeInsets())
        } header: {
            Text("Form + Section")
        }
    }

    // MARK: - 玻璃按钮

    private var buttonsSection: some View {
        Section {
            Button("Glass") { }
                .buttonStyle(.glass)
                .frame(maxWidth: .infinity)

            Button("Confirm carrier") { }
                .buttonStyle(.glassProminent)
                .frame(maxWidth: .infinity)
                .tint(.accentColor)

            HStack(spacing: 12) {
                Button("Back") { }
                    .buttonStyle(.glass)
                Button("Confirm") { }
                    .buttonStyle(.glassProminent)
            }
        } header: {
            Text("Glass Buttons")
        }
    }

    // MARK: - 状态胶囊

    private var statusSection: some View {
        Section {
            HStack(spacing: 8) {
                statusChip("Pending", tint: .secondary)
                statusChip("In transit", tint: .orange)
                statusChip("Delivered", tint: .green)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            Text("Status Chips")
        }
    }

    private func statusChip(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .glassEffect(.regular.tint(tint.opacity(0.25)), in: .capsule)
    }

    // MARK: - 空态

    private var emptyStateSection: some View {
        Section {
            ContentUnavailableView {
                Label("No orders yet", systemImage: "shippingbox")
            } description: {
                Text("Orders you send or carry will appear here.")
            } actions: {
                Button("Create a request") { }
                    .buttonStyle(.glassProminent)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            Text("Empty State")
        }
    }
}

struct ScreensIndex: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Login", destination: LoginScreen())
                NavigationLink("Send request", destination: SendRequestScreen())
                NavigationLink("Matching results", destination: MatchingResultsScreen())
                NavigationLink("Order list", destination: OrderListScreen())
                NavigationLink("Empty states", destination: EmptyStatesScreen())
                NavigationLink("Form components", destination: FormComponentsScreen())
            }
            .navigationTitle("Screens")
        }
    }
}
