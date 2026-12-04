import ApartaVoiceCore
import SwiftUI
import UniformTypeIdentifiers

// Shared list chrome for the dictionary and snippets pages.
struct ListToolbar: View {
  @Binding var query: String
  @Binding var sortNewest: Bool
  let addTitle: String
  let onAdd: () -> Void
  let onImport: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Brand.faint)
        TextField("Suchen", text: $query).textFieldStyle(.plain).font(.system(size: 13))
      }
      .padding(.horizontal, 12)
      .frame(width: 220, height: 32)
      .glassEffect(.regular, in: Capsule())
      Button { sortNewest.toggle() } label: { Image(systemName: sortNewest ? "arrow.down" : "textformat.abc") }
        .buttonStyle(.brand).help(sortNewest ? "Neueste zuerst" : "Alphabetisch")
      Spacer()
      Button("Importieren", action: onImport).buttonStyle(.brand)
      Button(addTitle, action: onAdd).buttonStyle(.brandPrimary)
    }
  }
}

func importLines() -> [String] {
  let panel = NSOpenPanel()
  panel.allowedContentTypes = [.plainText, .commaSeparatedText]
  panel.allowsMultipleSelection = false
  guard panel.runModal() == .OK, let url = panel.url, let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
  return text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

// MARK: Dictionary

struct DictionaryView: View {
  @Bindable var model: AppModel
  @State private var query = ""
  @State private var sortNewest = true
  @State private var editing: DictionaryEntry?
  @State private var adding = false

  var entries: [DictionaryEntry] {
    let q = query.lowercased()
    let list = model.data.dictionary.filter { q.isEmpty || $0.term.lowercased().contains(q) || ($0.from ?? "").lowercased().contains(q) }
    return sortNewest ? list.sorted { $0.createdAt > $1.createdAt } : list.sorted { $0.term.localizedCaseInsensitiveCompare($1.term) == .orderedAscending }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      PageHeader(title: "Wörterbuch", subtitle: "Namen, Fachbegriffe und Korrekturen. Die Engine bekommt sie als Kontext, die Ausgabe wird danach korrigiert.")
      ListToolbar(query: $query, sortNewest: $sortNewest, addTitle: "Wort hinzufügen", onAdd: { adding = true }) {
        for line in importLines() {
          // "falsch -> richtig" or "falsch;richtig" become corrections, everything else a term.
          let parts = line.components(separatedBy: line.contains("->") ? "->" : (line.contains(";") ? ";" : "\u{0}")).map { $0.trimmingCharacters(in: .whitespaces) }
          let entry = parts.count == 2 ? DictionaryEntry(term: parts[1], from: parts[0]) : DictionaryEntry(term: line)
          if !model.data.dictionary.contains(where: { $0.term == entry.term && $0.from == entry.from }) { model.data.dictionary.append(entry) }
        }
        model.save()
      }
      GlassCard(radius: 16, padding: 0) {
        SettingRow(title: "Korrekturen automatisch lernen", detail: "Korrigierst du ein Wort direkt nach dem Diktat zweimal gleich, landet es hier mit ✨.", last: true) {
          Toggle("", isOn: $model.settings.autoLearn).toggleStyle(.brand).labelsHidden()
        }
        .padding(.horizontal, 18)
      }
      VStack(spacing: 0) {
        if entries.isEmpty {
          EmptyState(icon: "book.closed", title: query.isEmpty ? "Noch keine Wörter" : "Keine Treffer", text: "Füge Namen wie „Kowalski“ oder Korrekturen wie „Postgres → PostgreSQL“ hinzu.")
        }
        ForEach(entries) { e in
          LibraryRow(primary: (e.learned == true ? "✨ " : "") + (e.from.map { "\($0)  →  \(e.term)" } ?? e.term), secondary: secondary(e)) {
            editing = e
          } onDelete: {
            model.data.dictionary.removeAll { $0.id == e.id }
            model.save()
          }
          if e.id != entries.last?.id { Divider().overlay(Brand.line).padding(.horizontal, 18) }
        }
      }
      .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    .sheet(isPresented: $adding) {
      DictionaryEditor(entry: DictionaryEntry(term: "")) { model.data.dictionary.append($0); model.save() }
    }
    .sheet(item: $editing) { e in
      DictionaryEditor(entry: e) { updated in
        if let i = model.data.dictionary.firstIndex(where: { $0.id == updated.id }) { model.data.dictionary[i] = updated; model.save() }
      }
    }
  }
}

private func secondary(_ e: DictionaryEntry) -> String? {
  let uses = e.uses > 0 ? "\(e.uses)× angewendet" : nil
  guard e.learned == true else { return uses }
  return ["Automatisch gelernt", uses].compactMap { $0 }.joined(separator: " · ")
}

struct DictionaryEditor: View {
  @State var entry: DictionaryEntry
  @State private var isCorrection = false
  @State private var from = ""
  let onSave: (DictionaryEntry) -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    EditorSheet(title: entry.term.isEmpty ? "Wort hinzufügen" : "Wort bearbeiten", canSave: !entry.term.trimmingCharacters(in: .whitespaces).isEmpty) {
      Toggle("Falsche Schreibweise korrigieren", isOn: $isCorrection).toggleStyle(.brand)
      if isCorrection {
        LabeledField("Erkannt als", text: $from, prompt: "z. B. Postgres")
      }
      LabeledField(isCorrection ? "Richtig" : "Wort", text: $entry.term, prompt: "z. B. PostgreSQL")
    } onSave: {
      entry.term = entry.term.trimmingCharacters(in: .whitespaces)
      entry.from = isCorrection && !from.trimmingCharacters(in: .whitespaces).isEmpty ? from.trimmingCharacters(in: .whitespaces) : nil
      onSave(entry)
      dismiss()
    }
    .onAppear {
      from = entry.from ?? ""
      isCorrection = entry.from != nil
    }
  }
}

// MARK: Snippets

struct SnippetsView: View {
  @Bindable var model: AppModel
  @State private var query = ""
  @State private var sortNewest = true
  @State private var editing: Snippet?
  @State private var adding = false

  var snippets: [Snippet] {
    let q = query.lowercased()
    let list = model.data.snippets.filter { q.isEmpty || $0.trigger.lowercased().contains(q) || $0.text.lowercased().contains(q) }
    return sortNewest ? list.sorted { $0.createdAt > $1.createdAt } : list.sorted { $0.trigger.localizedCaseInsensitiveCompare($1.trigger) == .orderedAscending }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      PageHeader(title: "Snippets", subtitle: "Sag den Auslöser, Aparta Voice setzt den gespeicherten Text ein: Adressen, Links, Vorlagen, Prompts.")
      ListToolbar(query: $query, sortNewest: $sortNewest, addTitle: "Snippet hinzufügen", onAdd: { adding = true }) {
        for line in importLines() {
          let parts = line.components(separatedBy: line.contains("->") ? "->" : ";").map { $0.trimmingCharacters(in: .whitespaces) }
          if parts.count >= 2 { model.data.snippets.append(Snippet(trigger: parts[0], text: parts.dropFirst().joined(separator: ";"))) }
        }
        model.save()
      }
      VStack(spacing: 0) {
        if snippets.isEmpty {
          EmptyState(icon: "scissors", title: query.isEmpty ? "Noch keine Snippets" : "Keine Treffer", text: "Beispiel: „meine Adresse“ → deine vollständige Anschrift.")
        }
        ForEach(snippets) { s in
          LibraryRow(primary: "\(s.trigger)  →  \(s.text.replacingOccurrences(of: "\n", with: " "))", secondary: s.uses > 0 ? "\(s.uses)× genutzt" : nil) {
            editing = s
          } onDelete: {
            model.data.snippets.removeAll { $0.id == s.id }
            model.save()
          }
          if s.id != snippets.last?.id { Divider().overlay(Brand.line).padding(.horizontal, 18) }
        }
      }
      .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    .sheet(isPresented: $adding) {
      SnippetEditor(snippet: Snippet(trigger: "", text: "")) { model.data.snippets.append($0); model.save() }
    }
    .sheet(item: $editing) { s in
      SnippetEditor(snippet: s) { updated in
        if let i = model.data.snippets.firstIndex(where: { $0.id == updated.id }) { model.data.snippets[i] = updated; model.save() }
      }
    }
  }
}

struct SnippetEditor: View {
  @State var snippet: Snippet
  let onSave: (Snippet) -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    EditorSheet(title: snippet.trigger.isEmpty ? "Snippet hinzufügen" : "Snippet bearbeiten", canSave: !snippet.trigger.trimmingCharacters(in: .whitespaces).isEmpty && !snippet.text.isEmpty) {
      LabeledField("Auslöser (gesprochen)", text: $snippet.trigger, prompt: "z. B. meine Adresse")
      VStack(alignment: .leading, spacing: 6) {
        Text("Text").font(.system(size: 12, weight: .medium)).foregroundStyle(Brand.muted)
        TextEditor(text: $snippet.text)
          .font(.system(size: 13))
          .scrollContentBackground(.hidden)
          .padding(8)
          .frame(height: 120)
          .background(RoundedRectangle(cornerRadius: 10).fill(Brand.ink.opacity(0.05)))
      }
    } onSave: {
      snippet.trigger = snippet.trigger.trimmingCharacters(in: .whitespaces)
      onSave(snippet)
      dismiss()
    }
  }
}

// MARK: Shared pieces

struct LibraryRow: View {
  let primary: String
  let secondary: String?
  let onEdit: () -> Void
  let onDelete: () -> Void
  @State private var hover = false

  var body: some View {
    HStack(spacing: 12) {
      Text(primary).font(.system(size: 13.5)).foregroundStyle(Brand.ink).lineLimit(1)
      if let secondary { Text(secondary).font(.system(size: 11)).foregroundStyle(Brand.faint) }
      Spacer()
      HStack(spacing: 2) {
        Button(action: onEdit) { Image(systemName: "pencil").frame(width: 26, height: 26) }.help("Bearbeiten")
        Button(action: onDelete) { Image(systemName: "trash").frame(width: 26, height: 26) }.help("Löschen")
      }
      .buttonStyle(.plain)
      .foregroundStyle(Brand.muted)
      .opacity(hover ? 1 : 0)
    }
    .padding(.horizontal, 18)
    .frame(height: 46)
    .background(Brand.ink.opacity(hover ? 0.03 : 0))
    .contentShape(Rectangle())
    .onHover { hover = $0 }
    .onTapGesture(count: 2, perform: onEdit)
  }
}

struct LabeledField: View {
  let label: String
  @Binding var text: String
  let prompt: String
  init(_ label: String, text: Binding<String>, prompt: String) {
    self.label = label
    _text = text
    self.prompt = prompt
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(Brand.muted)
      TextField(prompt, text: $text)
        .textFieldStyle(.plain)
        .font(.system(size: 13))
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 9).fill(Brand.ink.opacity(0.05)))
    }
  }
}

struct EditorSheet<Fields: View>: View {
  let title: String
  let canSave: Bool
  @ViewBuilder var fields: Fields
  let onSave: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(title).font(Brand.display(22)).tracking(-0.5).foregroundStyle(Brand.ink)
      fields
      HStack {
        Spacer()
        Button("Abbrechen") { dismiss() }.buttonStyle(.brand).keyboardShortcut(.cancelAction)
        Button("Speichern", action: onSave).buttonStyle(.brandPrimary).keyboardShortcut(.defaultAction).disabled(!canSave)
      }
      .padding(.top, 6)
    }
    .padding(24)
    .frame(width: 440)
  }
}
