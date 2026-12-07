import SwiftUI

/// 表单控件集合 — 全部使用系统原生控件，验证 iOS 26 原生观感。
struct FormComponentsScreen: View {
    private let bodyClasses = ["Motorcycle", "Car", "Small", "4-Wheel", "Mini Van",
                               "Van", "Medium", "Large", "Iveco", "Micro Cargo"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Text input") {
                    TextField("Email address", text: .constant("name@example.com"))
                        .textContentType(.emailAddress)
                    SecureField("Password", text: .constant("password"))
                    TextField("Weight", text: .constant("2.5 kg"))
                        .keyboardType(.decimalPad)
                }

                Section("Selection") {
                    Picker("Vehicle class", selection: .constant("Small")) {
                        ForEach(bodyClasses, id: \.self) { Text($0) }
                    }
                    Picker("Service type", selection: .constant("Express")) {
                        Text("Express").tag("Express")
                        Text("Same Day").tag("Same Day")
                        Text("Scheduled").tag("Scheduled")
                    }
                    .pickerStyle(.segmented)
                }

                Section("Toggles & dates") {
                    Toggle("Fragile item", isOn: .constant(true))
                    Toggle("Notifications", isOn: .constant(false))
                        .tint(.accentColor)
                    DatePicker("Pickup time", selection: .constant(Date()),
                               displayedComponents: [.date, .hourAndMinute])
                }

                Section("Buttons") {
                    Button { } label: {
                        Text("Glass").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)

                    Button { } label: {
                        Text("Glass Prominent").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)

                    Button { } label: {
                        Text("Bordered Prominent").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    Button(role: .destructive) { } label: {
                        Text("Cancel order").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }

                Section("Disabled & loading") {
                    Button { } label: {
                        Text("Disabled action").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .disabled(true)

                    HStack {
                        ProgressView()
                        Text("Loading…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(GlassBackdrop())
            .navigationTitle("Form Components")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
