import ApartaVoiceCore
import SwiftUI

// MARK: Style

struct StyleView: View {
  @Bindable var model: AppModel
  @State private var tab: StyleTab = .category(.personal)

  enum StyleTab: Hashable {
    case category(AppCategory)
    case cleanup
  }

  static let examples: [AppCategory: String] = [
    .personal: "Hast du morgen Zeit fürs Mittagessen? Lass uns 12 Uhr machen, wenn das passt.",
    .work: "Kurzes Update: Das Release verschiebt sich auf Montag. Ich melde mich mit dem finalen Plan.",
    .email: "Vielen Dank für Ihre Nachricht. Ich sende Ihnen die Unterlagen bis Freitag zu.",
    .other: "Füge auf der Einstellungsseite einen Schalter für den dunklen Modus hinzu.",
  ]

  static let apps: [AppCategory: String] = [
    .personal: "WhatsApp, Telegram, Discord, Nachrichten, Signal",
    .work: "Slack, Teams, Webex, Zoom",
    .email: "Mail, Outlook, Spark, Superhuman, Mimestream",
    .other: "Alle übrigen Apps, z. B. Editoren, Browser, KI-Tools",
  ]

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      PageHeader(title: "Stil", subtitle: "Aparta Voice erkennt die App, in die du diktierst, und formatiert passend. Funktioniert in jeder Sprache.")
      HStack(spacing: 6) {
        ForEach(AppCategory.allCases) { c in tabButton(c.title, .category(c)) }
        tabButton("Bereinigung", .cleanup)
      }
      .padding(4)
      .glassEffect(.regular, in: Capsule())

      switch tab {
      case let .category(c):
        HStack(spacing: 10) {
          Image(systemName: "app.badge").foregroundStyle(Brand.muted)
          Text("Gilt für: \(Self.apps[c] ?? "")").font(.system(size: 13)).foregroundStyle(Brand.muted)
        }
        HStack(spacing: 14) {
          ForEach(StyleLevel.allCases) { level in
            StyleCard(level: level, example: Pipeline.applyStyle(Self.examples[c] ?? "", level), selected: model.settings.styles[c] == level) {
              model.settings.styles[c] = level
            }
          }
        }
      case .cleanup:
        GlassCard(radius: 16) {
          VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $model.settings.cleanup.fillers) {
              settingLabel("Füllwörter entfernen", "„ähm“, „äh“, „uh“, „um“ verschwinden aus dem Text.")
            }
            Divider().overlay(Brand.line)
            Toggle(isOn: $model.settings.cleanup.repetitions) {
              settingLabel("Wiederholungen entfernen", "„die die neue App“ wird zu „die neue App“.")
            }
          }
          .toggleStyle(.brand)
        }
        GlassCard(radius: 16) {
          VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
              settingLabel("Intelligente Bereinigung", "Nach jedem Diktat verbessert das lokale Sprachmodell den Text. Dauert etwa eine Sekunde. Klappt etwas nicht, wird die Regel-Fassung eingefügt.")
              Spacer()
              HStack(spacing: 6) {
                Circle().fill(model.llmStatus.ok ? Brand.success : Brand.orange).frame(width: 7, height: 7)
                Text(model.llmStatus.detail).font(.system(size: 11.5)).foregroundStyle(Brand.muted)
              }
            }
            HStack(spacing: 10) {
              ForEach(SmartCleanup.allCases) { level in
                let selected = model.settings.smartCleanup == level
                Button { model.settings.smartCleanup = level } label: {
                  VStack(alignment: .leading, spacing: 4) {
                    Text(level.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Brand.ink)
                    Text(level.detail).font(.system(size: 11.5)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
                  }
                  .padding(12)
                  .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
                  .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Brand.ink.opacity(selected ? 0.07 : 0.03)))
                  .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(selected ? Brand.ink : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
              }
            }
            HStack(alignment: .top, spacing: 16) {
              example("Gesprochen", "ähm das meeting ist morgen um zehn nein sorry um elf und wir brauchen noch die die folien")
              Image(systemName: "arrow.right").foregroundStyle(Brand.faint).padding(.top, 22)
              example("Eingefügt", model.settings.smartCleanup == .concise
                ? "Das Meeting ist morgen um elf. Wir brauchen noch die Folien."
                : (model.settings.smartCleanup == .light ? "Das Meeting ist morgen um elf, und wir brauchen noch die Folien." : "Das Meeting ist morgen um zehn nein sorry um elf und wir brauchen noch die Folien."))
            }
          }
        }
      }
    }
  }

  private func tabButton(_ title: String, _ value: StyleTab) -> some View {
    Button { tab = value } label: {
      Text(title)
        .font(.system(size: 12.5, weight: tab == value ? .semibold : .regular))
        .foregroundStyle(tab == value ? Brand.ink : Brand.muted)
        .padding(.horizontal, 14)
        .frame(height: 30)
        .background(Capsule().fill(Brand.ink.opacity(tab == value ? 0.08 : 0)))
    }
    .buttonStyle(.plain)
  }
}

private func example(_ label: String, _ text: String) -> some View {
  VStack(alignment: .leading, spacing: 6) {
    Text(label.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.6).foregroundStyle(Brand.faint)
    Text(text).font(.system(size: 12.5)).foregroundStyle(Brand.ink)
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Brand.ink.opacity(0.05)))
  }
}

func settingLabel(_ title: String, _ detail: String) -> some View {
  VStack(alignment: .leading, spacing: 3) {
    Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Brand.ink)
    Text(detail).font(.system(size: 12)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
  }
}

struct StyleCard: View {
  let level: StyleLevel
  let example: String
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 3) {
          Text(level.title).font(Brand.medium(16)).foregroundStyle(Brand.ink)
          Text(level.rule).font(.system(size: 12)).foregroundStyle(Brand.muted)
        }
        Spacer(minLength: 10)
        Text(example)
          .font(.system(size: 13))
          .foregroundStyle(Brand.ink)
          .padding(12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.ink.opacity(0.05)))
        HStack {
          Spacer()
          Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 18))
            .foregroundStyle(selected ? Brand.ink : Brand.faint)
        }
      }
      .padding(18)
      .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
      .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(selected ? Brand.ink : .clear, lineWidth: 1.5))
    }
    .buttonStyle(.plain)
  }
}

// MARK: Transforms

struct TransformsView: View {
  @Bindable var model: AppModel
  @State private var editing: Transform?
  @State private var adding = false

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      PageHeader(title: "Transforms", subtitle: "Text mit einem lokalen Sprachmodell umschreiben: markieren und Kürzel drücken, oder automatisch nach jedem Diktat.") {
        Toggle("Aktiv", isOn: $model.settings.transformsEnabled).toggleStyle(.brand)
      }
      GlassCard(radius: 16) {
        VStack(alignment: .leading, spacing: 14) {
          HStack {
            Circle().fill(model.llmStatus.ok ? Brand.success : Brand.orange).frame(width: 7, height: 7)
            Text(model.llmStatus.detail).font(.system(size: 13, weight: .medium)).foregroundStyle(Brand.ink)
            Spacer()
            Button("Modelle öffnen") { model.page = .models }.buttonStyle(.brand)
          }
          Divider().overlay(Brand.line)
          HStack {
            settingLabel("Nach jedem Diktat anwenden", "Läuft auf jeden diktierten Text, bevor er eingefügt wird. Kostet etwas Zeit.")
            Spacer()
            Picker("", selection: $model.settings.autoTransformID) {
              ForEach(model.data.transforms) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .brandMenu()
            .frame(width: 170)
            Toggle("", isOn: $model.settings.autoTransform).toggleStyle(.brand).labelsHidden()
          }
          Divider().overlay(Brand.line)
          if let key = model.settings.pushKey {
            HStack(spacing: 6) {
              Text("Befehlsmodus:").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Brand.ink)
              KeyCap(text: "⌃"); KeyCap(text: key.short)
              Text("halten, Anweisung sprechen, z. B. „mach das kürzer“. Wirkt auf markierten Text.").font(.system(size: 12.5)).foregroundStyle(Brand.muted)
            }
          }
        }
      }
      .disabled(!model.settings.transformsEnabled)
      .opacity(model.settings.transformsEnabled ? 1 : 0.55)

      HStack {
        Text("Meine Transforms").font(Brand.display(22)).tracking(-0.5).foregroundStyle(Brand.ink)
        Spacer()
        Button("Standard wiederherstellen") {
          model.data.transforms = Transform.defaults + model.data.transforms.filter { !$0.builtin }
          model.save()
        }
        .buttonStyle(.brand)
        Button("Neu") { adding = true }.buttonStyle(.brandPrimary)
      }
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
        ForEach(model.data.transforms) { t in
          Button { editing = t } label: {
            VStack(alignment: .leading, spacing: 10) {
              HStack(spacing: 3) { KeyCap(text: "⌃"); KeyCap(text: "⌥"); KeyCap(text: "\(t.slot)") }
              Text(t.name).font(Brand.medium(16)).foregroundStyle(Brand.ink)
              Text(t.summary).font(.system(size: 12.5)).foregroundStyle(Brand.muted).lineLimit(2)
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
          }
          .buttonStyle(.plain)
        }
      }
    }
    .sheet(item: $editing) { t in
      TransformEditor(transform: t, onDelete: t.builtin ? nil : {
        model.data.transforms.removeAll { $0.id == t.id }
        model.save()
      }) { updated in
        if let i = model.data.transforms.firstIndex(where: { $0.id == updated.id }) { model.data.transforms[i] = updated; model.save() }
      }
    }
    .sheet(isPresented: $adding) {
      let slot = (1...9).first { s in !model.data.transforms.contains { $0.slot == s } } ?? 9
      TransformEditor(transform: Transform(id: UUID().uuidString, name: "", summary: "", prompt: "", slot: slot, builtin: false), onDelete: nil) {
        model.data.transforms.append($0)
        model.save()
      }
    }
  }
}

struct TransformEditor: View {
  @State var transform: Transform
  let onDelete: (() -> Void)?
  let onSave: (Transform) -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    EditorSheet(title: transform.name.isEmpty ? "Neuer Transform" : transform.name, canSave: !transform.name.isEmpty && !transform.prompt.isEmpty) {
      LabeledField("Name", text: $transform.name, prompt: "z. B. Auf Englisch")
      LabeledField("Kurzbeschreibung", text: $transform.summary, prompt: "Was macht er?")
      Picker("Kürzel ⌃⌥", selection: $transform.slot) { ForEach(1...9, id: \.self) { Text("\($0)").tag($0) } }.brandMenu().fixedSize()
      VStack(alignment: .leading, spacing: 6) {
        Text("Anweisung an das Sprachmodell").font(.system(size: 12, weight: .medium)).foregroundStyle(Brand.muted)
        TextEditor(text: $transform.prompt)
          .font(.system(size: 13))
          .scrollContentBackground(.hidden)
          .padding(8)
          .frame(height: 140)
          .background(RoundedRectangle(cornerRadius: 10).fill(Brand.ink.opacity(0.05)))
      }
      if let onDelete {
        Button("Transform löschen", role: .destructive) { onDelete(); dismiss() }.buttonStyle(.plain).foregroundStyle(Brand.danger).font(.system(size: 12.5))
      }
    } onSave: {
      onSave(transform)
      dismiss()
    }
  }
}

// MARK: Notes

struct NotesView: View {
  @Bindable var model: AppModel
  @State private var selected: UUID?
  @State private var query = ""

  var notes: [Note] {
    let q = query.lowercased()
    return model.data.notes.filter { q.isEmpty || $0.body.lowercased().contains(q) }.sorted { $0.updatedAt > $1.updatedAt }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 22) {
      PageHeader(title: "Notizen", subtitle: "Für schnelle Gedanken: einfach hineinklicken und diktieren. Bleibt nur auf diesem Mac.") {
        Button("Neue Notiz") {
          let n = Note()
          model.data.notes.insert(n, at: 0)
          selected = n.id
          model.save()
        }
        .buttonStyle(.brandPrimary)
      }
      HStack(alignment: .top, spacing: 16) {
        VStack(alignment: .leading, spacing: 8) {
          TextField("Notizen durchsuchen", text: $query)
            .textFieldStyle(.plain).font(.system(size: 13)).padding(.horizontal, 12).frame(height: 30)
            .glassEffect(.regular, in: Capsule())
          VStack(spacing: 2) {
            if notes.isEmpty { EmptyState(icon: "note.text", title: "Keine Notizen", text: "Lege eine an und diktiere hinein.") }
            ForEach(notes) { n in
              Button { selected = n.id } label: {
                VStack(alignment: .leading, spacing: 3) {
                  Text(n.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Brand.ink).lineLimit(1)
                  Text(n.updatedAt.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 11)).foregroundStyle(Brand.faint)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Brand.ink.opacity(selected == n.id ? 0.08 : 0)))
              }
              .buttonStyle(.plain)
            }
          }
          .padding(6)
          .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .frame(width: 260)
        if let id = selected, let i = model.data.notes.firstIndex(where: { $0.id == id }) {
          VStack(alignment: .trailing, spacing: 8) {
            TextEditor(text: Binding(
              get: { model.data.notes[i].body },
              set: { model.data.notes[i].body = $0; model.data.notes[i].updatedAt = Date(); model.save() }))
              .font(.system(size: 14))
              .scrollContentBackground(.hidden)
              .padding(14)
              .frame(minHeight: 420)
              .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Button("Löschen", role: .destructive) {
              model.data.notes.removeAll { $0.id == id }
              selected = nil
              model.save()
            }
            .buttonStyle(.brand)
          }
        } else {
          GlassCard(radius: 16) { EmptyState(icon: "square.and.pencil", title: "Keine Notiz gewählt", text: "Wähle links eine Notiz oder lege eine neue an.") }
        }
      }
    }
  }
}
