import SwiftUI

/// 寄件请求表单 — 结构照报告 p113，视觉用 iOS 26 原生 Form + Section + 玻璃卡片。
/// 车辆规格区、地址区用玻璃承载；输入一律原生控件。
struct SendRequestScreen: View {
    private var weight: Binding<String> { .constant("2.5 kg") }
    private var note: Binding<String> { .constant("") }
    private var service: Binding<String> { .constant("Express") }
    private var temperature: Binding<String> { .constant("Cold") }
    private var access: Binding<String> { .constant("Side") }
    private var isFragile: Binding<Bool> { .constant(false) }
    private var pickupDate: Binding<Date> { .constant(Date()) }

    private let services = ["Express", "Same Day", "Scheduled"]
    private let temperatures = ["Cold", "Frozen", "Ambient"]
    private let accesses = ["Side", "Tail"]

    var body: some View {
        NavigationStack {
            Form {
                // 车辆规格：玻璃卡片
                Section {
                    vehicleSpecCard
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("Parcel") {
                    TextField("Weight", text: weight)
                        .keyboardType(.decimalPad)
                    Picker("Service", selection: service) {
                        ForEach(services, id: \.self) { Text($0) }
                    }
                    Toggle("Fragile item", isOn: isFragile)
                }

                Section("Routing") {
                    // P / D 地址行：玻璃承载，内部是原生可点行
                    addressRow(letter: "P", tint: .primary,
                               title: "Subang Jaya",
                               subtitle: "Pickup · Today 15:30")
                    addressRow(letter: "D", tint: .orange,
                               title: "Kuala Lumpur",
                               subtitle: "Tap to enter unloading address")
                }

                Section("Capacity & handling") {
                    Picker("Access", selection: access) {
                        ForEach(accesses, id: \.self) { Text($0) }
                    }
                    .pickerStyle(.segmented)

                    Picker("Temperature", selection: temperature) {
                        ForEach(temperatures, id: \.self) { Text($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Schedule") {
                    DatePicker("Pickup time", selection: pickupDate,
                               displayedComponents: [.date, .hourAndMinute])
                }

                Section {
                    Button { } label: {
                        Text("Review request").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(GlassBackdrop())
            .navigationTitle("New Request")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - 车辆规格玻璃卡

    private var vehicleSpecCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "truck.box")
                    .font(.system(.title2))
                    .symbolRenderingMode(.hierarchical)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cold Van 4.2m")
                        .font(.headline)
                    Text("Small · 3.8m · Cold")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            // 三栏指标：AX 大字号下自动换行
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    specColumn("Length", "3.8-4.3m")
                    Divider().frame(height: 28)
                    specColumn("Load", "1.5-2.0t")
                    Divider().frame(height: 28)
                    specColumn("Volume", "12.3-19.8m³")
                }
                VStack(alignment: .leading, spacing: 10) {
                    specColumn("Length", "3.8-4.3m")
                    specColumn("Load", "1.5-2.0t")
                    specColumn("Volume", "12.3-19.8m³")
                }
            }

            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Label("Side", systemImage: "door.left.hand.open")
                        .labelStyle(.titleAndIcon)
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .glassEffect(.regular.tint(.primary.opacity(0.18)), in: .capsule)
                    Label("Cold", systemImage: "snowflake")
                        .labelStyle(.titleAndIcon)
                        .font(.caption)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .glassEffect(.regular.tint(.cyan), in: .capsule)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private func specColumn(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - P/D 地址行

    private func addressRow(letter: String, tint: Color,
                            title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Text(letter)
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(tint == .primary ? Color.accentColor : tint, in: .circle)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}
