import OSLog

func score(_ input: Int) -> Int {
    input * 2
}

func performOperations() -> (Int, Int) {
    (score(3), score(5))
}

func performSignpostedOperations() -> (Int, Int) {
    let signposter = OSSignposter(subsystem: "org.hookbook.signpost", category: "OwnedFixture")
    let first = signposter.makeSignpostID()
    let second = signposter.makeSignpostID()
    let firstInterval = signposter.beginInterval("Book work", id: first)
    let secondInterval = signposter.beginInterval("Book work", id: second)
    let firstScore = score(3)
    signposter.emitEvent("Book checkpoint", id: first)
    signposter.endInterval("Book work", firstInterval)
    let secondScore = score(5)
    signposter.endInterval("Book work", secondInterval)
    return (firstScore, secondScore)
}

let enabled = CommandLine.arguments.dropFirst().contains("--signpost")
let (first, second) = enabled ? performSignpostedOperations() : performOperations()
print("signpost=\(enabled) first=\(first) second=\(second)")
