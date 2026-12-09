import Foundation

/// Parsed representation of a single Gherkin step (`Given`, `When`, `Then`, `And`, `But`).
struct GherkinStep: Equatable, Sendable {
    enum Keyword: String, Equatable, Sendable {
        case given = "Given"
        case when = "When"
        case then = "Then"
        case and = "And"
        case but = "But"
    }

    let lineNumber: Int
    let keyword: Keyword
    let effectiveKeyword: Keyword
    let text: String
}

/// Parsed representation of a Gherkin `Scenario`.
struct GherkinScenario: Equatable, Sendable {
    let lineNumber: Int
    let name: String
    let steps: [GherkinStep]
}

/// Parsed representation of a Gherkin `.feature` file.
struct GherkinFeature: Equatable, Sendable {
    let filePath: String
    let name: String
    let scenarios: [GherkinScenario]
}

enum GherkinParseError: Error, LocalizedError, Equatable {
    case missingFeatureHeader(filePath: String)
    case stepOutsideScenario(filePath: String, lineNumber: Int, line: String)
    case emptyScenario(filePath: String, scenarioName: String)
    case noScenarios(filePath: String)

    var errorDescription: String? {
        switch self {
        case .missingFeatureHeader(let filePath):
            return "\(filePath): missing 'Feature:' header"
        case .stepOutsideScenario(let filePath, let lineNumber, let line):
            return "\(filePath):\(lineNumber): step appears outside any Scenario: '\(line)'"
        case .emptyScenario(let filePath, let scenarioName):
            return "\(filePath): scenario '\(scenarioName)' has no steps"
        case .noScenarios(let filePath):
            return "\(filePath): feature contains no scenarios"
        }
    }
}

/// Minimal zero-dependency parser for Gherkin `.feature` specifications.
enum GherkinParser {
    private static let stepPrefixes: [(String, GherkinStep.Keyword)] = [
        ("Given ", .given),
        ("When ", .when),
        ("Then ", .then),
        ("And ", .and),
        ("But ", .but)
    ]

    private struct ParseState {
        let filePath: String
        var featureName: String?
        var scenarios: [GherkinScenario] = []
        var currentScenarioName: String?
        var currentScenarioLine: Int = 0
        var currentSteps: [GherkinStep] = []
        var lastPrimaryKeyword: GherkinStep.Keyword = .given

        mutating func flushScenario() throws {
            guard let name = currentScenarioName else { return }
            guard !currentSteps.isEmpty else {
                throw GherkinParseError.emptyScenario(filePath: filePath, scenarioName: name)
            }
            scenarios.append(
                GherkinScenario(
                    lineNumber: currentScenarioLine,
                    name: name,
                    steps: currentSteps
                )
            )
            currentScenarioName = nil
            currentSteps = []
        }

        mutating func processLine(_ trimmed: String, lineNumber: Int) throws {
            if trimmed.hasPrefix("Feature:") {
                featureName = String(trimmed.dropFirst("Feature:".count))
                    .trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("Scenario:") {
                try flushScenario()
                currentScenarioName = String(trimmed.dropFirst("Scenario:".count))
                    .trimmingCharacters(in: .whitespaces)
                currentScenarioLine = lineNumber
                lastPrimaryKeyword = .given
            } else if let (keyword, text) = GherkinParser.matchStep(trimmed) {
                guard currentScenarioName != nil else {
                    throw GherkinParseError.stepOutsideScenario(
                        filePath: filePath,
                        lineNumber: lineNumber,
                        line: trimmed
                    )
                }
                let effective = (keyword == .and || keyword == .but) ? lastPrimaryKeyword : keyword
                if keyword != .and && keyword != .but {
                    lastPrimaryKeyword = keyword
                }
                currentSteps.append(
                    GherkinStep(
                        lineNumber: lineNumber,
                        keyword: keyword,
                        effectiveKeyword: effective,
                        text: text
                    )
                )
            }
        }
    }

    static func parse(contents: String, filePath: String) throws -> GherkinFeature {
        var state = ParseState(filePath: filePath)
        for (index, rawLine) in contents.components(separatedBy: .newlines).enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            try state.processLine(trimmed, lineNumber: index + 1)
        }
        try state.flushScenario()

        guard let resolvedName = state.featureName, !resolvedName.isEmpty else {
            throw GherkinParseError.missingFeatureHeader(filePath: filePath)
        }
        guard !state.scenarios.isEmpty else {
            throw GherkinParseError.noScenarios(filePath: filePath)
        }
        return GherkinFeature(filePath: filePath, name: resolvedName, scenarios: state.scenarios)
    }

    private static func matchStep(_ trimmedLine: String) -> (GherkinStep.Keyword, String)? {
        for (prefix, keyword) in stepPrefixes where trimmedLine.hasPrefix(prefix) {
            let stepText = String(trimmedLine.dropFirst(prefix.count))
                .trimmingCharacters(in: .whitespaces)
            return (keyword, stepText)
        }
        return nil
    }
}
