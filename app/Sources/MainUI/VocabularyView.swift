import SwiftUI

struct VocabularyView: View {
    @ObservedObject var model: AppModel
    @State private var newTerm = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: "Vocabulary", detail: "Names, products and terms that must be spelled your way.")
                VStack(alignment: .leading, spacing: 28) {
                    HStack {
                        TextField("Add a word or name", text: $newTerm)
                            .textFieldStyle(.roundedBorder).controlSize(.large).onSubmit(add)
                        Button("Add", action: add).controlSize(.large)
                            .disabled(newTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if !model.customVocabulary.isEmpty {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 10) {
                            ForEach(model.customVocabulary, id: \.self) { term in
                                HStack {
                                    Text(term).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                    Spacer(minLength: 4)
                                    Button { model.customVocabulary.removeAll { $0 == term } } label: { Image(systemName: "xmark") }
                                        .buttonStyle(.borderless)
                                        .accessibilityLabel("Remove \(term)")
                                }
                                .padding(.horizontal, 12).frame(height: 36)
                                .background(Brand.violet.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Learned from your corrections").font(.system(size: 17, weight: .bold, design: .rounded))
                        Toggle("Learn when I fix a word AirScribe just typed", isOn: $model.learnFromCorrections)
                        if model.learnedCorrections.isEmpty {
                            Text("Nothing yet.").font(.system(size: 14)).foregroundStyle(.secondary)
                        }
                        ForEach(model.learnedCorrections.keys.sorted(), id: \.self) { heard in
                            HStack(spacing: 10) {
                                Text(heard).foregroundStyle(.secondary)
                                Image(systemName: "arrow.right").foregroundStyle(.secondary).accessibilityLabel("becomes")
                                Text(model.learnedCorrections[heard] ?? "").fontWeight(.semibold)
                                Spacer()
                                Text(model.learnedCorrectionScopeDescription(for: heard)).font(.system(size: 13)).foregroundStyle(.secondary)
                                Button("Forget") { model.removeLearnedCorrection(heard) }
                            }
                            .font(.system(size: 14))
                            .padding(.vertical, 8)
                            .overlay(alignment: .bottom) { Divider() }
                        }
                    }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 32)
            }
        }
    }

    private func add() {
        model.addVocabularyTerm(newTerm)
        newTerm = ""
    }
}
