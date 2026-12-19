import Foundation

/// A supported HTTPS invitation. Recognition is local and never follows redirects.
public struct MeetingLink: Equatable {
    public let url: URL
    public let provider: String

    fileprivate init?(_ address: String) {
        guard !address.contains("\\"),
              let parts = URLComponents(string:address), parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil, parts.port == nil || parts.port == 443,
              let host = parts.host?.lowercased(), parts.percentEncodedHost?.lowercased() == host,
              let url = parts.url, url.host?.lowercased() == host else { return nil }
        let path = parts.percentEncodedPath
        func matches(_ pattern: String) -> Bool {
            path.range(of:pattern,options:[.regularExpression,.caseInsensitive]) != nil
        }
        switch host {
        case "meet.google.com":
            guard matches(#"^/(?:[a-z]{3}-[a-z]{4}-[a-z]{3}|lookup/[a-z0-9_-]+)/?$"#) else { return nil }
            provider = "Google Meet"
        case "teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft":
            guard matches(#"^/(?:l/meetup-join/[^/]+(?:/[0-9]+)?|meet/[a-z0-9_-]+)/?$"#) else { return nil }
            provider = "Teams"
        default:
            guard ["zoom.us","zoom.com"].contains(where:{ host == $0 || host.hasSuffix("." + $0) }),
                  matches(#"^/(?:(?:j|w|s|wc/join)/[0-9]+|my/[a-z0-9_.-]+|wc/[0-9]+/join)/?$"#) else { return nil }
            provider = "Zoom"
        }
        self.url = url
    }
}

/// The Markdown and editor keep the complete invitation. The list and Calendar
/// use the readable text, with links in order of appearance (title, then note).
public struct MeetingText {
    public let title: String
    public let note: String
    public let links: [MeetingLink]

    private static let invitation = try! NSRegularExpression(
        pattern:#"(?i)(?<![a-z0-9_/?=&%])https://[^\s<>"“”‘’「」【】（）。，、！？；]+"#)

    public init(_ text: String, note: String = "") {
        var found = [MeetingLink]()
        func extract(_ source: String) -> String {
            guard source.localizedCaseInsensitiveContains("https://") else { return source }
            let raw = source as NSString
            var cursor = 0
            var clean = ""
            for match in Self.invitation.matches(in:source,range:NSRange(location:0,length:raw.length)) {
                var address = raw.substring(with:match.range)
                while let c = address.last, ".,;!)]}'".contains(c) { address.removeLast() }
                guard let link = MeetingLink(address) else { continue }
                if !found.contains(link) { found.append(link) }
                var start = match.range.location
                var end = start + address.utf16.count
                if start > cursor, end < raw.length {
                    let pair = raw.substring(with:NSRange(location:start-1,length:1)) +
                               raw.substring(with:NSRange(location:end,length:1))
                    if ["()","<>","[]","（）","“”"].contains(pair) { start -= 1; end += 1 }
                }
                // A trailing full stop after a pasted URL shouldn't become a task title.
                if end < raw.length && raw.substring(from:end).trimmingCharacters(
                    in:CharacterSet(charactersIn:".,;!。，、！？； ").union(.whitespaces)).isEmpty {
                    end = raw.length
                }
                clean += raw.substring(with:NSRange(location:cursor,length:start-cursor))
                cursor = end
            }
            guard cursor > 0 else { return source }
            clean += raw.substring(from:cursor)
            return clean.replacingOccurrences(of:#"[ \t]{2,}"#,with:" ",options:.regularExpression)
                .trimmingCharacters(in:.whitespacesAndNewlines)
        }
        let label = extract(text)
        self.note = extract(note)
        self.links = found
        if label.isEmpty, let first = found.first {
            title = first.provider == "Google Meet" ? first.provider : first.provider + " meeting"
        } else { title = label }
    }

    // Only capture uses this, after resolving the date and time in a title.
    func attachingLinks(to label: String) -> String {
        ([label] + links.map { $0.url.absoluteString }).filter { !$0.isEmpty }.joined(separator:" ")
    }
}

public extension Entry {
    var meeting: MeetingText { MeetingText(title,note:note) }
}
