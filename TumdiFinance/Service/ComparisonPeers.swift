import Foundation

/// A share, ETF or index the person has saved or compares against.
nonisolated struct SavedInstrument: Codable, Hashable, Identifiable, Sendable {
    let symbol: String
    let name: String
    var id: String { symbol }

    static let sp500 = SavedInstrument(symbol: "^GSPC", name: "S&P 500")
    static let nasdaq100 = SavedInstrument(symbol: "^NDX", name: "Nasdaq-100")
    static let dax = SavedInstrument(symbol: "^GDAXI", name: "DAX")
    static let nifty50 = SavedInstrument(symbol: "^NSEI", name: "Nifty 50")
    static let ftse100 = SavedInstrument(symbol: "^FTSE", name: "FTSE 100")
    static let semiconductors = SavedInstrument(symbol: "^SOX", name: "PHLX Semiconductor")
    static let healthCare = SavedInstrument(symbol: "^SP500-35", name: "S&P 500 Health Care")
    static let commonIndices = [sp500, nasdaq100, semiconductors, healthCare, dax, nifty50, ftse100]
}

/// The person's own choices for one instrument. A slot they never touched stays automatic.
nonisolated struct PeerOverride: Codable, Equatable, Sendable {
    var indexChosen = false
    var index: SavedInstrument?
    var competitorChosen = false
    var competitor: SavedInstrument?
}

/// What Yahoo's search says about a company.
nonisolated struct CompanyProfile: Sendable {
    let symbol: String
    let name: String
    let type: String
    let exchange: String
    let sector: String
    let industry: String
}

nonisolated struct CompetitorCandidate: Sendable {
    enum Kind: String, Sendable {
        case competitor = "Competitor"
        case related = "Related company"
        case sectorLeader = "Sector leader"
    }
    let symbol: String
    let kind: Kind
}

/// Candidates in order of preference; the first one with price history is used.
nonisolated struct PeerSuggestion: Sendable {
    let indices: [SavedInstrument]
    let competitors: [CompetitorCandidate]
}

nonisolated enum PeerFinder {
    /// Keys are Yahoo industry names reduced to their letters.
    private static let leaders: [String: [String]] = [
        "semiconductors": ["AMD", "NVDA", "AVGO", "INTC", "TSM", "QCOM"],
        "semiconductorequipmentmaterials": ["AMAT", "ASML", "LRCX", "KLAC"],
        "drugmanufacturersgeneral": ["LLY", "NVO", "JNJ", "MRK", "PFE"],
        "drugmanufacturersspecialtygeneric": ["TEVA", "ZTS"],
        "biotechnology": ["VRTX", "REGN", "AMGN", "GILD"],
        "medicaldevices": ["ABT", "MDT", "SYK", "BSX"],
        "medicalinstrumentssupplies": ["ISRG", "BDX"],
        "healthcareplans": ["UNH", "ELV", "CI"],
        "diagnosticsresearch": ["TMO", "DHR"],
        "consumerelectronics": ["AAPL", "SONY"],
        "softwareinfrastructure": ["MSFT", "ORCL"],
        "softwareapplication": ["CRM", "SAP", "ADBE", "INTU"],
        "informationtechnologyservices": ["ACN", "IBM"],
        "computerhardware": ["DELL", "HPQ"],
        "communicationequipment": ["CSCO", "NOK", "ERIC"],
        "internetcontentinformation": ["GOOGL", "META", "PINS"],
        "internetretail": ["AMZN", "BABA", "EBAY"],
        "entertainment": ["DIS", "NFLX", "SPOT"],
        "electronicgamingmultimedia": ["TTWO", "NTDOY", "SONY"],
        "telecomservices": ["VZ", "T", "TMUS", "DTE.DE"],
        "automanufacturers": ["TM", "TSLA", "GM", "F"],
        "autoparts": ["APTV", "MGA"],
        "banksdiversified": ["JPM", "BAC", "WFC", "C"],
        "banksregional": ["USB", "PNC", "TFC"],
        "capitalmarkets": ["GS", "MS", "SCHW"],
        "assetmanagement": ["BLK", "BX"],
        "creditservices": ["V", "MA", "AXP"],
        "financialdatastockexchanges": ["SPGI", "MCO", "ICE"],
        "insurancediversified": ["ALV.DE", "AIG"],
        "insurancepropertycasualty": ["PGR", "ALL", "TRV"],
        "insurancelife": ["MET", "PRU"],
        "insurancereinsurance": ["MUV2.DE", "HNR1.DE"],
        "oilgasintegrated": ["XOM", "CVX", "SHEL", "BP"],
        "oilgasep": ["COP", "EOG"],
        "oilgasequipmentservices": ["SLB", "HAL", "BKR"],
        "oilgasrefiningmarketing": ["MPC", "PSX", "VLO"],
        "oilgasmidstream": ["ENB", "EPD"],
        "discountstores": ["WMT", "COST", "TGT"],
        "beveragesnonalcoholic": ["KO", "PEP", "MNST"],
        "beveragesbrewers": ["BUD", "HEIA.AS"],
        "beverageswineriesdistilleries": ["DEO", "BF-B"],
        "packagedfoods": ["NSRGY", "MDLZ", "GIS"],
        "householdpersonalproducts": ["PG", "UL", "CL"],
        "tobacco": ["PM", "MO", "BTI"],
        "restaurants": ["MCD", "SBUX", "CMG"],
        "footwearaccessories": ["NKE", "ADS.DE", "DECK"],
        "apparelretail": ["TJX", "ROST"],
        "luxurygoods": ["MC.PA", "RMS.PA"],
        "homeimprovementretail": ["HD", "LOW"],
        "travelservices": ["BKNG", "EXPE", "ABNB"],
        "lodging": ["MAR", "HLT"],
        "airlines": ["DAL", "UAL", "LHA.DE"],
        "aerospacedefense": ["BA", "AIR.PA", "RTX", "LMT"],
        "railroads": ["UNP", "CSX"],
        "integratedfreightlogistics": ["UPS", "FDX", "DHL.DE"],
        "specialtyindustrialmachinery": ["HON", "SIE.DE", "ETN"],
        "conglomerates": ["HON", "MMM"],
        "farmheavyconstructionmachinery": ["CAT", "DE"],
        "specialtychemicals": ["LIN", "SHW", "ECL"],
        "chemicals": ["BAS.DE", "DOW"],
        "steel": ["NUE", "MT"],
        "gold": ["NEM", "AEM"],
        "otherindustrialmetalsmining": ["BHP", "RIO"],
        "utilitiesregulatedelectric": ["NEE", "DUK", "SO"],
        "utilitiesdiversified": ["EOAN.DE", "RWE.DE"],
        "utilitiesrenewable": ["BEP", "ORSTED.CO"],
        "reitspecialty": ["AMT", "EQIX"],
        "reitindustrial": ["PLD"],
        "reitretail": ["O", "SPG"],
        "residentialconstruction": ["DHI", "LEN"],
        "solar": ["FSLR", "ENPH"],
        "wastemanagement": ["WM", "RSG"]
    ]

    /// Home-market competitors for shares listed in India.
    private static let indianLeaders: [String: [String]] = [
        "banksregional": ["HDFCBANK.NS", "ICICIBANK.NS", "SBIN.NS", "AXISBANK.NS"],
        "informationtechnologyservices": ["TCS.NS", "INFY.NS", "HCLTECH.NS", "WIPRO.NS"],
        "drugmanufacturersspecialtygeneric": ["SUNPHARMA.NS", "DRREDDY.NS", "CIPLA.NS"],
        "automanufacturers": ["MARUTI.NS", "M&M.NS"],
        "oilgasrefiningmarketing": ["RELIANCE.NS", "IOC.NS"],
        "oilgasintegrated": ["ONGC.NS", "RELIANCE.NS"],
        "householdpersonalproducts": ["HINDUNILVR.NS", "DABUR.NS"],
        "packagedfoods": ["NESTLEIND.NS", "BRITANNIA.NS"],
        "tobacco": ["ITC.NS", "GODFRYPHLP.NS"],
        "telecomservices": ["BHARTIARTL.NS", "IDEA.NS"],
        "steel": ["TATASTEEL.NS", "JSWSTEEL.NS"],
        "buildingmaterials": ["ULTRACEMCO.NS", "AMBUJACEM.NS"],
        "creditservices": ["BAJFINANCE.NS", "SHRIRAMFIN.NS"]
    ]

    private static let sectorLeaders: [String: [String]] = [
        "technology": ["MSFT", "AAPL"], "healthcare": ["LLY", "JNJ"],
        "financialservices": ["JPM", "BAC"], "consumercyclical": ["AMZN", "HD"],
        "consumerdefensive": ["WMT", "PG"], "communicationservices": ["GOOGL", "META"],
        "industrials": ["CAT", "HON"], "energy": ["XOM", "CVX"],
        "basicmaterials": ["LIN", "BHP"], "utilities": ["NEE", "DUK"], "realestate": ["PLD", "AMT"]
    ]

    private static let sectorIndices: [String: SavedInstrument] = [
        "technology": SavedInstrument(symbol: "^SP500-45", name: "S&P 500 Information Technology"),
        "healthcare": .healthCare,
        "financialservices": SavedInstrument(symbol: "^SP500-40", name: "S&P 500 Financials"),
        "consumercyclical": SavedInstrument(symbol: "^SP500-25", name: "S&P 500 Consumer Discretionary"),
        "consumerdefensive": SavedInstrument(symbol: "^SP500-30", name: "S&P 500 Consumer Staples"),
        "communicationservices": SavedInstrument(symbol: "^SP500-50", name: "S&P 500 Communication Services"),
        "industrials": SavedInstrument(symbol: "^SP500-20", name: "S&P 500 Industrials"),
        "energy": SavedInstrument(symbol: "^SP500-10", name: "S&P 500 Energy"),
        "basicmaterials": SavedInstrument(symbol: "^SP500-15", name: "S&P 500 Materials"),
        "utilities": SavedInstrument(symbol: "^SP500-55", name: "S&P 500 Utilities"),
        "realestate": SavedInstrument(symbol: "^SP500-60", name: "S&P 500 Real Estate")
    ]

    private static let indianSectorIndices: [String: SavedInstrument] = [
        "technology": SavedInstrument(symbol: "^CNXIT", name: "Nifty IT"),
        "healthcare": SavedInstrument(symbol: "^CNXPHARMA", name: "Nifty Pharma"),
        "financialservices": SavedInstrument(symbol: "^NSEBANK", name: "Nifty Bank"),
        "consumerdefensive": SavedInstrument(symbol: "^CNXFMCG", name: "Nifty FMCG"),
        "energy": SavedInstrument(symbol: "^CNXENERGY", name: "Nifty Energy"),
        "basicmaterials": SavedInstrument(symbol: "^CNXMETAL", name: "Nifty Metal"),
        "realestate": SavedInstrument(symbol: "^CNXREALTY", name: "Nifty Realty")
    ]

    static func key(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter })
    }

    static func isIndian(_ symbol: String) -> Bool {
        symbol.hasSuffix(".NS") || symbol.hasSuffix(".BO")
    }

    /// The main index of the market the share is listed on.
    static func listingIndex(symbol: String, exchange: String) -> SavedInstrument {
        let suffixes: [(String, SavedInstrument)] = [
            (".NS", .nifty50), (".BO", SavedInstrument(symbol: "^BSESN", name: "BSE Sensex")),
            (".DE", .dax), (".L", .ftse100),
            (".PA", SavedInstrument(symbol: "^FCHI", name: "CAC 40")),
            (".AS", SavedInstrument(symbol: "^AEX", name: "AEX")),
            (".SW", SavedInstrument(symbol: "^SSMI", name: "Swiss Market Index")),
            (".CO", SavedInstrument(symbol: "^OMXC25", name: "OMX Copenhagen 25")),
            (".ST", SavedInstrument(symbol: "^OMX", name: "OMX Stockholm 30")),
            (".T", SavedInstrument(symbol: "^N225", name: "Nikkei 225")),
            (".HK", SavedInstrument(symbol: "^HSI", name: "Hang Seng")),
            (".TO", SavedInstrument(symbol: "^GSPTSE", name: "S&P/TSX")),
            (".AX", SavedInstrument(symbol: "^AXJO", name: "S&P/ASX 200"))
        ]
        if let match = suffixes.first(where: { symbol.hasSuffix($0.0) }) { return match.1 }
        if ["NMS", "NGM", "NCM"].contains(exchange) {
            return SavedInstrument(symbol: "^IXIC", name: "Nasdaq Composite")
        }
        return .sp500
    }

    static func suggestion(symbol: String, profile: CompanyProfile?, related: [String]) -> PeerSuggestion {
        // Indices and funds have no competitor; compare them with the broad market.
        if symbol.hasPrefix("^") || (profile.map { $0.type != "EQUITY" } ?? false) {
            return PeerSuggestion(indices: symbol == SavedInstrument.sp500.symbol ? [] : [.sp500], competitors: [])
        }

        let industry = key(profile?.industry ?? "")
        let sector = key(profile?.sector ?? "")
        let indian = isIndian(symbol)

        var indices: [SavedInstrument] = []
        if symbol == "NFLX" {
            indices.append(.nasdaq100)
        } else if indian {
            if industry == "automanufacturers" {
                indices.append(SavedInstrument(symbol: "^CNXAUTO", name: "Nifty Auto"))
            } else if let index = indianSectorIndices[sector] {
                indices.append(index)
            }
        } else if industry.hasPrefix("semiconductor") {
            indices.append(.semiconductors)
        } else if industry == "biotechnology" {
            indices.append(SavedInstrument(symbol: "^NBI", name: "Nasdaq Biotechnology"))
        } else if let index = sectorIndices[sector] {
            indices.append(index)
        }
        // Used when there is no sector index or Yahoo has no data for it.
        indices.append(listingIndex(symbol: symbol, exchange: profile?.exchange ?? ""))

        let base = symbol.split(separator: ".").first.map(String.init) ?? symbol
        var seen: Set<String> = []
        var competitors: [CompetitorCandidate] = []
        func add(_ symbols: [String], _ kind: CompetitorCandidate.Kind) {
            for candidate in symbols {
                let other = candidate.split(separator: ".").first.map(String.init) ?? candidate
                if other != base && !candidate.hasPrefix("^") && seen.insert(candidate).inserted {
                    competitors.append(CompetitorCandidate(symbol: candidate, kind: kind))
                }
            }
        }
        if indian { add(indianLeaders[industry] ?? [], .competitor) }
        add(leaders[industry] ?? [], .competitor)
        add(related, .related)
        add(sectorLeaders[sector] ?? [], .sectorLeader)
        return PeerSuggestion(indices: indices, competitors: competitors)
    }

    /// True when two listings belong to the same company, such as NVO and NOVO-B.CO.
    static func isSameCompany(_ first: String, _ second: String) -> Bool {
        let legal: Set<String> = ["inc", "corp", "corporation", "company", "co", "plc", "ag", "se",
                                  "as", "ltd", "limited", "nv", "sa", "the"]
        func words(_ name: String) -> [String] {
            name.lowercased()
                .filter { $0.isLetter || $0.isNumber || $0 == " " }
                .split(separator: " ").map(String.init)
                .filter { !legal.contains($0) }
        }
        let a = words(first), b = words(second)
        return !a.isEmpty && Array(a.prefix(2)) == Array(b.prefix(2))
    }
}
