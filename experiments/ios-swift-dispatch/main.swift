protocol ScoreProvider {
    func score(_ input: Int) -> Int
}

struct Doubler: ScoreProvider {
    func score(_ input: Int) -> Int { input * 2 }
}

struct Offset: ScoreProvider {
    func score(_ input: Int) -> Int { input * 2 + 2 }
}

@inline(never)
func viaProtocol(_ provider: any ScoreProvider, _ input: Int) -> Int {
    provider.score(input)
}

@inline(never)
func viaGeneric<T: ScoreProvider>(_ provider: T, _ input: Int) -> Int {
    provider.score(input)
}

@inline(never)
func selectProvider(_ key: Int) -> any ScoreProvider {
    if key & 1 == 1 {
        return Doubler()
    }
    return Offset()
}

var originalCalls = 0
var replacementCalls = 0

@inline(never)
func directScore(_ input: Int) -> Int {
    input * 2
}

dynamic func scoreDynamic(_ input: Int) -> Int {
    originalCalls += 1
    return input * 2
}

#if BOOK_REPLACE
@_dynamicReplacement(for: scoreDynamic(_:))
func scoreReplacement(_ input: Int) -> Int {
    replacementCalls += 1
    return scoreDynamic(input) + 1
}
#endif

let input = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 3
let direct = directScore(input)
let witnessA = viaProtocol(selectProvider(input), input)
let witnessB = viaProtocol(selectProvider(input + 1), input)
let specialized = viaGeneric(Doubler(), input)
let value = scoreDynamic(input)
print("direct=\(direct) witnesses=\(witnessA),\(witnessB) generic=\(specialized) dynamic=\(value) original=\(originalCalls) replacement=\(replacementCalls)")
precondition(direct == 6 && witnessA == 6 && witnessB == 8 && specialized == 6 && originalCalls == 1)
#if BOOK_REPLACE
precondition(value == 7 && replacementCalls == 1)
#else
precondition(value == 6 && replacementCalls == 0)
#endif
