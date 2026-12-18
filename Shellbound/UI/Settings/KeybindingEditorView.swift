import SwiftUI

struct KeybindingEditorView: View {
    @ObservedObject var settingsStore: SettingsStore
    @State private var showAddBinding = false
    @State private var editingBinding: CustomKeybinding?

    var body: some View {
        List {
            Section {
                Toggle("Option (Alt) as Meta (Esc+)", isOn: $settingsStore.settings.optionAsMetaKey)
                    .tint(ChromePalette.accentEmerald)

                Toggle("Backspace sends DEL (0x7F)", isOn: $settingsStore.settings.backspaceSendsDEL)
                    .tint(ChromePalette.accentEmerald)

                Toggle("Hide Touch Accessory Bar (Hardware Keyboard)", isOn: $settingsStore.settings.hideTouchAccessoryBar)
                    .tint(ChromePalette.accentEmerald)
            } header: {
                Text("Hardware Keyboard Behavior")
            } footer: {
                Text("Enable Option-as-Meta for vim/tmux/zsh shortcuts like Alt+B, Alt+F, and Alt+Arrow. Disable DEL only if a legacy remote tool requires BS (0x08).")
                    .font(.system(size: 11))
                    .foregroundColor(ChromePalette.mutedText)
            }
            .listRowBackground(ChromePalette.surface)

            Section {
                ForEach($settingsStore.settings.customKeybindings) { $binding in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(binding.label)
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundColor(ChromePalette.primaryText)

                            HStack(spacing: 8) {
                                Text(binding.shortcutDisplay)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(ChromePalette.windowBackground)
                                    .foregroundColor(ChromePalette.accentEmerald)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))

                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10))
                                    .foregroundColor(ChromePalette.mutedText)

                                Text(binding.action == .sendCustomHexOrText
                                     ? "Custom: \(binding.customPayload)"
                                     : binding.action.displayName)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(ChromePalette.secondaryText)
                                    .lineLimit(1)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingBinding = binding
                        }

                        Spacer()

                        Toggle("", isOn: $binding.isEnabled)
                            .labelsHidden()
                            .tint(ChromePalette.accentEmerald)
                    }
                    .padding(.vertical, 3)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            settingsStore.settings.customKeybindings.removeAll { $0.id == binding.id }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }

                Button {
                    showAddBinding = true
                } label: {
                    Label("Add Custom Key Rebinding", systemImage: "plus.circle")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundColor(ChromePalette.accentEmerald)
                }
            } header: {
                Text("Custom Key Remappings")
            } footer: {
                Text("Intercepts hardware keyboard presses before they reach the terminal. Note: if iPadOS Settings -> Hardware Keyboard -> Modifier Keys already remaps Caps Lock at the OS level, that OS mapping takes precedence.")
                    .font(.system(size: 11))
                    .foregroundColor(ChromePalette.mutedText)
            }
            .listRowBackground(ChromePalette.surface)

            Section {
                Button(role: .destructive) {
                    settingsStore.resetKeybindingsToDefault()
                } label: {
                    Text("Reset Keyboard Settings to Defaults")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                }
            }
            .listRowBackground(ChromePalette.surface)
        }
        .scrollContentBackground(.hidden)
        .background(ChromePalette.windowBackground)
        .navigationTitle("Keyboard & Rebindings")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAddBinding) {
            KeybindingDetailSheet(existing: nil) { created in
                settingsStore.settings.customKeybindings.append(created)
            }
        }
        .sheet(item: $editingBinding) { binding in
            KeybindingDetailSheet(existing: binding) { updated in
                if let idx = settingsStore.settings.customKeybindings.firstIndex(where: { $0.id == updated.id }) {
                    settingsStore.settings.customKeybindings[idx] = updated
                }
            }
        }
    }
}

private struct KeybindingDetailSheet: View {
    let existing: CustomKeybinding?
    let onSave: (CustomKeybinding) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var label: String
    @State private var triggerKey: HardwareTriggerKey
    @State private var useControl: Bool
    @State private var useOption: Bool
    @State private var useCommand: Bool
    @State private var useShift: Bool
    @State private var action: TerminalKeyAction
    @State private var customPayload: String
    @State private var isEnabled: Bool

    init(existing: CustomKeybinding?, onSave: @escaping (CustomKeybinding) -> Void) {
        self.existing = existing
        self.onSave = onSave

        if let b = existing {
            _label = State(initialValue: b.label)
            _triggerKey = State(initialValue: b.triggerKey)
            _useControl = State(initialValue: b.modifiers.contains(.control))
            _useOption = State(initialValue: b.modifiers.contains(.option))
            _useCommand = State(initialValue: b.modifiers.contains(.command))
            _useShift = State(initialValue: b.modifiers.contains(.shift))
            _action = State(initialValue: b.action)
            _customPayload = State(initialValue: b.customPayload)
            _isEnabled = State(initialValue: b.isEnabled)
        } else {
            _label = State(initialValue: "")
            _triggerKey = State(initialValue: .graveAccent)
            _useControl = State(initialValue: true)
            _useOption = State(initialValue: false)
            _useCommand = State(initialValue: false)
            _useShift = State(initialValue: false)
            _action = State(initialValue: .sendTmuxPrefixCtrlB)
            _customPayload = State(initialValue: "\\e")
            _isEnabled = State(initialValue: true)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Trigger Key") {
                    TextField("Description (optional)", text: $label)
                        .font(.system(size: 14, design: .monospaced))

                    Picker("Hardware Key", selection: $triggerKey) {
                        ForEach(HardwareTriggerKey.allCases) { key in
                            Text(key.displayName).tag(key)
                        }
                    }

                    Toggle("Control (Ctrl)", isOn: $useControl).tint(ChromePalette.accentEmerald)
                    Toggle("Option (Alt)", isOn: $useOption).tint(ChromePalette.accentEmerald)
                    Toggle("Command (Cmd)", isOn: $useCommand).tint(ChromePalette.accentEmerald)
                    Toggle("Shift", isOn: $useShift).tint(ChromePalette.accentEmerald)
                }
                .listRowBackground(ChromePalette.surface)

                Section {
                    Picker("Send to Terminal", selection: $action) {
                        ForEach(TerminalKeyAction.allCases) { act in
                            Text(act.displayName).tag(act)
                        }
                    }

                    if action == .sendCustomHexOrText {
                        TextField("Payload (supports \\e, \\r, \\n, \\t, \\x02)", text: $customPayload)
                            .font(.system(size: 13, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    Toggle("Enabled", isOn: $isEnabled)
                        .tint(ChromePalette.accentEmerald)
                } header: {
                    Text("Terminal Output Action")
                } footer: {
                    Text("Example custom payloads: '\\x02c' creates a new tmux window, '\\x02d' detaches tmux, '\\e' sends Escape.")
                        .font(.system(size: 11))
                        .foregroundColor(ChromePalette.mutedText)
                }
                .listRowBackground(ChromePalette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(ChromePalette.windowBackground)
            .navigationTitle(existing == nil ? "New Keybinding" : "Edit Keybinding")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var mods: [TriggerModifier] = []
                        if useControl { mods.append(.control) }
                        if useOption { mods.append(.option) }
                        if useCommand { mods.append(.command) }
                        if useShift { mods.append(.shift) }

                        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
                        let fallbackLabel = "\(mods.map(\.displaySymbol).joined(separator: "+"))\(mods.isEmpty ? "" : "+")\(triggerKey.displayName) → \(action.displayName)"

                        let result = CustomKeybinding(
                            id: existing?.id ?? UUID(),
                            label: trimmed.isEmpty ? fallbackLabel : trimmed,
                            modifiers: mods,
                            triggerKey: triggerKey,
                            action: action,
                            customPayload: customPayload,
                            isEnabled: isEnabled
                        )
                        onSave(result)
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
