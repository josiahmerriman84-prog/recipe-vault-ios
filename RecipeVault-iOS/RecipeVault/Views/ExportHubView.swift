import SwiftUI

struct ExportHubView: View {
    @ObservedObject var viewModel: RecipeVaultViewModel
    let initialCookbook: String?

    @Environment(\.vaultTheme) private var theme
    @State private var selectedCookbook: String = "All"
    @State private var includeNotes = true
    @State private var includeNutrition = true
    @State private var exportedFileURL: URL? = nil

    private var recipesToExport: [Recipe] {
        if selectedCookbook == "All" {
            return viewModel.deduplicatedAllRecipes
        }
        return viewModel.allCombinedRecipes.filter { $0.belongsToCookbook(selectedCookbook) }
    }

    var body: some View {
        Form {
            Section("Scope") {
                Picker("Cookbook", selection: $selectedCookbook) {
                    Text("All Recipes (\(viewModel.deduplicatedAllRecipes.count))").tag("All")
                    ForEach(viewModel.availableCookbooks, id: \.self) { cb in
                        Text(cb).tag(cb)
                    }
                }
                Toggle("Include Family Notes", isOn: $includeNotes)
                Toggle("Include Nutrition", isOn: $includeNutrition)
            }

            Section("Export Formats (\(recipesToExport.count) recipes)") {
                Button {
                    exportPdf()
                } label: {
                    Label("Generate Editorial Cookbook PDF", systemImage: "doc.richtext.fill")
                }
                .disabled(recipesToExport.isEmpty)

                Button {
                    exportCsv()
                } label: {
                    Label("Export Canva Bulk Create CSV", systemImage: "tablecells.fill")
                }
                .disabled(recipesToExport.isEmpty)

                Button {
                    exportMarkdown()
                } label: {
                    Label("Export Markdown Cookbook (.md)", systemImage: "doc.text.fill")
                }
                .disabled(recipesToExport.isEmpty)
            }

            if let exportedFileURL {
                Section("Ready to Share") {
                    ShareLink(item: exportedFileURL) {
                        Label("Share \(exportedFileURL.lastPathComponent)", systemImage: "square.and.arrow.up")
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.primary)
                    }
                }
            }
        }
        .navigationTitle("Export Hub")
        .onAppear {
            if let initialCookbook {
                selectedCookbook = initialCookbook
            }
        }
    }

    private func exportPdf() {
        let data = PdfExportGenerator.generateCookbookPdf(
            recipes: recipesToExport,
            options: PdfExportOptions(
                cookbookTitle: selectedCookbook == "All" ? "Family Recipe Vault" : selectedCookbook,
                includeFamilyNotes: includeNotes,
                includeNutrition: includeNutrition
            )
        )
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Family_Recipe_Vault.pdf")
        try? data.write(to: url)
        exportedFileURL = url
    }

    private func exportCsv() {
        let csv = CanvaExportGenerator.generateCsv(
            recipes: recipesToExport,
            options: CanvaExportOptions(includeFamilyNotes: includeNotes)
        )
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Canva_Bulk_Recipes.csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        exportedFileURL = url
    }

    private func exportMarkdown() {
        let md = CanvaExportGenerator.generateMarkdown(
            recipes: recipesToExport,
            options: CanvaExportOptions(
                includeFamilyNotes: includeNotes,
                cookbookTitle: selectedCookbook == "All" ? "Family Recipe Vault" : selectedCookbook
            )
        )
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Family_Recipe_Vault.md")
        try? md.write(to: url, atomically: true, encoding: .utf8)
        exportedFileURL = url
    }
}
