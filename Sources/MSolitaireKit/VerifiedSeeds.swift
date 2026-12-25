// VerifiedSeeds.swift — 모든 배분에 쓰는 승리 검증 시드 풀.
//
// 각 시드는 `Solvability.solve`가 승리 경로를 찾은 판만 담는다.
// 일일 도전·오늘의 이벤트·무한 등반·자유 플레이·유콘 퍼즐은 모두 이 풀에서 시드를 고른다.
// `--audit-verified`로 전체 풀을 다시 감사한다.

import Foundation

public enum VerifiedSeedVariant: String, CaseIterable, Sendable {
    case klondike1 = "klondike.1"
    case klondike3 = "klondike.3"
    case freeCell = "freeCell"
    case spider1 = "spider.1"
    case spider2 = "spider.2"
    case spider4 = "spider.4"
    case pyramid = "pyramid"
    case triPeaks = "triPeaks"
    case yukon = "yukon"

    public init(kind: GameKind, options: GameOptions) {
        switch kind {
        case .klondike:
            self = options.klondikeDraw == 3 ? .klondike3 : .klondike1
        case .spider:
            switch options.spiderSuits {
            case 2: self = .spider2
            case 4: self = .spider4
            default: self = .spider1
            }
        case .freeCell: self = .freeCell
        case .pyramid: self = .pyramid
        case .triPeaks: self = .triPeaks
        case .yukon: self = .yukon
        }
    }

    public var kind: GameKind {
        switch self {
        case .klondike1, .klondike3: return .klondike
        case .freeCell: return .freeCell
        case .spider1, .spider2, .spider4: return .spider
        case .pyramid: return .pyramid
        case .triPeaks: return .triPeaks
        case .yukon: return .yukon
        }
    }

    public var options: GameOptions {
        switch self {
        case .klondike3: return GameOptions(klondikeDraw: 3, spiderSuits: 1)
        case .spider2: return GameOptions(klondikeDraw: 1, spiderSuits: 2)
        case .spider4: return GameOptions(klondikeDraw: 1, spiderSuits: 4)
        default: return .standard
        }
    }
}

public enum VerifiedSeeds {
    /// 게임·옵션 조합별로 미리 풀어 본 시드 목록.
    public static let pools: [VerifiedSeedVariant: [UInt64]] = [
        .klondike1: [
            6535464107062365105, 6535466306085621527, 6535468505108877950, 6535470704132134371,
            14695015184365034138, 740839760020100766, 8074929551365563304, 11936197143535330449,
            5365207371778549153, 16748042150639250711, 9226555499897284956, 5123298562269585948,
            4621223712150016625, 11311692616498074493, 3308008301884663803, 1992507191810164347,
            1992506092298536136, 1992511589856677191, 4466184758696230677, 4465197397254286424,
            4465203994324055690, 4465190800184517158, 4464351872812381390, 4464354071835637812,
        ],
        .klondike3: [
            6535465206573993315, 6535467405597249737, 6535469604620506162, 6535471803643762582,
            18269265927549154922, 17374358016948116602, 698333627232510363, 698340224302279629,
            698323731627856464, 6852283245093445051, 6852284344605073262, 6852285444116701473,
            6852288742651586106, 6778661045994635027, 6778663245017891449, 6778664344529519660,
            2551516022876974832, 2551519321411859465,
        ],
        .freeCell: [
            3995941177287178031, 3995940077775549820, 3995943376310434453, 3995942276798806242,
            3995936779240665188, 3995935679729036976, 3995938978263921609, 3995937878752293398,
            740840859531728975, 2553760268577351010, 11936198243046958657, 5365208471290177363,
            16748043250150878919, 4621222612638388412, 18269273624130552397, 6908752095315541757,
            17374359116459744812, 8372229465755893178, 14828140255218325725, 14828138056195069303,
            14828136956683441092, 14828135857171812881, 14828133658148556459, 14828132558636928248,
        ],
        .spider1: [
            331836950200639744, 331840248735524377, 331843547270409010, 14695019582411546980,
            8074933949412076148, 9226559897943797799, 5123294164223073102, 11311688218451561649,
            3308012699931176645, 11208293824340067537, 11208292724828439326, 11208291625316811115,
            11208290525805182904, 11208298222386580381, 11208297122874952170, 11208296023363323959,
            11208294923851695748, 11208285028247041849, 11208283928735413638, 5559708452457604906,
        ],
        .spider2: [
            331838049712267955, 331839149223896169, 331841348247152588, 331842447758780800,
            331844646782037221, 740837560996844347, 2553761368088979223, 11936199342558586873,
            5365213968848318419, 16748039951615994286, 4621221513126760201, 6908750995803913546,
            8372230565267521387, 9381643271040709568, 9381644370552337779, 9381645470063965990,
            9381646569575594201, 9381647669087222412, 9381648768598850623, 9381649868110478834,
        ],
        .spider4: [
            73076, 148367, 281583, 326220,
            353511, 397570, 418206, 451006,
            458834, 507561, 585901,
        ],
        .pyramid: [
            1733465092872656137, 1733463993361027924, 1733467291895912558, 1733466192384284347,
            1733460694826143291, 1733459595314515081, 1733462893849399713, 1733461794337771502,
            14695020681923175191, 2553758069554094589, 8074935048923704360, 9226558798432169590,
            5123295263734701313, 18269269226084039553, 11311687118939933438, 3308011600419548434,
            6908749896292285338, 17374354718413231973, 8372231664779149598, 14168036716519228965,
            14168033417984344332, 14168041114565741809, 14168040015054113598, 17012474878861895138,
        ],
        .triPeaks: [
            3933090214322102530, 3933091313833730741, 3933088015298846110, 3933089114810474319,
            3933085816275589687, 3933086915787217897, 3933083617252333264, 3933084716763961475,
            14695021781434803402, 740841959043357188, 2553759169065722801, 8074936148435332570,
            11936194944512074026, 5365209570801805575, 16748044349662507131, 9226562096967054221,
            5123291965199816680, 4621225911173273045, 18269268126572411342, 11311686019428305227,
            3308010500907920223, 6908748796780657124, 17374355817924860179, 8372232764290777809,
        ],
        .yukon: [
            14695022880946431618, 740843058554985398, 2553755870530838167, 8074937247946960783,
            11936196044023702245, 5365210670313433788, 16748045449174135347, 9226560997455426012,
            5123293064711444891, 4621224811661644834, 18269267027060783131, 11311684919916677016,
            3308009401396292012, 6908747697269028913, 17374356917436488390, 8372233863802406020,
            7014296129395326347, 7014295029883698136, 7014298328418582769, 7014297228906954558,
            7014300527441839191, 7014299427930210980, 7014302726465095613, 7014301626953467402,
        ],
    ]

    public static func pool(for variant: VerifiedSeedVariant) -> [UInt64] {
        pools[variant] ?? []
    }

    public static func pool(kind: GameKind, options: GameOptions = .standard) -> [UInt64] {
        pool(for: VerifiedSeedVariant(kind: kind, options: options))
    }

    public static func count(for variant: VerifiedSeedVariant) -> Int {
        pool(for: variant).count
    }

    public static func count(kind: GameKind, options: GameOptions = .standard) -> Int {
        count(for: VerifiedSeedVariant(kind: kind, options: options))
    }

    /// 풀에서 결정적으로 하나를 고른다(큰 인덱스는 한 바퀴 돌아 순환).
    public static func seed(for variant: VerifiedSeedVariant, index: UInt64) -> UInt64 {
        let list = pool(for: variant)
        precondition(!list.isEmpty, "검증 시드 풀이 비어 있음: \(variant.rawValue)")
        return list[Int(index % UInt64(list.count))]
    }

    public static func seed(kind: GameKind, options: GameOptions = .standard,
                            index: UInt64) -> UInt64 {
        seed(for: VerifiedSeedVariant(kind: kind, options: options), index: index)
    }

    /// 자유 플레이용 무작위 선택. 반환되는 판은 항상 풀 수 있다.
    public static func randomSeed(kind: GameKind, options: GameOptions = .standard) -> UInt64 {
        let list = pool(kind: kind, options: options)
        precondition(!list.isEmpty, "검증 시드 풀이 비어 있음: \(kind.rawValue)")
        return list[Int.random(in: 0..<list.count)]
    }
}
