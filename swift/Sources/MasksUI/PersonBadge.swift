import Masks
import SwiftUI

public struct PersonBadge: View {
    let person: Person?
    let size: CGFloat

    public init(_ person: Person?, size: CGFloat = 30) {
        self.person = person
        self.size = size
    }

    public var body: some View {
        Group {
            if let picture = person?.picture.map(Self.sized) {
                AsyncImage(url: picture) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        initials
                    }
                }
            } else {
                initials
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityElement()
        .accessibilityLabel(person.map { "Account, \($0.shown)" } ?? "Account")
    }

    @ViewBuilder
    private var initials: some View {
        if let letters = Self.initials(of: person) {
            Text(letters)
                .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Color.accentColor.gradient)
        } else {
            Image(systemName: "person.crop.circle")
                .resizable()
                .scaledToFit()
        }
    }

    static func sized(_ url: URL) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.queryItems = (parts.queryItems ?? []).filter { $0.name != "size" } + [URLQueryItem(name: "size", value: "128")]
        return parts.url ?? url
    }

    static func initials(of person: Person?) -> String? {
        guard let person else { return nil }
        let named = person.name ?? person.nickname ?? person.email?.split(separator: "@").first.map(String.init)
        let words = (named ?? "").split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        let letters = words.prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
        return letters.isEmpty ? nil : letters
    }
}
