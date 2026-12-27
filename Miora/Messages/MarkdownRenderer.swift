import UIKit

@MainActor
enum MarkdownRenderer {

    static func render(
        _ source: String
    ) -> NSAttributedString {

        let result = NSMutableAttributedString(string: "")

        let pieces = source.components(
            separatedBy: "```"
        )

        for (index, value) in pieces.enumerated() {

            if index.isMultiple(of: 2) {

                let lines = value.components(
                    separatedBy: "\n"
                )

                for (lineIndex, line) in lines.enumerated() {

                    var body = line

                    var font = UIFont.preferredFont(
                        forTextStyle: .body
                    )

                    if body.hasPrefix("### ") {

                        body.removeFirst(4)

                        font = .preferredFont(
                            forTextStyle: .headline
                        )

                    } else if body.hasPrefix("## ") {

                        body.removeFirst(3)

                        font = .preferredFont(
                            forTextStyle: .title3
                        )

                    } else if body.hasPrefix("# ") {

                        body.removeFirst(2)

                        font = .preferredFont(
                            forTextStyle: .title2
                        )

                    } else if body.hasPrefix("- ") {

                        body = "• " + String(body.dropFirst(2))
                    }

                    if var attributed = try? AttributedString(
                        markdown: body,
                        options: .init(
                            interpretedSyntax:
                                .inlineOnlyPreservingWhitespace
                        )
                    ) {

                        attributed.foregroundColor = UIColor.label

                        let output = NSMutableAttributedString(
                            attributedString:
                                NSAttributedString(attributed)
                        )

                        let full = NSRange(
                            location: 0,
                            length: output.length
                        )

                        output.addAttribute(
                            .font,
                            value: font,
                            range: full
                        )

                        let text = String(attributed.characters)

                        for run in attributed.runs {

                            guard let intent =
                                run.inlinePresentationIntent else {
                                continue
                            }

                            let start = attributed.characters.distance(
                                from: attributed.startIndex,
                                to: run.range.lowerBound
                            )

                            let count = attributed.characters.distance(
                                from: run.range.lowerBound,
                                to: run.range.upperBound
                            )

                            let lower = text.index(
                                text.startIndex,
                                offsetBy: start
                            )

                            let upper = text.index(
                                lower,
                                offsetBy: count
                            )

                            let range = NSRange(
                                lower..<upper,
                                in: text
                            )

                            if intent.contains(.stronglyEmphasized) {

                                output.addAttribute(
                                    .font,
                                    value: UIFont.boldSystemFont(
                                        ofSize: font.pointSize
                                    ),
                                    range: range
                                )
                            }

                            if intent.contains(.code) {

                                output.addAttributes([

                                    .font:
                                        UIFont.monospacedSystemFont(
                                            ofSize: 15,
                                            weight: .regular
                                        ),

                                    .backgroundColor:
                                        UIColor.secondarySystemFill

                                ], range: range)
                            }
                        }

                        result.append(output)

                    } else {

                        result.append(

                            NSAttributedString(
                                string: body,
                                attributes: [
                                    .font: font,
                                    .foregroundColor: UIColor.label
                                ]
                            )
                        )
                    }

                    if lineIndex < lines.count - 1 {

                        result.append(
                            NSAttributedString(string: "\n")
                        )
                    }
                }

            } else {

                result.append(

                    NSAttributedString(

                        string: "\n" + value + "\n",

                        attributes: [

                            .font:
                                UIFont.monospacedSystemFont(
                                    ofSize: 14,
                                    weight: .regular
                                ),

                            .foregroundColor: UIColor.label,

                            .backgroundColor:
                                UIColor.secondarySystemBackground
                        ]
                    )
                )
            }
        }

        return result
    }
}
