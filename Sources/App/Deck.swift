import SwiftUI
import Combine

@MainActor
final class Deck: ObservableObject {
    @Published var library: Library { didSet { apply() } }
    @Published var bypass=false { didSet { apply() } }
    @Published var curve = [Double](repeating:0,count:200)
    @Published var level = -6.0
    @Published var suggested = -6.0
    private var undo: Patch?
    private let io = AudioIO.shared
    init() {
        let data=UserDefaults.standard.data(forKey:"deck04") ?? Data()
        library=(try? JSONDecoder().decode(Library.self,from:data)) ?? Library()
        apply()
    }
    private func apply() {
        let p=library.current
        let values=p.values
        guard values.count==40 else { return }
        var graph=[Double](repeating:0,count:200)
        suggested=pod_curve(values,&graph,200)
        curve=graph
        level=p.auto ? min(suggested,p.preamp) : p.preamp
        io.configure(values,level:level,balance:p.balance,bypass:bypass)
        if let data=try? JSONEncoder().encode(library) { UserDefaults.standard.set(data,forKey:"deck04") }
    }
    func load(_ p:Patch) {
        undo=library.current
        library.current=p
        bypass=false
    }
    func swap() {
        undo=nil
        var l=library
        let previous=l.current
        l.current=l.other
        l.other=previous
        l.sideB.toggle()
        library=l
    }
    func save(_ name:String) {
        var l=library
        let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        l.current.name=String(clean.prefix(48))
        l.saved.removeAll { $0.name==l.current.name }
        l.saved.insert(l.current,at:0)
        library=l
    }
    func revert() { if let undo { load(undo) } }
    // A broad one-decibel preference change, localized on the log frequency axis.
    func tune(_ center:Double, _ step:Double) {
        var p=library.current
        let weights=p.bands.map { b in b.on && b.type==0 ? exp(-pow(log2(b.hz/center),2)/1.5) : 0 }
        let total=weights.reduce(0,+)
        if total<0.15 {
            let idx=p.bands.firstIndex(where:{ !$0.on || $0.gain==0 }) ?? p.bands.indices.min(by:{abs(log2(p.bands[$0].hz/center)) < abs(log2(p.bands[$1].hz/center))})!
            let b=p.bands[idx]
            p.bands[idx]=Band(hz:center,gain:min(12,max(-12,(b.on ? b.gain : 0)+step)))
        } else {
            for i in weights.indices {
                let g=p.bands[i].gain+step*weights[i]/total
                p.bands[i].gain=min(12,max(-12,(g*100).rounded()/100))
            }
        }
        p.name="Personal"
        load(p)
    }
}
