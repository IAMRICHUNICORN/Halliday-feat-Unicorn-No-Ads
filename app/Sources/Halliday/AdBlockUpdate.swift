// The browser's filter lists, fetched again when the user asks (the companion's "Update lists
// now") and made into rules on this Mac: the bundle's converter for WebKit's rules and
// YouTube's scriptlets, site-rules.js in JavaScriptCore for the other sites'. The scriptlets'
// own code stays the build's: an update brings rules, never new code. The result goes to
// Application Support/Halliday/AdBlock/current and is used instead of the bundle's.

import AppKit
import JavaScriptCore

@MainActor
final class AdBlockUpdate: ObservableObject {
    static let shared = AdBlockUpdate()

    private struct Source: Decodable, Sendable {
        let name: String
        let url: URL
        let privacy: Bool?
    }

    private struct Failure: LocalizedError {
        let what: String
        var errorDescription: String? { what }
    }

    @Published private(set) var busy = false
    @Published private(set) var status = ""
    /// When the lists in use were fetched; nil for the build's own.
    @Published private(set) var updatedOn: Date? = AdBlockUpdate.fetched

    nonisolated static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Halliday/AdBlock", isDirectory: true)
    }
    private nonisolated static var current: URL { folder.appendingPathComponent("current", isDirectory: true) }
    private nonisolated static var ownFilters: URL { folder.appendingPathComponent("my-filters.txt") }
    private nonisolated static var fetched: Date? {
        let file = current.appendingPathComponent("adblock.json")
        return (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }

    /// The updated file where there is one, else the bundle's.
    nonisolated static func file(_ name: String, _ ext: String) -> URL? {
        let mine = current.appendingPathComponent("\(name).\(ext)")
        if FileManager.default.fileExists(atPath: mine.path) { return mine }
        return Bundle.main.url(forResource: name, withExtension: ext)
    }

    func update() {
        guard !busy else { return }
        guard let resources = Bundle.main.url(forResource: "adblock-update", withExtension: nil) else {
            status = "This build can't update its lists."
            return
        }
        busy = true
        status = "Downloading the lists…"
        Task {
            do {
                let sources = try JSONDecoder().decode([Source].self, from: Data(contentsOf: resources.appendingPathComponent("lists.json")))
                let lists = try await Self.download(sources)
                status = "Making the rules (this takes a while)…"
                try await Task.detached(priority: .utility) { try Self.build(lists, resources: resources) }.value
                updatedOn = Self.fetched
                AdBlocker.shared.reload()
                status = "Updated. Reload open pages."
                log("[adblock] lists updated")
            } catch {
                status = "Update failed: \(error.localizedDescription). The rules in use are unchanged."
                log("[adblock] update failed: \(error.localizedDescription)")
            }
            busy = false
        }
    }

    func useBuiltIn() {
        guard !busy else { return }
        try? FileManager.default.removeItem(at: Self.current)
        updatedOn = nil
        status = "Using the lists built into the app."
        AdBlocker.shared.reload()
    }

    /// The user's own rules, in the lists' syntax; they apply at the next update.
    func editOwnFilters() {
        let file = Self.ownFilters
        if !FileManager.default.fileExists(atPath: file.path) {
            try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let help = """
                ! Your own filters, one a line. Save, then "Update lists now".
                ! Block an address:        ||ads.example.com^
                ! Block as a pop-up:       ||popads.example.com^$popup
                ! Hide part of a page:     example.com##.ad-box

                """
            try? help.write(to: file, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open(file)
    }

    private nonisolated static func download(_ sources: [Source]) async throws -> [(Source, Data)] {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        var lists: [(Source, Data)] = []
        for source in sources {
            let (data, response) = try await session.data(from: source.url)
            guard (response as? HTTPURLResponse)?.statusCode == 200, AdBlockRules.looksLikeList(data) else {
                throw Failure(what: "\(source.name) could not be downloaded")
            }
            lists.append((source, data))
        }
        return lists
    }

    /// Everything is made beside the rules in use and takes their place only when all of it was.
    private nonisolated static func build(_ lists: [(Source, Data)], resources: URL) throws {
        let fm = FileManager.default
        let new = folder.appendingPathComponent("new", isDirectory: true)
        let texts = new.appendingPathComponent("lists", isDirectory: true)
        try? fm.removeItem(at: new)
        try fm.createDirectory(at: texts, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: new) }
        var ads: [String] = [], privacy: [String] = [], trusted: [String] = []
        var inputs: [[String: Any]] = []
        for (source, data) in lists {
            let file = texts.appendingPathComponent(source.name)
            try data.write(to: file)
            let isPrivacy = source.privacy == true
            if isPrivacy { privacy.append(file.path) } else { ads.append(file.path) }
            if !isPrivacy, AdBlockRules.trusted(source.name) { trusted.append(file.path) }
            inputs.append(["text": String(decoding: data, as: UTF8.self), "trusted": AdBlockRules.trusted(source.name)])
        }
        if let own = try? String(contentsOf: ownFilters, encoding: .utf8) {
            let file = texts.appendingPathComponent("my-filters.txt")
            try own.write(to: file, atomically: true, encoding: .utf8)
            ads.append(file.path)
            inputs.append(["text": own, "trusted": false])
        }

        let tool = resources.appendingPathComponent("adblock-rules")
        let scriptlets = resources.appendingPathComponent("ubo-scriptlets.json")
        let brave = resources.appendingPathComponent("brave-resources.json")
        try run(tool, [new.appendingPathComponent("adblock.json").path] + ads)
        try run(tool, [new.appendingPathComponent("adblock-privacy.json").path] + privacy)
        try run(tool, ["--scripts", new.appendingPathComponent("youtube.js").path, "\(scriptlets.path),\(brave.path)"] + trusted)

        var functions: [Any] = []
        for file in [scriptlets, brave] {
            functions += (try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [Any]) ?? []
        }
        guard let context = JSContext() else { throw Failure(what: "JavaScript is not available") }
        context.evaluateScript(try String(contentsOf: resources.appendingPathComponent("site-rules.js"), encoding: .utf8))
        guard let make = context.objectForKeyedSubscript("hallidaySiteRules"),
              let made = make.call(withArguments: [inputs, functions]), context.exception == nil,
              let script = made.objectForKeyedSubscript("script")?.toString(), !script.isEmpty,
              let popups = made.objectForKeyedSubscript("popups")?.toArray() as? [String] else {
            throw Failure(what: "the site rules could not be made")
        }
        try script.write(to: new.appendingPathComponent("sites.js"), atomically: true, encoding: .utf8)
        try JSONEncoder().encode(popups).write(to: new.appendingPathComponent("popups.json"))

        try fm.removeItem(at: texts)
        try? fm.removeItem(at: current)
        try fm.moveItem(at: new, to: current)
    }

    private nonisolated static func run(_ tool: URL, _ arguments: [String]) throws {
        let process = Process()
        let errors = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        try process.run()
        let said = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure(what: "the converter failed: \(String(decoding: said.prefix(200), as: UTF8.self))")
        }
    }
}
