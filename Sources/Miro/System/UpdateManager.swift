import AppKit
import CryptoKit
import Foundation

// MARK: - 语义版本比较与校验纯逻辑（可直接单测）

enum UpdateVersionComparator {
    /// 标准化版本字符串（去掉前缀 v/V 与空白）
    static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            return String(trimmed.dropFirst())
        }
        return trimmed
    }

    /// 判断 candidate 是否严格高于 current（遵循 SemVer 主次修订号与预发布比较）
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = parse(candidate)
        let b = parse(current)
        let maxCount = max(a.core.count, b.core.count)
        for i in 0..<maxCount {
            let av = i < a.core.count ? a.core[i] : 0
            let bv = i < b.core.count ? b.core[i] : 0
            if av != bv { return av > bv }
        }
        // 核心版本号相同时：正式版 > 预发布版
        switch (a.prerelease, b.prerelease) {
        case (nil, .some): return true
        case (.some, nil), (nil, nil): return false
        case let (ap?, bp?): return ap.localizedStandardCompare(bp) == .orderedDescending
        }
    }

    private static func parse(_ raw: String) -> (core: [Int], prerelease: String?) {
        let cleaned = normalize(raw)
        let parts = cleaned.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let coreStr = String(parts.first ?? "")
        let pre = parts.count > 1 ? String(parts[1]) : nil
        let core = coreStr.split(separator: ".").map { segment -> Int in
            let digits = segment.prefix(while: { $0.isNumber })
            return Int(digits) ?? 0
        }
        return (core.isEmpty ? [0] : core, pre)
    }
}

enum UpdateChecksumVerifier {
    /// 从标准 `shasum -a 256` 文本中解析目标文件名对应的 64 位 SHA-256 十六进制串
    static func expectedSHA256(forFileName fileName: String, in manifest: String) -> String? {
        for rawLine in manifest.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let tokens = line.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
            guard tokens.count == 2 else { continue }
            let hash = String(tokens[0]).lowercased()
            guard hash.count == 64, hash.allSatisfy({ $0.isHexDigit }) else { continue }
            var name = String(tokens[1]).trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("*") { name.removeFirst() }
            if name == fileName || URL(fileURLWithPath: name).lastPathComponent == fileName {
                return hash
            }
        }
        return nil
    }

    /// 以 64KB 流式分块计算文件 SHA-256，避免大文件一次性加载入内存
    static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 65_536)
            guard !chunk.isEmpty else { return false }
            hasher.update(data: chunk)
            return true
        }) {}

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

struct AccessibilityReconcileResult: Sendable, Equatable {
    let nextSelectionOrbEnabled: Bool
    let nextNeedsReenableNotice: Bool
    let shouldOpenShortcutsSettings: Bool
}

enum AccessibilityPermissionReconciler {
    /// 启动或权限重检时同步划词浮标开关与更新后重新授权提醒：
    /// 权限未开启时强制把开关切回关闭，绝不让界面假开启；若更新前已授权、更新后失效，则弹出提示并引导重开。
    static func reconcile(
        hasAccessibility: Bool,
        currentSelectionOrbEnabled: Bool,
        pendingPostUpdateCheck: Bool,
        existingNotice: Bool
    ) -> AccessibilityReconcileResult {
        if hasAccessibility {
            return AccessibilityReconcileResult(
                nextSelectionOrbEnabled: currentSelectionOrbEnabled,
                nextNeedsReenableNotice: false,
                shouldOpenShortcutsSettings: false
            )
        }
        return AccessibilityReconcileResult(
            nextSelectionOrbEnabled: false,
            nextNeedsReenableNotice: pendingPostUpdateCheck || existingNotice,
            shouldOpenShortcutsSettings: pendingPostUpdateCheck
        )
    }
}

// MARK: - GitHub Release 数据模型

struct GitHubReleaseAsset: Decodable, Sendable, Equatable {
    let name: String
    let browserDownloadURL: URL
    let size: Int64

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
    }
}

struct GitHubReleasePayload: Decodable, Sendable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: URL
    let draft: Bool
    let prerelease: Bool
    let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name, body
        case htmlURL = "html_url"
        case draft, prerelease, assets
    }
}

struct UpdateCandidate: Sendable, Equatable {
    let version: String
    let tagName: String
    let releaseNotes: String
    let releasePageURL: URL
    let zipAsset: GitHubReleaseAsset
    let checksumAsset: GitHubReleaseAsset?

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: zipAsset.size, countStyle: .file)
    }

    /// 从 GitHub Release 响应提取合法的 macOS `.zip` 更新候选
    static func from(release: GitHubReleasePayload) -> UpdateCandidate? {
        guard !release.draft, !release.prerelease else { return nil }
        let zips = release.assets.filter { $0.name.lowercased().hasSuffix(".zip") }
        let preferredZip = zips.first(where: {
            let lower = $0.name.lowercased()
            return lower.contains("macos") && lower.contains("arm64")
        }) ?? zips.first(where: { $0.name.lowercased().contains("arm64") })
          ?? zips.first

        guard let zipAsset = preferredZip else { return nil }
        let checksumAsset = release.assets.first(where: {
            let lower = $0.name.lowercased()
            return lower == "sha256sums.txt" || lower.contains("sha256")
        })
        let normalizedVersion = UpdateVersionComparator.normalize(release.tagName)
        let cleanedNotes = (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return UpdateCandidate(
            version: normalizedVersion,
            tagName: release.tagName,
            releaseNotes: cleanedNotes,
            releasePageURL: release.htmlURL,
            zipAsset: zipAsset,
            checksumAsset: checksumAsset
        )
    }
}

// MARK: - 更新状态机与控制器

enum UpdateState: Equatable {
    case idle
    case checking
    case upToDate(Date)
    case available(UpdateCandidate)
    case downloading(UpdateCandidate, progress: Double, receivedBytes: Int64, totalBytes: Int64)
    case verifying(UpdateCandidate)
    case installing(UpdateCandidate)
    case failed(message: String, candidate: UpdateCandidate?)

    var candidate: UpdateCandidate? {
        switch self {
        case .available(let c), .downloading(let c, _, _, _), .verifying(let c), .installing(let c):
            return c
        case .failed(_, let c):
            return c
        case .idle, .checking, .upToDate:
            return nil
        }
    }

    var isBusy: Bool {
        switch self {
        case .checking, .downloading, .verifying, .installing:
            return true
        case .idle, .upToDate, .available, .failed:
            return false
        }
    }
}

@MainActor
final class UpdateManager: NSObject, ObservableObject {
    static let shared = UpdateManager()
    static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/xhornleo/Miro/releases/latest")!
    static let releasesPageURL = URL(string: "https://github.com/xhornleo/Miro/releases/latest")!

    @Published private(set) var state: UpdateState = .idle

    var onUpdateAvailable: ((UpdateCandidate) -> Void)?

    private let settings: AppSettings
    private let apiSession: URLSession
    private var downloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?
    private var activeCandidate: UpdateCandidate?
    private var stagingDir: URL?
    private var autoCheckLoopTask: Task<Void, Never>?
    private var downloadGeneration: UInt64 = 0
    private var promptedVersionInSession: String?

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
            .map(UpdateVersionComparator.normalize) ?? "1.0.0"
    }

    var availableCandidate: UpdateCandidate? {
        if case .available(let candidate) = state { return candidate }
        return nil
    }

    init(settings: AppSettings? = nil) {
        self.settings = settings ?? AppSettings.shared
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        self.apiSession = URLSession(configuration: config)
        super.init()
    }

    /// 应用启动后静默延迟检查，之后每 24 小时自动检查一次
    func startAutomaticChecks() {
        autoCheckLoopTask?.cancel()
        autoCheckLoopTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            while !Task.isCancelled {
                guard let self else { return }
                if self.settings.autoCheckUpdates && !self.state.isBusy {
                    await self.checkForUpdates(userInitiated: false)
                }
                try? await Task.sleep(for: .seconds(60 * 60 * 24))
            }
        }
    }

    func checkForUpdates(userInitiated: Bool) async {
        guard !state.isBusy else { return }
        if userInitiated {
            state = .checking
        }

        var request = URLRequest(url: Self.latestReleaseAPIURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Miro/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await apiSession.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                if userInitiated {
                    state = .failed(message: L10n.t(.updateCheckFailed), candidate: nil)
                }
                return
            }

            let release = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
            guard let candidate = UpdateCandidate.from(release: release),
                  UpdateVersionComparator.isNewer(candidate.version, than: currentVersion) else {
                if userInitiated {
                    state = .upToDate(Date())
                }
                return
            }

            if !userInitiated && settings.skippedUpdateVersion == candidate.version {
                return
            }

            state = .available(candidate)
            if userInitiated || promptedVersionInSession != candidate.version {
                promptedVersionInSession = candidate.version
                onUpdateAvailable?(candidate)
            }
        } catch {
            if userInitiated {
                state = .failed(message: L10n.t(.updateCheckFailed), candidate: nil)
            }
        }
    }

    func startDownloadAndInstall(_ candidate: UpdateCandidate) {
        cancelDownload()
        downloadGeneration &+= 1
        let expectedGen = downloadGeneration

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MiroUpdate-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            state = .failed(message: error.localizedDescription, candidate: candidate)
            return
        }

        stagingDir = dir
        activeCandidate = candidate
        state = .downloading(candidate, progress: 0, receivedBytes: 0, totalBytes: candidate.zipAsset.size)

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 600
        let delegate = DownloadProgressDelegate(
            onProgress: { [weak self] written, expected in
                Task { @MainActor [weak self] in
                    guard let self, self.downloadGeneration == expectedGen else { return }
                    self.handleDownloadProgress(written: written, expected: expected)
                }
            },
            onFinish: { [weak self] tempLocation, httpStatusCode in
                if let code = httpStatusCode, !(200...299).contains(code) {
                    Task { @MainActor [weak self] in
                        guard let self, self.downloadGeneration == expectedGen else { return }
                        self.failUpdate(L10n.t(.updateDownloadFailed), candidate: candidate)
                    }
                    return
                }
                let copiedURL = dir.appendingPathComponent(candidate.zipAsset.name)
                do {
                    if FileManager.default.fileExists(atPath: copiedURL.path) {
                        try FileManager.default.removeItem(at: copiedURL)
                    }
                    try FileManager.default.moveItem(at: tempLocation, to: copiedURL)
                    Task { @MainActor [weak self] in
                        guard let self, self.downloadGeneration == expectedGen else { return }
                        await self.verifyAndInstall(zipURL: copiedURL, candidate: candidate, stagingDir: dir, generation: expectedGen)
                    }
                } catch {
                    Task { @MainActor [weak self] in
                        guard let self, self.downloadGeneration == expectedGen else { return }
                        self.failUpdate(error.localizedDescription, candidate: candidate)
                    }
                }
            },
            onError: { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self, self.downloadGeneration == expectedGen else { return }
                    if (error as? URLError)?.code == .cancelled { return }
                    self.failUpdate(L10n.t(.updateDownloadFailed), candidate: candidate)
                }
            }
        )

        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        downloadSession = session

        var request = URLRequest(url: candidate.zipAsset.browserDownloadURL)
        request.setValue("Miro/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let task = session.downloadTask(with: request)
        activeDownloadTask = task
        task.resume()
    }

    func cancelDownload() {
        downloadGeneration &+= 1
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
        cleanupStaging()

        if let candidate = activeCandidate {
            activeCandidate = nil
            state = .available(candidate)
        }
    }

    func skipVersion(_ version: String) {
        settings.skippedUpdateVersion = version
        cancelDownload()
        activeCandidate = nil
        state = .idle
    }

    func openReleasePage(for candidate: UpdateCandidate? = nil) {
        NSWorkspace.shared.open(candidate?.releasePageURL ?? Self.releasesPageURL)
    }

    // MARK: - 内部进度、校验与原子替换重启

    private func handleDownloadProgress(written: Int64, expected: Int64) {
        guard let candidate = activeCandidate else { return }
        let total = expected > 0 ? expected : max(candidate.zipAsset.size, 1)
        let ratio = min(max(Double(written) / Double(total), 0), 1)
        state = .downloading(candidate, progress: ratio, receivedBytes: written, totalBytes: total)
    }

    private func verifyAndInstall(zipURL: URL, candidate: UpdateCandidate, stagingDir: URL, generation: UInt64) async {
        guard downloadGeneration == generation else { return }
        activeDownloadTask = nil
        downloadSession?.finishTasksAndInvalidate()
        downloadSession = nil

        state = .verifying(candidate)

        do {
            // 1. 若 Release 附带 SHA256SUMS.txt，严格校验下载文件哈希
            if let checksumAsset = candidate.checksumAsset {
                var req = URLRequest(url: checksumAsset.browserDownloadURL)
                req.setValue("Miro/\(currentVersion)", forHTTPHeaderField: "User-Agent")
                let (manifestData, resp) = try await apiSession.data(for: req)
                guard downloadGeneration == generation else { return }
                guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let manifest = String(data: manifestData, encoding: .utf8),
                      let expectedHash = UpdateChecksumVerifier.expectedSHA256(forFileName: candidate.zipAsset.name, in: manifest) else {
                    throw UpdateError.checksumFailed
                }
                let actualHash = try await Task.detached(priority: .userInitiated) {
                    try UpdateChecksumVerifier.sha256Hex(ofFileAt: zipURL)
                }.value
                guard downloadGeneration == generation else { return }
                guard actualHash.lowercased() == expectedHash.lowercased() else {
                    throw UpdateError.checksumFailed
                }
            }

            // 2. 解压并校验新包 Bundle ID 与签名
            let extractDir = stagingDir.appendingPathComponent("extracted", isDirectory: true)
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

            let extractedApp = try await Task.detached(priority: .userInitiated) { () throws -> URL in
                try Self.runProcess("/usr/bin/ditto", arguments: ["-x", "-k", zipURL.path, extractDir.path])
                let appURL = try Self.locateAppBundle(in: extractDir)
                guard Bundle(url: appURL)?.bundleIdentifier == "com.xhorn.miro" else {
                    throw UpdateError.invalidBundle
                }
                try Self.runProcess("/usr/bin/codesign", arguments: ["--verify", "--strict", appURL.path])
                return appURL
            }.value
            guard downloadGeneration == generation else { return }

            // 3. 检查当前运行路径是否支持原位原子替换
            let currentAppURL = Bundle.main.bundleURL
            let parentDir = currentAppURL.deletingLastPathComponent()
            guard currentAppURL.pathExtension == "app",
                  FileManager.default.isWritableFile(atPath: parentDir.path) else {
                if let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                    let fallbackZip = downloadsDir.appendingPathComponent(candidate.zipAsset.name)
                    try? FileManager.default.removeItem(at: fallbackZip)
                    if (try? FileManager.default.copyItem(at: zipURL, to: fallbackZip)) != nil {
                        NSWorkspace.shared.activateFileViewerSelecting([fallbackZip])
                    }
                }
                throw UpdateError.installLocationNotWritable
            }

            state = .installing(candidate)
            let hadAXBeforeUpdate = SelectionCaptureManager.hasAccessibilityPermission(prompt: false) || settings.selectionOrbEnabled
            settings.pendingPostUpdatePermissionCheck = hadAXBeforeUpdate
            do {
                try launchAtomicReplaceScript(
                    currentAppPath: currentAppURL.path,
                    newAppPath: extractedApp.path,
                    stagingDir: stagingDir
                )
            } catch {
                settings.pendingPostUpdatePermissionCheck = false
                throw error
            }

            // 交给独立进程接管替换并拉起新版本，当前进程平滑退出
            self.stagingDir = nil
            self.activeCandidate = nil
            NSApp.terminate(nil)
        } catch let err as UpdateError {
            failUpdate(err.localizedMessage, candidate: candidate)
        } catch {
            failUpdate(L10n.t(.updateInstallFailed), candidate: candidate)
        }
    }

    private func launchAtomicReplaceScript(currentAppPath: String, newAppPath: String, stagingDir: URL) throws {
        let scriptURL = stagingDir.appendingPathComponent("apply_update.sh")
        let backupPath = stagingDir.appendingPathComponent("Miro.backup.app").path
        let pid = ProcessInfo.processInfo.processIdentifier

        let script = """
        #!/bin/bash
        set -u
        APP_PID="$1"
        TARGET_APP="$2"
        NEW_APP="$3"
        BACKUP_APP="$4"
        STAGE_DIR="$5"

        for _ in $(seq 1 100); do
            if ! kill -0 "$APP_PID" 2>/dev/null; then
                break
            fi
            sleep 0.1
        done

        if kill -0 "$APP_PID" 2>/dev/null; then
            rm -rf "$STAGE_DIR"
            exit 1
        fi

        rm -rf "$BACKUP_APP"
        if ! mv "$TARGET_APP" "$BACKUP_APP"; then
            open -n "$TARGET_APP" 2>/dev/null || true
            rm -rf "$STAGE_DIR"
            exit 1
        fi

        if ! mv "$NEW_APP" "$TARGET_APP"; then
            mv "$BACKUP_APP" "$TARGET_APP" 2>/dev/null || true
            open -n "$TARGET_APP" 2>/dev/null || true
            rm -rf "$STAGE_DIR"
            exit 1
        fi

        xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
        open "$TARGET_APP"
        sleep 1
        rm -rf "$STAGE_DIR"
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [scriptURL.path, "\(pid)", currentAppPath, newAppPath, backupPath, stagingDir.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private func failUpdate(_ message: String, candidate: UpdateCandidate?) {
        activeDownloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
        cleanupStaging()
        activeCandidate = nil
        state = .failed(message: message, candidate: candidate)
    }

    private func cleanupStaging() {
        if let dir = stagingDir {
            try? FileManager.default.removeItem(at: dir)
            stagingDir = nil
        }
    }

    nonisolated private static func locateAppBundle(in directory: URL) throws -> URL {
        let items = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        if let direct = items.first(where: { $0.pathExtension == "app" }) {
            return direct
        }
        throw UpdateError.invalidBundle
    }

    nonisolated private static func runProcess(_ launchPath: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError.invalidBundle
        }
    }
}

private enum UpdateError: Error {
    case checksumFailed
    case invalidBundle
    case installLocationNotWritable

    @MainActor var localizedMessage: String {
        switch self {
        case .checksumFailed: return L10n.t(.updateChecksumFailed)
        case .invalidBundle: return L10n.t(.updateInstallFailed)
        case .installLocationNotWritable: return L10n.t(.updateNotWritable)
        }
    }
}

private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private let onFinish: @Sendable (URL, Int?) -> Void
    private let onError: @Sendable (Error) -> Void

    init(
        onProgress: @escaping @Sendable (Int64, Int64) -> Void,
        onFinish: @escaping @Sendable (URL, Int?) -> Void,
        onError: @escaping @Sendable (Error) -> Void
    ) {
        self.onProgress = onProgress
        self.onFinish = onFinish
        self.onError = onError
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let statusCode = (downloadTask.response as? HTTPURLResponse)?.statusCode
        onFinish(location, statusCode)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            onError(error)
        }
    }
}
