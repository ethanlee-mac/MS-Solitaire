// ContentBook.swift — 생성된 게임 콘텐츠의 랜덤 시드 원장.
//
// 앱의 모든 도전 콘텐츠(일일 도전·이벤트·보물·임무·변형·컬렉션·주간·앨범·퍼즐·등반)는
// 날짜나 id로 시드를 다시 계산하지 않는다. 이 원장에서 키마다 처음 한 번 랜덤 시드를
// 만들어 `content.json`에 저장하고, 이후에는 같은 키에 항상 같은 시드를 돌려준다.
// 따라서 한 번 만든 게임은 초기화 전까지 바뀌지 않는다.
// 모든 데이터 초기화는 원장을 비우고 현재 콘텐츠의 키를 다시 만들어
// 오늘의 도전까지 전부 새 랜덤 판이 되게 한다.

import Foundation
import MSolitaireKit

final class ContentBook: @unchecked Sendable {
    static let shared = ContentBook()

    private let lock = NSLock()
    private var seeds: [String: UInt64] = [:]
    private var dirty = false
    private var boundURL: URL?
    private var changeCount = 0
    private var batchDepth = 0

    /// 테스트·자체 검사에서 결정적 시드를 주입할 때 쓴다. 실제 앱은 시스템 난수를 쓴다.
    var generator: () -> UInt64 = { UInt64.random(in: 1...UInt64.max) }

    /// 원장 내용이 바뀔 때(로드·초기화) 증가한다. 화면·카탈로그 캐시 무효화 키로 쓴다.
    var generation: Int {
        lock.lock()
        defer { lock.unlock() }
        return changeCount
    }

    var isDirty: Bool {
        lock.lock()
        defer { lock.unlock() }
        return dirty
    }

    var seedCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return seeds.count
    }

    /// 키의 시드를 돌려준다. 처음 보는 키면 랜덤으로 만들어 저장한다.
    func seed(_ key: String) -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        if let value = seeds[key] { return value }
        var value = generator()
        if value == 0 { value = 1 }
        seeds[key] = value
        dirty = true
        if batchDepth == 0, let url = boundURL {
            _ = writeLocked(to: url)
        }
        return value
    }

    /// 저장된 시드가 있으면 읽기만 한다(새로 만들지 않음). 검사·진단용.
    func existingSeed(_ key: String) -> UInt64? {
        lock.lock()
        defer { lock.unlock() }
        return seeds[key]
    }

    /// 키별 시드에서 독립적인 파생 시드를 만든다(게임 선택·목표·픽 등).
    static func derive(_ seed: UInt64, salt: UInt64) -> UInt64 {
        var z = seed ^ (salt &* 0x9E37_79B9_7F4A_7C15)
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return z == 0 ? 1 : z
    }

    /// 키의 랜덤 시드에서 0..<count 범위 정수를 고르고, 키는 저장한다.
    func pick(_ key: String, count: Int, salt: UInt64 = 0) -> Int {
        guard count > 0 else { return 0 }
        return Int(Self.derive(seed(key), salt: salt) % UInt64(count))
    }

    /// 검증 시드 풀에서 무작위 원소를 고른다. 풀이 비면 파생 시드로 폴백한다.
    static func pickVerified(_ random: UInt64, kind: GameKind,
                             options: GameOptions) -> UInt64 {
        let list = VerifiedSeeds.pool(kind: kind, options: options)
        guard !list.isEmpty else { return random == 0 ? 1 : random }
        return list[Int(random % UInt64(list.count))]
    }

    /// 키의 랜덤 시드로 검증 시드 풀에서 하나를 고른다(키 저장 포함).
    func verifiedSeed(_ key: String, kind: GameKind,
                      options: GameOptions = .standard) -> UInt64 {
        Self.pickVerified(seed(key), kind: kind, options: options)
    }

    /// 키의 랜덤 시드에서 파생한 검증 시드. 같은 키에서 게임·목표를 나눌 때 쓴다.
    func verifiedSeed(_ key: String, kind: GameKind, options: GameOptions,
                      salt: UInt64) -> UInt64 {
        Self.pickVerified(Self.derive(seed(key), salt: salt),
                          kind: kind, options: options)
    }

    /// 여러 키를 한꺼번에 만들 때는 파일을 마지막에 한 번만 쓴다.
    func transaction<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        batchDepth += 1
        lock.unlock()
        defer {
            lock.lock()
            batchDepth -= 1
            let shouldFlush = batchDepth == 0 && dirty
            let url = boundURL
            lock.unlock()
            if shouldFlush, let url {
                _ = flush(to: url)
            }
        }
        return try body()
    }

    /// 데이터 폴더가 바뀌면(테스트·스냅숏) 그 폴더의 `content.json`을 읽는다.
    /// 같은 폴더를 다시 열면 메모리의 최신 원장을 그대로 유지한다.
    /// 손상된 파일은 덮어쓰지 않고 `content.json.corrupt-<타임스탬프>`로 보존한다.
    @discardableResult
    func bind(to url: URL) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard boundURL != url else { return nil }
        boundURL = url
        changeCount += 1
        dirty = false
        guard FileManager.default.fileExists(atPath: url.path) else {
            seeds = [:]
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([String: UInt64].self, from: data)
            seeds = decoded.filter { $0.value != 0 }
            return nil
        } catch {
            seeds = [:]
            let stamp = Int(Date().timeIntervalSince1970)
            var backup = url.appendingPathExtension("corrupt-\(stamp)")
            var suffix = 2
            while FileManager.default.fileExists(atPath: backup.path) {
                backup = url.appendingPathExtension("corrupt-\(stamp)-\(suffix)")
                suffix += 1
            }
            do {
                try FileManager.default.moveItem(at: url, to: backup)
                return "quarantine \(url.lastPathComponent) -> \(backup.lastPathComponent) (decode)"
            } catch {
                return "quarantine \(url.lastPathComponent) failed: \(error)"
            }
        }
    }

    /// 모든 콘텐츠를 잊는다. 다음 `seed(_:)`는 새 랜덤 시드를 만든다.
    /// 비운 원장을 디스크에 즉시 반영해, 뒤이은 생성·저장이 실패하거나
    /// 중간에 종료돼도 옛 콘텐츠가 남지 않게 한다. 쓰기 실패 시 dirty를 유지해
    /// 다음 flush에서 다시 시도한다.
    func reset() {
        lock.lock()
        defer { lock.unlock() }
        seeds = [:]
        dirty = true
        changeCount += 1
        if let url = boundURL, writeLocked(to: url) {
            dirty = false
        }
    }

    func snapshot() -> [String: UInt64] {
        lock.lock()
        defer { lock.unlock() }
        return seeds
    }

    /// 원장이 바뀌었으면 JSON으로 저장한다. 저장 성공 시에만 dirty를 내린다.
    @discardableResult
    func flush(to url: URL) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard dirty || boundURL != url else { return true }
        let ok = writeLocked(to: url)
        if ok { boundURL = url }
        return ok
    }

    private func writeLocked(to url: URL) -> Bool {
        do {
            let data = try JSONEncoder().encode(seeds)
            try data.write(to: url, options: [.atomic])
            dirty = false
            return true
        } catch {
            return false
        }
    }
}
