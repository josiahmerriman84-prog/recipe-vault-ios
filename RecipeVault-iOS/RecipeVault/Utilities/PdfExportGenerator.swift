import Foundation
import UIKit

struct PdfExportOptions: Hashable {
    var cookbookTitle: String = "Family Recipe Vault"
    var subtitle: String = "Heirloom Family Cookbook"
    var includeFamilyNotes: Bool = true
    var includeNutrition: Bool = true
    var includePhotos: Bool = true
}

enum PdfExportGenerator {
    static func generateCookbookPdf(
        recipes: [Recipe],
        photosByRecipeId: [String: [RecipePhoto]] = [:],
        options: PdfExportOptions = PdfExportOptions()
    ) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        let margin: CGFloat = 48
        let contentWidth = pageRect.width - (margin * 2)

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let titleFont = UIFont(name: "PlayfairDisplay-Bold", size: 28) ?? .boldSystemFont(ofSize: 28)
        let headingFont = UIFont(name: "PlayfairDisplay-Bold", size: 20) ?? .boldSystemFont(ofSize: 20)
        let subheadFont = UIFont(name: "PlusJakartaSans-SemiBold", size: 13) ?? .systemFont(ofSize: 13, weight: .semibold)
        let bodyFont = UIFont(name: "PlusJakartaSans-Regular", size: 11) ?? .systemFont(ofSize: 11)
        let metaFont = UIFont(name: "JetBrainsMono-Regular", size: 9.5) ?? .monospacedSystemFont(ofSize: 9.5, weight: .regular)

        let espressoColor = UIColor(red: 0.149, green: 0.118, blue: 0.094, alpha: 1)
        let terracottaColor = UIColor(red: 0.702, green: 0.314, blue: 0.161, alpha: 1)
        let taupeColor = UIColor(red: 0.42, green: 0.365, blue: 0.322, alpha: 1)
        let parchmentColor = UIColor(red: 0.984, green: 0.969, blue: 0.941, alpha: 1)

        return renderer.pdfData { ctx in
            // Cover Page
            ctx.beginPage()
            parchmentColor.setFill()
            ctx.fill(pageRect)

            let borderRect = pageRect.insetBy(dx: 28, dy: 28)
            terracottaColor.withAlphaComponent(0.35).setStroke()
            let borderPath = UIBezierPath(rect: borderRect)
            borderPath.lineWidth = 1.5
            borderPath.stroke()

            let coverTitleRect = CGRect(x: margin, y: 240, width: contentWidth, height: 90)
            let centeredStyle = NSMutableParagraphStyle()
            centeredStyle.alignment = .center

            NSAttributedString(string: options.cookbookTitle, attributes: [
                .font: titleFont,
                .foregroundColor: espressoColor,
                .paragraphStyle: centeredStyle
            ]).draw(in: coverTitleRect)

            NSAttributedString(string: options.subtitle, attributes: [
                .font: subheadFont,
                .foregroundColor: terracottaColor,
                .paragraphStyle: centeredStyle
            ]).draw(in: CGRect(x: margin, y: 330, width: contentWidth, height: 30))

            NSAttributedString(string: "\(recipes.count) Preserved Family Recipe\(recipes.count == 1 ? "" : "s")", attributes: [
                .font: metaFont,
                .foregroundColor: taupeColor,
                .paragraphStyle: centeredStyle
            ]).draw(in: CGRect(x: margin, y: 380, width: contentWidth, height: 24))

            // Recipe Pages
            for recipe in recipes {
                ctx.beginPage()
                parchmentColor.setFill()
                ctx.fill(pageRect)

                var y: CGFloat = margin

                // Category & Contributor
                let headerMeta = [recipe.category.uppercased(), recipe.contributor.isEmpty ? nil : "BY \(recipe.contributor.uppercased())"]
                    .compactMap { $0 }
                    .joined(separator: "  •  ")
                NSAttributedString(string: headerMeta, attributes: [
                    .font: metaFont,
                    .foregroundColor: terracottaColor
                ]).draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 16))
                y += 22

                // Title
                let titleAttr = NSAttributedString(string: recipe.title, attributes: [
                    .font: headingFont,
                    .foregroundColor: espressoColor
                ])
                let titleBounds = titleAttr.boundingRect(with: CGSize(width: contentWidth, height: 100), options: .usesLineFragmentOrigin, context: nil)
                titleAttr.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: titleBounds.height + 4))
                y += titleBounds.height + 10

                // Prep / Cook / Servings
                let timings = [
                    recipe.prepTime.isEmpty ? nil : "Prep: \(recipe.prepTime)",
                    recipe.cookTime.isEmpty ? nil : "Cook: \(recipe.cookTime)",
                    recipe.servings.isEmpty ? nil : "Serves: \(recipe.servings)"
                ].compactMap { $0 }.joined(separator: "   |   ")
                if !timings.isEmpty {
                    NSAttributedString(string: timings, attributes: [
                        .font: metaFont,
                        .foregroundColor: taupeColor
                    ]).draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 18))
                    y += 24
                }

                // Cover Photo if available
                if options.includePhotos,
                   let img = (photosByRecipeId[recipe.id]?.first.flatMap { ImageUtils.decodeBase64Image($0.imageBase64) })
                    ?? ImageUtils.decodeBase64Image(recipe.coverThumbnailBase64) {
                    let imgHeight: CGFloat = 150
                    let aspect = img.size.width / max(1, img.size.height)
                    let drawWidth = min(contentWidth, imgHeight * aspect)
                    img.draw(in: CGRect(x: margin, y: y, width: drawWidth, height: imgHeight))
                    y += imgHeight + 16
                }

                func drawTextBlock(_ text: String, font: UIFont, color: UIColor, spacing: CGFloat = 6) {
                    let attr = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
                    let rect = attr.boundingRect(with: CGSize(width: contentWidth, height: 1000), options: .usesLineFragmentOrigin, context: nil)
                    if y + rect.height > pageRect.height - margin {
                        ctx.beginPage()
                        parchmentColor.setFill()
                        ctx.fill(pageRect)
                        y = margin
                    }
                    attr.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: rect.height + 2))
                    y += rect.height + spacing
                }

                drawTextBlock("Ingredients", font: subheadFont, color: terracottaColor, spacing: 6)
                for section in RecipeSectionCodec.decodeSections(recipe.ingredients) {
                    if !section.title.isEmpty {
                        drawTextBlock(section.title, font: subheadFont, color: espressoColor, spacing: 4)
                    }
                    for item in section.items where !item.isEmpty {
                        drawTextBlock("•  \(item)", font: bodyFont, color: espressoColor, spacing: 4)
                    }
                }
                y += 10

                drawTextBlock("Instructions", font: subheadFont, color: terracottaColor, spacing: 6)
                var stepNum = 1
                for section in RecipeSectionCodec.decodeSections(recipe.instructions) {
                    if !section.title.isEmpty {
                        drawTextBlock(section.title, font: subheadFont, color: espressoColor, spacing: 4)
                    }
                    for step in section.items where !step.isEmpty {
                        drawTextBlock("\(stepNum).  \(step)", font: bodyFont, color: espressoColor, spacing: 6)
                        stepNum += 1
                    }
                }

                if options.includeFamilyNotes && !recipe.familyNotes.isEmpty {
                    y += 8
                    drawTextBlock("Family Notes", font: subheadFont, color: terracottaColor, spacing: 4)
                    drawTextBlock(recipe.familyNotes, font: bodyFont, color: taupeColor, spacing: 8)
                }

                if options.includeNutrition && recipe.nutritionEstimate.hasValues {
                    y += 6
                    drawTextBlock("Nutrition per serving: \(CanvaExportGenerator.formatNutritionCompact(recipe))", font: metaFont, color: taupeColor, spacing: 6)
                }
            }
        }
    }
}
