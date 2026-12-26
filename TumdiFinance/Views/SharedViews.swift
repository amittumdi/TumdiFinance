import Foundation
import SwiftData
import SwiftUI
import UIKit

struct MerchantLogoBadge: View {
    let title: String
    var note: String = ""
    var fallbackSymbol: String = "circle.grid.2x2.fill"
    var fallbackHex: String = "#6C9ADA"
    var size: CGFloat = 34

    var body: some View {
        let style = MerchantLogoCatalog.resolve(
            title: title,
            note: note,
            fallbackSymbol: fallbackSymbol,
            fallbackHex: fallbackHex
        )
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill((Color(hex: style.backgroundHex) ?? AppTheme.slateBlue).gradient)
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .stroke(.white.opacity(0.28), lineWidth: 1)
            if !style.label.isEmpty {
                Text(style.label)
                    .font(.system(size: size * 0.44, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: style.foregroundHex) ?? .white)
            } else {
                Image(systemName: style.systemImage)
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(Color(hex: style.foregroundHex) ?? .white)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.08), radius: 3, x: 0, y: 1.5)
    }
}

// MARK: - Shared Currency Toggle Button
struct CurrencyToggleButton: View {
    @Binding var currencyRaw: String

    private var currency: AppCurrency {
        AppCurrency(rawValue: currencyRaw) ?? .eur
    }

    var body: some View {
        Button {
            currencyRaw = (currency == .eur) ? AppCurrency.inr.rawValue : AppCurrency.eur.rawValue
        } label: {
            Text(currency.rawValue)
                .font(.caption.weight(.heavy))
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    ZStack {
                        Capsule().fill(SleekBluePalette.pureWhite)
                        Capsule().fill(SleekBluePalette.softSkyTint)
                    }
                )
                .overlay(
                    Capsule().stroke(SleekBluePalette.pureWhite.opacity(0.75), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Currency: \(currency.rawValue). Tap to switch currency")
    }
}
// MARK: - Local JSON Backup / Restore DTOs

// MARK: - Shared Multi-Profile Switcher & Manager (All Tabs)
struct ProfileToolbarButton: View {
    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Binding var activeProfileID: String
    @State private var showManager = false

    private var activeProfile: UserProfile? {
        if let uuid = UUID(uuidString: activeProfileID),
           let match = profiles.first(where: { $0.id == uuid }) {
            return match
        }
        return profiles.first
    }

    private var rawProfileName: String {
        let trimmed = activeProfile?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Profile" : trimmed
    }

    private var displayProfileName: String {
        let name = rawProfileName
        if name.count > 4 {
            return String(name.prefix(4)) + "..."
        }
        return name
    }

    var body: some View {
        Button {
            showManager = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.subheadline.weight(.bold))
                Text(displayProfileName)
                    .font(.caption.weight(.heavy))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(SleekBluePalette.darkBlueInk)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                ZStack {
                    Capsule().fill(SleekBluePalette.pureWhite)
                    Capsule().fill(SleekBluePalette.softSkyTint)
                }
            )
            .overlay(
                Capsule().stroke(SleekBluePalette.pureWhite.opacity(0.75), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Active profile: \(rawProfileName)")
        .sheet(isPresented: $showManager) {
            ProfileManagerSheet(activeProfileID: $activeProfileID)
        }
    }
}

struct ProfileManagerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \UserProfile.name) private var profiles: [UserProfile]
    @Binding var activeProfileID: String

    @State private var showAddForm = false
    @State private var editingProfile: UserProfile?
    @State private var profilePendingDelete: UserProfile?

    private var currentActiveID: UUID? {
        if let uuid = UUID(uuidString: activeProfileID),
           profiles.contains(where: { $0.id == uuid }) {
            return uuid
        }
        return profiles.first?.id
    }

    var body: some View {
        NavigationStack {
            List {
                if profiles.isEmpty {
                    Section {
                        Text("No profiles yet. Tap \"Add Profile\" below to create one.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Switch Active Finance Plan") {
                        ForEach(profiles) { profile in
                            let isActive = (profile.id == currentActiveID)
                            HStack(spacing: 12) {
                                Button {
                                    activeProfileID = profile.id.uuidString
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(profile.name.isEmpty ? "Unnamed Profile" : profile.name)
                                                .font(.body.weight(isActive ? .semibold : .regular))
                                                .foregroundStyle(.primary)
                                            HStack(spacing: 8) {
                                                if let by = profile.birthYear, let age = profile.currentAge {
                                                    Text("Born \(by.formatted(.number.grouping(.never))) • Age \(age)")
                                                } else {
                                                    Text("Birth year not set")
                                                }
                                                Text("• Official Ret: \(profile.officialRetirementAge)")
                                            }
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)

                                Button {
                                    editingProfile = profile
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                        .padding(6)
                                }
                                .buttonStyle(.plain)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Delete") { profilePendingDelete = profile }
                                    .tint(.red)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        showAddForm = true
                    } label: {
                        Label("Add Profile", systemImage: "person.badge.plus")
                    }
                }
            }
            .navigationTitle("Profiles")
            .alert(
                "Delete Profile?",
                isPresented: Binding(
                    get: { profilePendingDelete != nil },
                    set: { if !$0 { profilePendingDelete = nil } }
                ),
                presenting: profilePendingDelete
            ) { profile in
                Button("Delete", role: .destructive) { deleteProfile(profile) }
                Button("Cancel", role: .cancel) { }
            } message: { profile in
                Text("This permanently deletes '\(profile.name)' and all of its financial data.")
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showAddForm) {
                ProfileFormSheet(modeTitle: "New Profile", existing: nil) { name, birthYear, officialRet in
                    let p = UserProfile(name: name, birthYear: birthYear, officialRetirementAge: officialRet)
                    context.insert(p)
                    LaunchDummySeedData.createDefaultCategories(for: p.id, context: context)
                    try? context.save()
                    activeProfileID = p.id.uuidString
                }
            }
            .sheet(item: $editingProfile) { profile in
                ProfileFormSheet(modeTitle: "Edit Profile", existing: profile) { name, birthYear, officialRet in
                    profile.name = name
                    profile.birthYear = birthYear
                    profile.officialRetirementAge = officialRet
                    if let age = profile.currentAge, profile.retirementAge < Double(age) {
                        profile.retirementAge = Double(age)
                    }
                    if profile.retirementAge > Double(officialRet) {
                        profile.retirementAge = Double(officialRet)
                    }
                    try? context.save()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func deleteProfile(_ p: UserProfile) {
        let wasActive = (p.id == currentActiveID)
        let next = profiles.first(where: { $0.id != p.id })
        LaunchDummySeedData.deleteAllData(for: p.id, context: context)
        context.delete(p)
        if wasActive { activeProfileID = next?.id.uuidString ?? "" }
        try? context.save()
        profilePendingDelete = nil
    }
}

struct ProfileFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let modeTitle: String
    @State private var name: String
    @State private var birthYearText: String
    @State private var officialRetirementAgeText: String
    let onSave: (String, Int?, Int) -> Void

    private var currentYear: Int {
        Calendar.current.component(.year, from: .now)
    }

    init(modeTitle: String, existing: UserProfile?, onSave: @escaping (String, Int?, Int) -> Void) {
        self.modeTitle = modeTitle
        _name = State(initialValue: existing?.name ?? "")
        _birthYearText = State(initialValue: existing?.birthYear.map { String($0) } ?? "")
        _officialRetirementAgeText = State(initialValue: String(existing?.officialRetirementAge ?? 67))
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Personal Profile") {
                    TextField("Name (e.g., Alex)", text: $name)
                    TextField("Birth Year (e.g., 1988)", text: $birthYearText)
                        .keyboardType(.numberPad)
                }
                Section("Retirement Setting") {
                    TextField("Official Retirement Age (default 67)", text: $officialRetirementAgeText)
                        .keyboardType(.numberPad)
                    Text("Hint: Official retirement age in Germany is currently 67 years.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(modeTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let parsedBY = Int(birthYearText.trimmingCharacters(in: .whitespacesAndNewlines))
                        let validBY: Int? = (parsedBY.flatMap { (1920...currentYear).contains($0) ? $0 : nil })
                        let parsedRet = Int(officialRetirementAgeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 67
                        let validRet = max(45, min(80, parsedRet))
                        onSave(trimmedName, validBY, validRet)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct SampleDataWarningBanner: View {
    let sampleCount: Int
    var body: some View {
        if sampleCount > 0 {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption.bold())
                    .foregroundStyle(AppTheme.warmAmber)
                Text("Sample / Dummy Data active (\(sampleCount) item(s)) — replace sample values with your own data.")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.warmAmber.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AppTheme.warmAmber.opacity(0.45), lineWidth: 1)
            )
        }
    }
}

// MARK: - Reliable Left-Sweep-to-Delete Container with Confirmation Pop-Up
private struct IsSwipingLeftKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var isSwipingLeft: Bool {
        get { self[IsSwipingLeftKey.self] }
        set { self[IsSwipingLeftKey.self] = newValue }
    }
}

struct SwipeToDeleteContainer<Content: View>: View {
    let entryTitle: String
    let cornerRadius: CGFloat
    let canDelete: Bool
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var offsetX: CGFloat = 0
    @State private var showConfirmDelete: Bool = false
    @State private var blockTapUntil: Date = .distantPast

    private let revealOffset: CGFloat = -84
    private let autoPromptThreshold: CGFloat = -96
    private let maxPull: CGFloat = -112

    init(
        entryTitle: String,
        cornerRadius: CGFloat,
        canDelete: Bool = true,
        onDelete: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.entryTitle = entryTitle
        self.cornerRadius = cornerRadius
        self.canDelete = canDelete
        self.onDelete = onDelete
        self.content = content
    }

    private var isSwipedOpen: Bool {
        canDelete && offsetX < -2
    }

    private var shouldSuppressTap: Bool {
        canDelete && (isSwipedOpen || Date() < blockTapUntil)
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            if isSwipedOpen {
                Button {
                    showConfirmDelete = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                            .font(.subheadline.bold())
                        Text("Delete")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 80)
                    .frame(maxHeight: .infinity)
                    .background(
                        Color.red,
                        in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }

            content()
                .offset(x: canDelete ? offsetX : 0)
                .allowsHitTesting(!isSwipedOpen)
                .environment(\.isSwipingLeft, shouldSuppressTap)
                .overlay {
                    if isSwipedOpen {
                        Color.clear
                            .contentShape(Rectangle())
                            .padding(.trailing, 82)
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    offsetX = 0
                                }
                            }
                    }
                }
                .simultaneousGesture(
                    canDelete ? DragGesture(minimumDistance: 14, coordinateSpace: .local)
                        .onChanged { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            guard abs(dx) > abs(dy) * 1.2 else { return }
                            blockTapUntil = Date().addingTimeInterval(0.45)
                            if dx < -6 {
                                offsetX = max(maxPull, dx)
                            } else if dx > 6 && offsetX < 0 {
                                offsetX = min(0, offsetX + dx)
                            }
                        }
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            let horizontalDominant = abs(dx) > abs(dy) * 1.1
                            blockTapUntil = Date().addingTimeInterval(0.45)
                            if horizontalDominant && (dx <= autoPromptThreshold || offsetX <= autoPromptThreshold) {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    offsetX = 0
                                }
                                showConfirmDelete = true
                            } else if horizontalDominant && (dx < -34 || offsetX < -34) {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    offsetX = revealOffset
                                }
                            } else {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    offsetX = 0
                                }
                            }
                        } : nil
                )
        }
        .alert("Are you sure you want to Delete the entry?", isPresented: $showConfirmDelete) {
            Button("Delete", role: .destructive) {
                offsetX = 0
                blockTapUntil = .distantPast
                onDelete()
            }
            Button("Cancel", role: .cancel) {
                withAnimation(.easeOut(duration: 0.18)) {
                    offsetX = 0
                }
                blockTapUntil = .distantPast
            }
        } message: {
            Text("Delete \"\(entryTitle)\"? This cannot be undone.")
        }
    }
}

struct ToolbarIconPill: View {
    let systemImage: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SleekBluePalette.darkBlueInk)
                .frame(width: 30, height: 30)
                .background(
                    ZStack {
                        Circle().fill(SleekBluePalette.pureWhite)
                        Circle().fill(SleekBluePalette.softSkyTint)
                    }
                )
                .overlay(
                    Circle().stroke(SleekBluePalette.pureWhite.opacity(0.75), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
