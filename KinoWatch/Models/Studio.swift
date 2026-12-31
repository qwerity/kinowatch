import Foundation

/// Whether a studio's series or movies are listed.
enum StudioMedia: String, CaseIterable, Identifiable, Sendable {
    case series, movies

    var id: String { rawValue }
    var title: String { self == .series ? "Series" : "Movies" }
    /// The TMDB path component for this kind of title.
    var tmdbPath: String { self == .series ? "tv" : "movie" }
}

/// Orders for a studio's titles.
enum StudioSort: String, CaseIterable, Identifiable, Sendable {
    case popular, newest, rating

    var id: String { rawValue }

    var title: String {
        switch self {
        case .popular: "Popular"
        case .newest: "Newest"
        case .rating: "Rating"
        }
    }
}

/// A network, streaming service or film studio, with the TMDB ids that list its titles.
struct Studio: Identifiable, Hashable, Sendable {
    enum Source: Hashable, Sendable {
        /// TMDB networks (series only).
        case networks([Int])
        /// TMDB production companies.
        case companies([Int])
        /// `netflix-movies.json`: TMDB doesn't record which movies are Netflix's.
        case netflixMovies
        /// A ranking across all studios.
        case chart(Chart)
    }

    let title: String
    /// Path of the logo on TMDB's image server.
    var logo: String? = nil
    var series: Source? = nil
    var movies: Source? = nil

    var id: String { title }
    var logoURL: URL? { logo.flatMap { URL(string: "https://image.tmdb.org/t/p/w300\($0)") } }
    var media: [StudioMedia] { StudioMedia.allCases.filter { source(for: $0) != nil } }

    func source(for media: StudioMedia) -> Source? { media == .series ? series : movies }

    /// Whether the list comes in its own order, so it can't be sorted.
    var isChart: Bool { if case .chart = series ?? movies { true } else { false } }
}

/// TMDB rankings to find something to watch: a sidebar section on the Mac, Browse tiles on iOS.
enum Chart: String, CaseIterable, Identifiable, Sendable {
    case trending, streaming, imdbPopular, popular, best, topRated, imdbTop

    /// The charts this build can load, given a `StudioMatcher`. IMDb's Top 250 takes the place of TMDB's ratings when
    /// there is an MDBList key.
    static let available: [Chart] = allCases.filter {
        switch $0 {
        case .trending, .popular, .best: true
        case .topRated: MDBListClient.shared == nil
        case .streaming, .imdbPopular, .imdbTop: MDBListClient.shared != nil
        }
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trending: "Trending This Week"
        case .streaming: "Streaming Now"
        case .imdbPopular: "Popular on IMDb"
        case .popular: "Popular This Year"
        case .best: "Best of the Year"
        case .topRated: "Top Rated"
        case .imdbTop: "IMDb Top 250"
        }
    }

    var icon: String {
        switch self {
        case .trending: "flame"
        case .streaming: "play.tv"
        case .imdbPopular: "person.3"
        case .popular: "chart.line.uptrend.xyaxis"
        case .best: "star"
        case .topRated, .imdbTop: "trophy"
        }
    }

    /// The chart as a page with series and movies.
    var studio: Studio { Studio(title: title, series: .chart(self), movies: .chart(self)) }
}

/// A set of studios with its own page: a sidebar entry on the Mac, a Browse tile on iOS.
struct StudioGroup: Identifiable, Hashable, Sendable {
    let title: String
    let icon: String
    let studios: [Studio]
    var id: String { title }

    static let all = [
        StudioGroup(title: "Streaming", icon: "play.rectangle.on.rectangle", studios: [
            Studio(title: "Apple TV+", logo: "/bngHRFi794mnMq34gfVcm9nDxN1.png", series: .networks([2552]), movies: .companies([194232])),
            Studio(title: "Netflix", logo: "/wwemzKWzjKYJFfCeiB57q3r4Bcm.png", series: .networks([213]), movies: .netflixMovies),
            Studio(title: "HBO", logo: "/tuomPhY2UtuPTqqFnKMVHvSb724.png", series: .networks([49]), movies: .companies([3268, 7429, 14914])),
            Studio(title: "HBO Max", logo: "/nmU0UMDJB3dRRQSTUqawzF2Od1a.png", series: .networks([3186, 8304])),
            Studio(title: "Amazon Prime Video", logo: "/w7HfLNm9CWwRmAMU58udl2L7We7.png", series: .networks([1024]), movies: .companies([20580, 210099])),
            Studio(title: "Disney+", logo: "/1edZOYAfoyZyZ3rklNSiUpXX30Q.png", series: .networks([2739])),
            Studio(title: "Hulu", logo: "/pqUTCleNUiTLAVlelGxUgWn1ELh.png", series: .networks([453])),
            Studio(title: "Paramount+", logo: "/fi83B1oztoS47xxcemFdPMhIzK.png", series: .networks([4330])),
            Studio(title: "Peacock", logo: "/gIAcGTjKKr0KOHL5s4O36roJ8p7.png", series: .networks([3353])),
            Studio(title: "SkyShowtime", logo: "/4Ib1GVc6ZMfhFJStM5xTxjbHqtY.png", series: .networks([5944])),
            Studio(title: "Viaplay", logo: "/zs2yhnfMzRLoRtZgGRf41mqrLL0.png", series: .networks([2869, 1585, 2406, 6653])),
        ]),
        StudioGroup(title: "TV Channels", icon: "tv.and.mediabox", studios: [
            Studio(title: "Showtime", logo: "/257LvQnSLHJAWf6rtJjJbxRkJhL.png", series: .networks([67]), movies: .companies([4343])),
            Studio(title: "STARZ", logo: "/qx3Y9LCaK4mq1ykFuDIfjshlo3U.png", series: .networks([318])),
            Studio(title: "FX", logo: "/aexGjtcs42DgRtZh7zOxayiry4J.png", series: .networks([88])),
            Studio(title: "AMC", logo: "/pmvRmATOCaDykE6JrVoeYxlFHw3.png", series: .networks([174])),
            Studio(title: "Syfy", logo: "/iYfrkobwDhTOFJ4AXYPSLIEeaAT.png", series: .networks([77])),
            Studio(title: "The CW", logo: "/hEpcdJ4O6eitG9ADSnDXNUrlovS.png", series: .networks([71])),
            Studio(title: "NBC", logo: "/cm111bsDVlYaC1foL0itvEI4yLG.png", series: .networks([6])),
            Studio(title: "ABC", logo: "/2uy2ZWcplrSObIyt4x0Y9rkG6qO.png", series: .networks([2])),
            Studio(title: "CBS", logo: "/wju8KhOUsR5y4bH9p3Jc50hhaLO.png", series: .networks([16])),
            Studio(title: "FOX", logo: "/1DSpHrWyOORkL9N2QHX7Adt31mQ.png", series: .networks([19])),
            Studio(title: "USA Network", logo: "/g1e0H0Ka97IG5SyInMXdJkHGKiH.png", series: .networks([30])),
            Studio(title: "TNT", logo: "/6ISsKwa2XUhSC6oBtHZjYf6xFqv.png", series: .networks([41])),
            Studio(title: "National Geographic", logo: "/q9rPBG1rHbUjII1Qn98VG2v7cFa.png", series: .networks([43]), movies: .companies([7521])),
            Studio(title: "Discovery", logo: "/tmttRFo2OiXQD0EHMxxlw8EzUuZ.png", series: .networks([64])),
            Studio(title: "History", logo: "/9fGgdJz17aBX7dOyfHJtsozB7bf.png", series: .networks([65])),
        ]),
        StudioGroup(title: "Film Studios", icon: "movieclapper", studios: [
            Studio(title: "Walt Disney Pictures", logo: "/wdrCwmRnLFJhEoH8GSfymY85KHT.png", movies: .companies([2])),
            Studio(title: "Marvel Studios", logo: "/mIkZDuulwMPzESbzF9lg3rD8CcO.png", series: .companies([420]), movies: .companies([420])),
            Studio(title: "Lucasfilm", logo: "/tlVSws0RvvtPBwViUyOFAO0vcQS.png", series: .companies([1]), movies: .companies([1])),
            Studio(title: "20th Century", logo: "/nM2MfoMqzJQRiSynsDabOtFKetD.png", movies: .companies([25, 127928])),
            Studio(title: "Searchlight Pictures", logo: "/4RgIPr55kBakgupWkzdDxqXJEqr.png", movies: .companies([43, 127929])),
            Studio(title: "Warner Bros.", logo: "/zhD3hhtKB5qyv7ZeL4uLpNxgMVU.png", series: .companies([1957]), movies: .companies([174])),
            Studio(title: "New Line Cinema", logo: "/2ycs64eqV5rqKYHyQK0GVoKGvfX.png", movies: .companies([12])),
            Studio(title: "DC", logo: "/uVpjHYq5AbiG2qj82ZRBM4VFL3o.png", series: .companies([184898, 9993]), movies: .companies([184898, 9993])),
            Studio(title: "Universal Pictures", logo: "/8lvHyhjr8oUKOOy2dKXoALWKdp0.png", movies: .companies([33])),
            Studio(title: "Focus Features", logo: "/xnFIOeq5cKw09kCWqV7foWDe4AA.png", movies: .companies([10146])),
            Studio(title: "Paramount Pictures", logo: "/mMr8s78RBL5nzBzkvak9YtwjWQO.png", movies: .companies([4])),
            Studio(title: "Columbia Pictures", logo: "/71BqEFAF4V3qjjMPCpLuyJFB9A.png", movies: .companies([5])),
            Studio(title: "TriStar Pictures", logo: "/eC0bWHVjnjUducyA6YFoEFqnPMC.png", movies: .companies([559])),
            Studio(title: "Screen Gems", logo: "/bz6GbCQQXGNE56LTW9dwgksW0Iw.png", movies: .companies([3287])),
            Studio(title: "MGM", logo: "/usUnaYV6hQnlVAXP6r4HwrlLFPG.png", movies: .companies([21])),
            Studio(title: "United Artists", logo: "/4YldLvCWQL9VIAHQ2Fu3Ffkh9Si.png", movies: .companies([60])),
            Studio(title: "Orion Pictures", logo: "/em0rOXVRu3qprWZCx58uDDV2fze.png", movies: .companies([41])),
            Studio(title: "Lionsgate", logo: "/cisLn1YAUuptXVBa0xjq7ST9cH0.png", movies: .companies([1632, 35])),
            Studio(title: "Summit Entertainment", logo: "/5LvDUt3KmvRnXQ4NrdWJYHeuA8J.png", movies: .companies([491])),
            Studio(title: "A24", logo: "/1ZXsGaFPgrgS6ZZGS37AqD5uU12.png", series: .companies([41077]), movies: .companies([41077])),
            Studio(title: "NEON", logo: "/3K9wCZTyDgop3ITK1rDi6T2PckE.png", movies: .companies([90733])),
            Studio(title: "Miramax", logo: "/m6AHu84oZQxvq7n1rsvMNJIAsMu.png", movies: .companies([14])),
            Studio(title: "Legendary", logo: "/5UQsZrfbfG2dYJbx8DxfoTr2Bvu.png", movies: .companies([923])),
            Studio(title: "Blumhouse", logo: "/rzKluDcRkIwHZK2pHsiT667A2Kw.png", movies: .companies([3172])),
            Studio(title: "Plan B", logo: "/8wOfUhA7vwU2gbPjQy7Vv3EiF0o.png", series: .companies([81]), movies: .companies([81])),
            Studio(title: "Bad Robot", logo: "/p9FoEt5shEKRWRKVIlvFaEmRnun.png", series: .companies([11461]), movies: .companies([11461])),
            Studio(title: "Skydance", logo: "/gXfFl9pRPaoaq14jybEn1pHeldr.png", series: .companies([87731]), movies: .companies([82819])),
            Studio(title: "Castle Rock", logo: "/smyTD67uNsdaySnnjVDmh0kyotp.png", movies: .companies([97])),
            Studio(title: "CJ Entertainment", logo: "/javbyY0ZCvlFJtly3tpZqf2NwLX.png", movies: .companies([7036])),
            Studio(title: "Toho", logo: "/fRSWWjquvzcHjACbtF53utZFIll.png", movies: .companies([882])),
        ]),
        StudioGroup(title: "Animation", icon: "paintpalette", studios: [
            Studio(title: "Pixar", logo: "/1TjvGVDMYsj6JBxOAkUHpPEwLf7.png", movies: .companies([3])),
            Studio(title: "Disney Animation", logo: "/tzsMJBJZINu7GHzrpYzpReWhh66.png", movies: .companies([6125])),
            Studio(title: "DreamWorks Animation", logo: "/3BPX5VGBov8SDqTV7wC1L1xShAS.png", movies: .companies([521])),
            Studio(title: "Illumination", logo: "/fOG2oY4m1YuYTQh4bMqqZkmgOAI.png", movies: .companies([6704])),
            Studio(title: "Sony Pictures Animation", logo: "/5ilV5mH3gxTEU7p5wjxptHvXkyr.png", movies: .companies([2251])),
            Studio(title: "Warner Bros. Animation", logo: "/l5zW8jjmQOCx2dFmvnmbYmqoBmL.png", series: .companies([2785]), movies: .companies([2785])),
            Studio(title: "Cartoon Network", logo: "/c5OC6oVCg6QP4eqzW6XIq17CQjI.png", series: .networks([56])),
            Studio(title: "Nickelodeon", logo: "/aYkLXz4dxHgOrFNH7Jv7Cpy56Ms.png", series: .networks([13]), movies: .companies([2348])),
            Studio(title: "Disney Channel", logo: "/9AxUB1RdRnm0r5ki8Thb69Jo9Ma.png", series: .networks([54])),
            Studio(title: "Aardman", logo: "/8ixoR3cvroUqNDLjaX6AZmJIdRY.png", series: .companies([297]), movies: .companies([297])),
            Studio(title: "Cartoon Saloon", logo: "/uneZYGxTZcwAzmPTTaefmDNWPzN.png", movies: .companies([23948])),
            Studio(title: "Folimage", logo: "/pkWt7XNwx5GssnXmTsXLKNpalaH.png", movies: .companies([8212])),
            Studio(title: "LAIKA", logo: "/AgCkAk8EpUG9fTmK6mWcaJA2Zwh.png", movies: .companies([11537])),
            Studio(title: "Studio Ghibli", logo: "/uFuxPEZRUcBTEiYIxjHJq62Vr77.png", movies: .companies([10342])),
            Studio(title: "Toei Animation", logo: "/ayE4LIqoAWotavo7xdvYngwqGML.png", series: .companies([5542]), movies: .companies([5542])),
            Studio(title: "Madhouse", logo: "/9k0nr75nwnNeT2MHerf1OXJN0hj.png", series: .companies([3464]), movies: .companies([3464])),
        ]),
        StudioGroup(title: "European TV", icon: "antenna.radiowaves.left.and.right", studios: [
            Studio(title: "Canal+", logo: "/9aotxauvc9685tq9pTcRJszuT06.png", series: .networks([285]), movies: .companies([104])),
            Studio(title: "Canal+ Polska", logo: "/qRKbzjDpwbphbG0zxsBnLQSR0SN.png", series: .networks([9779])),
            Studio(title: "OCS", logo: "/rwnJsSLG6zL48SgBHVmZf7QUhOT.png", series: .networks([7898])),
            Studio(title: "ARTE", logo: "/6UIpEURdjnmcJPwgTDRzVRuwADr.png", series: .networks([1628, 662]), movies: .companies([201, 587])),
            Studio(title: "TF1", logo: "/fqsd09CrijoGu6qfoNIdgUQmVGO.png", series: .networks([290, 7395]), movies: .companies([356])),
            Studio(title: "France 2", logo: "/b1cFa5FcHHnpejKiPybXSPcqKjT.png", series: .networks([361]), movies: .companies([83])),
            Studio(title: "France 3", logo: "/1ePfTUHHvBlVQxa0Fltx5kWhIs5.png", series: .networks([249]), movies: .companies([591])),
            Studio(title: "France.tv", logo: "/pgAqc84e46blpavDqfm5JjDfgHc.png", series: .networks([3856])),
            Studio(title: "M6", logo: "/ebCZs9U5Kq1GqOFBT1tlH1lZd8p.png", series: .networks([712])),
            Studio(title: "BBC", logo: "/uJjcCg3O4DMEjM0xtno9OWFciRP.png", series: .networks([4, 332]), movies: .companies([288])),
            Studio(title: "ITV", logo: "/oz9pjTHnBUmlju8OkaTymhKbh6C.png", series: .networks([9])),
            Studio(title: "Channel 4", logo: "/7Ai64ZDaVbGDtm7f0QSZAKohjk4.png", series: .networks([26]), movies: .companies([6705])),
            Studio(title: "Sky One", logo: "/zmQgfjL8dTYq4AZWjxmxagyhLef.png", series: .networks([214])),
            Studio(title: "Sky Atlantic", logo: "/7D7LrfNPPRbogiFpAQ1qLpWBZB0.png", series: .networks([1063, 2667])),
            Studio(title: "Sky Max", logo: "/g2IOt9G84UAjsDPMXQiqgr77AMV.png", series: .networks([5237])),
            Studio(title: "RTÉ One", logo: "/2kjTvhfxtXLnHspCUZQ9cv9gToV.png", series: .networks([155])),
            Studio(title: "Das Erste", logo: "/nGl2dDGonksWY4fTzPPdkK3oNyq.png", series: .networks([308])),
            Studio(title: "ZDF", logo: "/2OHAgbf6QUj4cWjmFkFKu4jIsq1.png", series: .networks([31]), movies: .companies([4606])),
            Studio(title: "ZDFneo", logo: "/5xti6WP3i8AoI9o4Wl813JA98CF.png", series: .networks([1274])),
            Studio(title: "RTL", logo: "/g5w1CvcMMBnxmXcsFUTLVBhH9Qp.png", series: .networks([207, 5428])),
            Studio(title: "ProSieben", logo: "/hComKsCkgZRMWQQnNWu92p3ndSR.png", series: .networks([334])),
            Studio(title: "SAT.1", logo: "/tpuoOACmOTDY96gSQ2dT5sd1Q3Q.png", series: .networks([163])),
            Studio(title: "Joyn", logo: "/2OWbACUYTojW3CSzbEuPicnAabp.png", series: .networks([3155])),
            Studio(title: "ORF 1", logo: "/k1poBlW9HGDnIyZU67BtH3BXQuz.png", series: .networks([189])),
            Studio(title: "SRF 1", logo: "/txYJaM2VKunNRk3JooH1mnsVSOg.png", series: .networks([571])),
            Studio(title: "Rai 1", logo: "/pLsnP0qF90P4QAXTKGPgDsftKDl.png", series: .networks([533])),
            Studio(title: "Rai 2", logo: "/ar0fBQkxzbBYe4S8zEGnrfZNBnm.png", series: .networks([236])),
            Studio(title: "RaiPlay", logo: "/xuijJ556OSE9xqw9C6Y8nf3liKP.png", series: .networks([3463])),
            Studio(title: "Canale 5", logo: "/XQOHFLRIHe4qEsIG6pdiJIlPhT.png", series: .networks([537])),
            Studio(title: "La 1", logo: "/dN6GTZyNY32q2onfrvJ2iAeE4su.png", series: .networks([443])),
            Studio(title: "Antena 3", logo: "/l7MngINTyv0O6mNlwNsUlhQ9iwZ.png", series: .networks([400])),
            Studio(title: "Atresplayer", logo: "/t6FPoKU3jDeCtIFpbxiIkhkQ5gm.png", series: .networks([3744])),
            Studio(title: "Telecinco", logo: "/nSksjyoitz94qhfon6uzJj6ekj9.png", series: .networks([53])),
            Studio(title: "laSexta", logo: "/pQK2RR4b8Dzr1XP6LEKOe57gb6I.png", series: .networks([1016])),
            Studio(title: "RTP1", logo: "/5dgGjddgfGIO2O4hc8IJqxFFWmA.png", series: .networks([554])),
            Studio(title: "DR1", logo: "/7xOoWHdhdfYE0Pn9ilYLB1lenpC.png", series: .networks([391])),
            Studio(title: "TV 2 Denmark", logo: "/2cDF7NrooRYZhET5fCcTiXATD5j.png", series: .networks([125])),
            Studio(title: "SVT", logo: "/6NetJ8kh8ySywHOW9hY4I4imyZ8.png", series: .networks([5570, 356])),
            Studio(title: "TV4 Sweden", logo: "/7L7VUXTBLiHruhUjYJebV46uw3c.png", series: .networks([352])),
            Studio(title: "NRK1", logo: "/8bsyUus23sgM2XPq88kGTnlgDaz.png", series: .networks([379])),
            Studio(title: "Yle", logo: "/vxp8LTTXwGFrzNM7zSgzl4DfSad.png", series: .networks([2594, 630])),
            Studio(title: "RÚV", logo: "/r4KMDmIFmjf1xhE3OmbSgaGNxt6.png", series: .networks([268])),
            Studio(title: "NPO", logo: "/eDObRs53SyWCHlnFoKTTnwZGPpB.png", series: .networks([1433, 1194, 6151])),
            Studio(title: "Videoland", logo: "/Ov29JztLk1yyMVe1FeuknzDYbL.png", series: .networks([1334])),
            Studio(title: "RTL 4", logo: "/jJnRnPYp49BrUC44hrtwqGNkaQw.png", series: .networks([274])),
            Studio(title: "VRT 1", logo: "/nlcRu8gGckTe83evTTtwbM3SCYz.png", series: .networks([1028])),
            Studio(title: "VTM", logo: "/wpPJM99T9qkKvK16nRciNL2y64Q.png", series: .networks([556])),
            Studio(title: "Streamz", logo: "/lew9zUe2vJwhEOLsiaWlIMRdvV7.png", series: .networks([4496])),
            Studio(title: "La Une", logo: "/wg1pCknEXzT2MNyJd9iDbpLGHxg.png", series: .networks([1386])),
            Studio(title: "TVP1", logo: "/5XBLFR7RjHrWrK2MHIpfxpkGei9.png", series: .networks([483])),
            Studio(title: "TVN", logo: "/1eFvEkm4Kyu5oArfCaGoznXUF7X.png", series: .networks([504, 5033])),
            Studio(title: "Polsat", logo: "/9kTI3Ed7Lt5HlK1NyBk1pAanEHX.png", series: .networks([315])),
            Studio(title: "ČT1", logo: "/4fuYKKu4XvCIgFh7Sg2j8Uzgjmv.png", series: .networks([632])),
            Studio(title: "TV Nova", logo: "/twuMX6vryssdv8oY01ZD5eNTKLt.png", series: .networks([711])),
            Studio(title: "ERT1", logo: "/mR0SoE9l7rq8nsmjeuMhv05CVoh.png", series: .networks([2474])),
        ]),
        StudioGroup(title: "European Studios", icon: "film.stack", studios: [
            Studio(title: "StudioCanal", logo: "/5LEHONGkZBIoWvp1ygHOF8iyi1M.png", movies: .companies([694])),
            Studio(title: "Gaumont", logo: "/h4zSRszvKHr1tjqEp8voJVahuza.png", movies: .companies([9])),
            Studio(title: "Pathé", logo: "/6Yv1gIAuGkHS5Vis4UjnqHhCPWV.png", movies: .companies([7981])),
            Studio(title: "EuropaCorp", logo: "/2Q89KvzxTKB5BAv9RqFIPI1qb7E.png", movies: .companies([6896])),
            Studio(title: "UGC", logo: "/pzJLNyKypqwAgLR4OjmaxA5WEjm.png", movies: .companies([581])),
            Studio(title: "Wild Bunch", logo: "/3tfzS2CrX6Ntbu927XzHXEPDA6y.png", movies: .companies([856])),
            Studio(title: "mk2 Films", logo: "/y9XuW4BcG1r7TK6ukFD2Y6oh8iX.png", movies: .companies([6274])),
            Studio(title: "Les Films du Losange", logo: "/pdthRbCuXNlrGNwnmLFRxv5Zy3t.png", movies: .companies([223])),
            Studio(title: "Le Pacte", logo: "/t3oWTsVukmEzrZzvfr37XRBibo5.png", movies: .companies([5125])),
            Studio(title: "SND", logo: "/vFmmYSgFp8eE6C34JVCXy9bJFmc.png", movies: .companies([2902])),
            Studio(title: "Working Title", logo: "/16KWBMmfPX0aJzDExDrPxSLj0Pg.png", movies: .companies([10163])),
            Studio(title: "BBC Film", logo: "/aW0IpM9d4Zjj978EqgDVSxXXhTj.png", movies: .companies([288])),
            Studio(title: "Film4", logo: "/iNB1FCwT4XjO6wkN3PnpPnwr9GX.png", movies: .companies([6705])),
            Studio(title: "EON Productions", logo: "/oYcUi1byZ312Z3xiz5ojz9RQLND.png", movies: .companies([7576])),
            Studio(title: "Heyday Films", logo: "/nu20mtwbEIhUNnQ5NXVhHsNknZj.png", movies: .companies([437])),
            Studio(title: "See-Saw Films", logo: "/vFbexaF70wSMUHRA6Fy6UcuA1ju.png", movies: .companies([7217])),
            Studio(title: "Hammer", logo: "/gQBluDqe6dc2ZdzfJbabEHoSGoG.png", movies: .companies([1314])),
            Studio(title: "Ealing Studios", logo: "/sDWe94w5fuyfgfRKc3N27CSJvsD.png", movies: .companies([2650])),
            Studio(title: "Element Pictures", logo: "/hUw1iTY3hdjyb2zXT9KxupHbL4M.png", movies: .companies([3353])),
            Studio(title: "Constantin Film", logo: "/i7Z9ot2o3N5Sa3HrF09kniFs2y8.png", movies: .companies([47])),
            Studio(title: "UFA", logo: "/lcQScIQXHQXuLMLFQt0loJl5gWJ.png", movies: .companies([12372])),
            Studio(title: "Bavaria Film", logo: "/sb3PuMTgJgpPUY7x634etBAhodu.png", movies: .companies([1704])),
            Studio(title: "Studio Babelsberg", logo: "/fA90qwUKgPhMONqtwY60GaHRyrW.png", movies: .companies([264])),
            Studio(title: "X Filme", logo: "/9ps82gVzUeNdkjmLzoGDQLiLDio.png", movies: .companies([96])),
            Studio(title: "DEFA", logo: "/bDdeZdCvlm67f3t2tbs7sNFtJxm.png", movies: .companies([280780, 280791])),
            Studio(title: "Rai Cinema", logo: "/py9VaywwK6KVi94YwrxSKVg1gkh.png", movies: .companies([155990])),
            Studio(title: "Medusa Film", logo: "/7X6pfxldTiOD7MLo2EQqUQlmOUw.png", movies: .companies([6246])),
            Studio(title: "Titanus", logo: "/w8flpSJntsxVCMkIU1qeg1kJcJh.png", movies: .companies([641])),
            Studio(title: "Fandango", logo: "/7Vutdea75apwXkRyfQ4Ne6j0KcN.png", movies: .companies([2441])),
            Studio(title: "Cattleya", logo: "/hdJq0LbqmBx6FJqnfTtfqvAsAkV.png", movies: .companies([10102])),
            Studio(title: "Lucky Red", logo: "/KFFOFoztyjV5epvnW5GerPbcvx.png", movies: .companies([779])),
            Studio(title: "El Deseo", logo: "/tlzPjqJjba2WjBaNGN1SZuJmbYj.png", movies: .companies([49])),
            Studio(title: "Filmax", logo: "/ttrj8O0KF5PbUoHamU2mTOLB6d9.png", movies: .companies([3631])),
            Studio(title: "Movistar Plus+", logo: "/vgVqq5hunVs8GN5Je9d9rG7Q2NU.png", movies: .companies([67412])),
            Studio(title: "Atresmedia Cine", logo: "/udDPNCGoaOFah1VRTPKbCqoM5uK.png", movies: .companies([281730])),
            Studio(title: "Telecinco Cinema", logo: "/bkgwJWvqqLuzsXV2Qv3Mg3wfcNZ.png", movies: .companies([2674])),
            Studio(title: "Zentropa", logo: "/nebkQYtQKhZyHJfh5v0oGpNbPzu.png", movies: .companies([76])),
            Studio(title: "Nordisk Film", logo: "/gUHRNTkRHBzHkS15Dx5KfZhbPbT.png", movies: .companies([143164])),
            Studio(title: "SF Studios", logo: "/gYyww91VI1jdH89xpZgFFc8zN3F.png", movies: .companies([6181])),
            Studio(title: "Film i Väst", logo: "/bswb1PLLsKDUXMLgy42bZtCtIde.png", movies: .companies([2801])),
            Studio(title: "Barrandov", logo: "/5erHhgvym2cTORao8ajtn2gbiTH.png", movies: .companies([1931, 6242])),
            Studio(title: "Kino Świat", logo: "/dnnhT0dIXV9Gu2K98F0rmFGK4hl.png", movies: .companies([20771])),
        ]),
        StudioGroup(title: "Russia", icon: "building.columns", studios: [
            Studio(title: "Kinopoisk", logo: "/dvC56dxf4I2ghZwniRFBlpHBZJ0.png", series: .networks([3827])),
            Studio(title: "Okko", logo: "/pMy0zJmwHTsmR2mxLd4ifkOSq6h.png", series: .networks([3871])),
            Studio(title: "ivi", logo: "/oji1XHaTzRyLaXJoR2EWHizZkJS.png", series: .networks([3923])),
            Studio(title: "KION", logo: "/iMenrHI1yGe7xbND6aQSOviB5Sz.png", series: .networks([4085])),
            Studio(title: "Mosfilm", logo: "/xenuUvcunUNpbaDOYGhWZERaym7.png", movies: .companies([344, 170585])),
            Studio(title: "Lenfilm", logo: "/8qh5BEyKYOQ0e81LPbvWHQvyOy5.png", movies: .companies([10845, 170208])),
            Studio(title: "Soyuzmultfilm", logo: "/hz8piJ9Np1MswUyav0JDNGf42pO.png", movies: .companies([14599, 7501])),
            Studio(title: "CTB", logo: "/q0UG4oZERwIywJdDPF4lRlvdYGW.png", movies: .companies([318])),
            Studio(title: "Bazelevs", logo: "/o62j8ZNXmRTrq6ThviFWiL9zb8J.png", movies: .companies([1038])),
            Studio(title: "Central Partnership", logo: "/byrxE2pJD9JLyBCIzyK0pYVanyG.png", movies: .companies([3419])),
            Studio(title: "Art Pictures Studio", logo: "/53lT8VOQ9JDiPGYLvjgO42Av58I.png", movies: .companies([3451])),
        ]),
    ]
}
