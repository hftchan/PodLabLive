import Foundation
for name in ["Neutral-DF", "Harman-2025", "Neutral-Off"] {
    let source=try String(contentsOfFile:"Presets/"+name+".txt",encoding:.utf8)
    let patch=try Patch.parse(source,name:name)
    precondition(patch.bands.count==10 && patch.values.count==40)
    let copy=try Patch.parse(patch.text(level:patch.preamp), name:name)
    precondition(copy==patch)
}
for bad in ["", "Preamp: 10 dB", "Filter 1: ON PK Fc nan Hz Gain 1 dB Q 1", "Filter 1: ON PK Fc 500 Hz Gain 2 dB Q 0"] {
    precondition((try? Patch.parse(bad,name:"invalid"))==nil)
}
let original=Library()
let saved=try JSONEncoder().encode(original)
let decoded=try JSONDecoder().decode(Library.self,from:saved)
precondition(original.current==decoded.current)
print("Preset round trips and persistence passed")
