import Foundation

struct Band: Codable, Equatable {
    var hz: Double
    var gain = 0.0
    var q = 1.0
    var type = 0
    var on = true
    var values: [Double] { [hz, on ? gain : 0, q, Double(type)] }
    var label: String { hz >= 1000 ? String(format: "%.1fk", hz / 1000) : String(format: "%.0f",hz) }
}

struct Patch: Codable, Equatable {
    var name: String
    var bands: [Band]
    var preamp = -6.0
    var auto = true
    var balance = 0.0
    static let flat = Patch(name: "Flat", bands: [31.5,63,125,250,500,1000,2000,4000,8000,16000].map { Band(hz:$0) })
    static let types = ["PK","LSC","HSC"]
    var values: [Double] { bands.flatMap(\.values) }
    func text(level: Double) -> String {
        let locale = Locale(identifier:"en_US_POSIX")
        var lines = [String(format:"Preamp: %.2f dB",locale:locale,level)]
        for (i,b) in bands.enumerated() {
            let state = b.on ? "ON" : "OFF"
            let prefix = "Filter \(i+1): \(state) \(Self.types[b.type]) "
            lines.append(prefix + String(format:"Fc %.2f Hz Gain %.2f dB Q %.3f",locale:locale,b.hz,b.gain,b.q))
        }
        return lines.joined(separator:"\n")
    }

    enum Invalid: LocalizedError {
        case format
        var errorDescription: String? { "Use 1–10 Equalizer APO filters (PK, LSC or HSC), 20–20,000 Hz, ±12 dB and Q 0.2–10. Preamp must be −180 to 0 dB." }
    }
    static func parse(_ text: String, name: String) throws -> Patch {
        var result = flat
        result.name = name
        var count = 0
        for line in text.split(whereSeparator: { $0.isNewline }) {
            let p = line.prefix(while: { $0 != "#" }).uppercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
            if p.isEmpty { continue }
            if p.count == 3, p[0]=="PREAMP:", let db=Double(p[1]), (-180...0).contains(db), p[2]=="DB" {
                result.preamp=db
                continue
            }
            guard p.count==12, p[0]=="FILTER", ["ON","OFF"].contains(p[2]),
                  let type=types.firstIndex(of:p[3]), p[4]=="FC", p[6]=="HZ",p[7]=="GAIN",p[9]=="DB",p[10]=="Q",
                  let f=Double(p[5]), (20...20000).contains(f), let g=Double(p[8]), (-12...12).contains(g),
                  let q=Double(p[11]), (0.2...10).contains(q), count<10 else { throw Invalid.format }
            result.bands[count]=Band(hz:f,gain:g,q:q,type:type,on:p[2]=="ON")
            count+=1
        }
        guard count>0 else { throw Invalid.format }
        for i in count..<10 { result.bands[i].on=false }
        return result
    }
    static let factory: [Patch] = {
        var list = [flat]
        for (file,name) in [("Harman-2025","Harman 2025"),("Neutral-DF","Neutral"),("Neutral-Off","Neutral · Off")] {
            if let url=Bundle.main.url(forResource:file,withExtension:"txt"),
               let text=try? String(contentsOf:url,encoding:.utf8), var patch=try? parse(text,name:name) {
                patch.preamp = -6
                list.append(patch)
            }
        }
        for (name,gains) in [("Soft treble",[0,0,0,0,0,0,-0.5,-2.0,-3,-1.5]),("Voice",[-2,-2,-1,0,1,1.5,2,0,0,0]),("Warm tape",[1,1.5,1,0.5,0,0,0,-1,-2,-2.5]),("Bass lift",[3,3,2,0.5,0,0,0,0,0,0])] as [(String,[Double])] {
            var patch=flat
            patch.name=name
            for i in gains.indices { patch.bands[i].gain=gains[i] }
            list.append(patch)
        }
        return list
    }()
}

struct Library: Codable {
    var current = Patch.factory.first { $0.name=="Harman 2025" } ?? .flat
    var saved: [Patch] = []
    var other = Patch.flat
    var sideB=false
}

