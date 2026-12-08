import Foundation

enum GherkinStepError: Error, LocalizedError {
    case unboundStep(featurePath: String, scenario: String, step: GherkinStep)
    case ambiguousStep(featurePath: String, scenario: String, step: GherkinStep, matchCount: Int)
    case assertionFailed(String)

    var errorDescription: String? {
        switch self {
        case .unboundStep(let featurePath, let scenario, let step):
            return "\(featurePath):\(step.lineNumber) [\(scenario)] unbound step: \(step.keyword.rawValue) \(step.text)"
        case .ambiguousStep(let featurePath, let scenario, let step, let matchCount):
            return "\(featurePath):\(step.lineNumber) [\(scenario)] matched \(matchCount) handlers: \(step.text)"
        case .assertionFailed(let message):
            return "BDD assertion failed: \(message)"
        }
    }
}

/// Zero-dependency regex step registry that fails fast on any unbound or ambiguous step.
@MainActor
final class GherkinStepRegistry<World> {
    private struct Binding {
        let pattern: String
        let regex: NSRegularExpression
        let handler: @MainActor (World, [String]) throws -> Void
    }

    private var bindings: [Binding] = []

    func register(
        _ pattern: String,
        handler: @escaping @MainActor (World, [String]) throws -> Void
    ) throws {
        let regex = try NSRegularExpression(pattern: "^\(pattern)$", options: [])
        bindings.append(Binding(pattern: pattern, regex: regex, handler: handler))
    }

    func execute(
        feature: GherkinFeature,
        makeWorld: @MainActor () -> World
    ) throws {
        for scenario in feature.scenarios {
            let world = makeWorld()
            for step in scenario.steps {
                try executeStep(step, featurePath: feature.filePath, scenarioName: scenario.name, world: world)
            }
        }
    }

    private func executeStep(
        _ step: GherkinStep,
        featurePath: String,
        scenarioName: String,
        world: World
    ) throws {
        let range = NSRange(step.text.startIndex..<step.text.endIndex, in: step.text)
        var matches: [(Binding, [String])] = []

        for binding in bindings {
            if let match = binding.regex.firstMatch(in: step.text, options: [], range: range) {
                var captures: [String] = []
                for idx in 1..<match.numberOfRanges {
                    let groupRange = match.range(at: idx)
                    if let swiftRange = Range(groupRange, in: step.text) {
                        captures.append(String(step.text[swiftRange]))
                    } else {
                        captures.append("")
                    }
                }
                matches.append((binding, captures))
            }
        }

        if matches.isEmpty {
            throw GherkinStepError.unboundStep(
                featurePath: featurePath,
                scenario: scenarioName,
                step: step
            )
        }
        if matches.count > 1 {
            throw GherkinStepError.ambiguousStep(
                featurePath: featurePath,
                scenario: scenarioName,
                step: step,
                matchCount: matches.count
            )
        }

        let (binding, captures) = matches[0]
        try binding.handler(world, captures)
    }
}
