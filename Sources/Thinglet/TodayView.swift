import SwiftUI

extension Color {
    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
                green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    static let paper = dynamic(light: 0xFFFFFF, dark: 0x222326)
    static let ink = dynamic(light: 0x26282B, dark: 0xE6E7E9)
    static let faintInk = dynamic(light: 0x6F7379, dark: 0x9A9DA3)
    static let hairline = dynamic(light: 0xE3E5E8, dark: 0x3A3C41)
    static let hover = dynamic(light: 0xF2F4F7, dark: 0x2D2F34)
    static let selected = dynamic(light: 0xDCE9FE, dark: 0x2C4266)
    static let boxBorder = dynamic(light: 0xA9AEB5, dark: 0x74787F)
    static let boxFill = dynamic(light: 0x2F7CF6, dark: 0x3D86F7)
    static let sun = dynamic(light: 0xFFCC00, dark: 0xFFD426)
    static let moon = dynamic(light: 0x4F7FD0, dark: 0x7FA6E8)
    static let due = dynamic(light: 0xD92D4A, dark: 0xFF6680)
    static let paleStar = dynamic(light: 0xE9EBEE, dark: 0x34363B)
}

struct TodayView: View {
    static let width: CGFloat = 320

    @ObservedObject var store: TodayStore
    var maxListHeight: CGFloat = 520
    var open: (String) -> Void = { _ in }
    var newTodo: () -> Void = {}

    // `@State` is a macro that only ships with Xcode. Using the type directly keeps
    // Thinglet buildable with just the command line tools.
    private let listHeight = State(initialValue: CGFloat(0))

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(Color.sun)
                    Text("Today")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Color.ink)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer()
                if store.error == nil { NewTodoButton(action: newTodo) }
            }
            .padding(.leading, 20)
            .padding(.trailing, 14)
            .padding(.top, 18)
            .padding(.bottom, 10)

            if let failure = store.completionFailure, store.error == nil {
                CompletionProblem(failure: failure)
            }

            if let error = store.error {
                ProblemView(error: error) { Task { await store.refresh() } }
            } else if store.list.items.isEmpty {
                Image(systemName: "star.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(Color.paleStar)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 34)
                    .padding(.bottom, 64)
                    .accessibilityLabel("Nothing left for today")
            } else {
                ScrollViewReader { scroller in
                    ScrollView {
                        list
                            .padding(.horizontal, 12)
                            .padding(.bottom, 14)
                            .background(GeometryReader { proxy in
                                Color.clear.preference(key: ListHeight.self, value: proxy.size.height)
                            })
                    }
                    .onChange(of: store.selection) { _, id in
                        if let id { scroller.scrollTo(id) }
                    }
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(listHeight.wrappedValue, maxListHeight))
                .onPreferenceChange(ListHeight.self) { height in
                    let glide = Animation.easeInOut(duration: 0.3)
                    withAnimation(listHeight.wrappedValue == 0 ? nil : glide) { listHeight.wrappedValue = height }
                }
            }
        }
        .frame(width: Self.width, alignment: .leading)
        .background(Color.paper)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(store.list.groups) { group in
                if let title = group.title {
                    GroupHeading(title: title)
                }
                rows(group.items)
            }
            if !store.list.evening.isEmpty {
                GroupHeading(title: "This Evening", symbol: "moon.fill")
                rows(store.list.evening, showContext: true)
            }
        }
    }

    private func rows(_ items: [TodoItem], showContext: Bool = false) -> some View {
        ForEach(items) { item in
            TodoRow(
                item: item,
                showContext: showContext,
                isChecked: store.checked.contains(item.id),
                isSelected: store.selection == item.id,
                toggle: { store.toggle(item) },
                open: { open(item.id) }
            )
            .transition(.opacity)
        }
    }
}

private struct ListHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct GroupHeading: View {
    let title: String
    var symbol: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.moon)
                }
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
            }
            Rectangle().fill(Color.hairline).frame(height: 1)
        }
        .padding(.horizontal, 8)
        .padding(.top, 16)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct TodoRow: View {
    let item: TodoItem
    let showContext: Bool
    let isChecked: Bool
    let isSelected: Bool
    let toggle: () -> Void
    let open: () -> Void

    private let isHovered = State(initialValue: false)

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Completing a project would also settle every to-do in it, so projects only open.
            Button(action: item.isProject ? open : toggle) {
                Checkbox(isChecked: isChecked, isProject: item.isProject)
                    .padding(.leading, 8)
                    .padding(.trailing, 9)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(item.isProject ? "Open project \(item.title)" : "Complete \(item.title)")
            .accessibilityAddTraits(isChecked ? .isSelected : [])

            Button(action: open) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        titleWithHints
                            .font(.system(size: 13))
                            .foregroundStyle(isChecked ? Color.faintInk : Color.ink)
                            .lineLimit(3)
                        if let daysLeft = item.daysLeft {
                            Spacer(minLength: 4)
                            DeadlineFlag(daysLeft: daysLeft)
                        }
                    }
                    if showContext, let context = item.context {
                        Text(context)
                            .font(.system(size: 11))
                            .foregroundStyle(Color.faintInk)
                            .lineLimit(1)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
                .padding(.trailing, 8)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Opens in Things")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
        .buttonStyle(.plain)
        .background(isSelected ? Color.selected : isHovered.wrappedValue ? .hover : .clear, in: RoundedRectangle(cornerRadius: 6))
        .onHover { isHovered.wrappedValue = $0 }
        .animation(.easeOut(duration: 0.12), value: isChecked)
    }

    /// The hints are part of the text, so they follow the last word of a long title.
    private var titleWithHints: some View {
        func hint(_ symbol: String) -> Text {
            Text("\u{00A0}\u{00A0}\(Image(systemName: symbol))").font(.system(size: 9.5)).foregroundStyle(Color.boxBorder)
        }
        let notes = item.hasNotes ? hint("doc") : Text(verbatim: "")
        let checklist = item.hasChecklist ? hint("checklist") : Text(verbatim: "")
        let details = [item.hasNotes ? "has notes" : nil, item.hasChecklist ? "has a checklist" : nil]
        return Text("\(Text(verbatim: item.title))\(notes)\(checklist)")
            .accessibilityLabel(([item.title] + details.compactMap { $0 }).joined(separator: ", "))
    }
}

private struct DeadlineFlag: View {
    let daysLeft: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "flag.fill").font(.system(size: 9))
            Text(text).font(.system(size: 11)).monospacedDigit()
        }
        .foregroundStyle(daysLeft <= 0 ? Color.due : Color.faintInk)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Deadline \(text)")
    }

    private var text: String {
        switch daysLeft {
        case 0: "today"
        case 1: "1 day"
        case 2...: "\(daysLeft) days"
        case -1: "1 day ago"
        default: "\(-daysLeft) days ago"
        }
    }
}

private struct Checkbox: View {
    let isChecked: Bool
    let isProject: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isProject ? 7 : 3.5, style: .circular)
        ZStack {
            shape.fill(isChecked ? Color.boxFill : .clear)
            shape.strokeBorder(isChecked ? .clear : isProject ? Color.boxFill : Color.boxBorder, lineWidth: 1.2)
            if isChecked {
                Image(systemName: "checkmark")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 14, height: 14)
    }
}

private struct NewTodoButton: View {
    let action: () -> Void

    private let isHovered = State(initialValue: false)

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.faintInk)
                .frame(width: 26, height: 26)
                .background(isHovered.wrappedValue ? Color.hover : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered.wrappedValue = $0 }
        .help("New To-Do in Things (⌘N)")
        .accessibilityLabel("New To-Do")
        .accessibilityHint("Opens Quick Entry in Things")
    }
}

/// Pages in System Settings. Each message also names its page, in case macOS moves it.
private enum PrivacySettings: String {
    case all = "Privacy"
    case automation = "Privacy_Automation"

    func open() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(rawValue)")!)
    }
}

/// Shown above the list when a to-do couldn't be checked off.
private struct CompletionProblem: View {
    let failure: CompletionFailure

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Color.faintInk)
                .fixedSize(horizontal: false, vertical: true)
            if failure == .notAllowed {
                Button("Open Automation Settings") { PrivacySettings.automation.open() }
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var message: String {
        switch failure {
        case .notAllowed:
            "macOS isn’t letting Thinglet check off to-dos. In Privacy & Security, open Automation and turn on Things under Thinglet. Then try again."
        case .refused:
            "Things couldn’t complete that to-do."
        }
    }
}

private struct ProblemView: View {
    let error: ThingsError
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(Color.faintInk)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if error == .accessDenied {
                    Button("Open System Settings") { PrivacySettings.all.open() }
                }
                Button("Try Again", action: retry)
            }
            if error == .accessDenied {
                Link("Already allowed it?", destination: URL(string: "https://mjliiii.github.io/Thinglet/tutorial.html#problems")!)
                    .font(.system(size: 12))
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    private var message: String {
        switch error {
        case .accessDenied:
            "macOS isn’t letting Thinglet read your to-dos. In Privacy & Security, allow Thinglet to access data from other apps, then reopen Thinglet."
        case .notFound:
            "Thinglet couldn’t find Things 3 on this Mac. Open Things once, then try again."
        case .unreadable(let detail):
            "Thinglet couldn’t read your to-dos from Things. (\(detail))"
        }
    }
}
