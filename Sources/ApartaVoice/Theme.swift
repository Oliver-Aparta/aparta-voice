import AppKit
import CoreText
import SwiftUI

// Design tokens: ink on a warm-to-cool gradient taken from the app logo
// (orange bottom-left, pale blue top-right), Liquid Glass for surfaces, DM Sans for display type.
enum Brand {
  static let ink = Color(light: 0x17191C, dark: 0xF2F2F4)
  static let muted = Color(light: 0x595D66, dark: 0xA9ADB6)
  static let faint = Color(light: 0x696D75, dark: 0x7D818A)
  /// Brand violet-blue: the cool end of the logo gradient, as it reads in the speed gauge.
  static let blue = Color(light: 0x6E78CF, dark: 0x9AA3EE)
  /// Controls (toggles, selected segments, selection rings): black in light mode, white in dark mode, like the primary buttons.
  static let accent = Color(light: 0x17191C, dark: 0xF2F2F4)
  static let orange = Color(light: 0xE9733F, dark: 0xF08A5B)
  static let onInk = Color(light: 0xFFFFFF, dark: 0x17191C)
  static let line = Color(light: 0x17191C, dark: 0xFFFFFF).opacity(0.08)
  /// Card surface for long lists. Glass is re-rendered for every element while scrolling; a plain fill is not.
  static let card = Color(nsColor: NSColor(name: nil) { appearance in
    NSColor(white: 1, alpha: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? 0.07 : 0.6)
  })
  static let success = Color(light: 0x1F7A4D, dark: 0x5BC48D)
  static let danger = Color(light: 0xB3261E, dark: 0xF2867E)

  /// The logo's two hues as one scale: low values orange, high values violet-blue. Shared by the gauge, heatmap and switches.
  static func ramp(_ t: Double) -> Color { orange.mix(with: blue, by: min(max(t, 0), 1)) }

  static func display(_ size: CGFloat) -> Font { .custom("DM Sans", size: size).weight(.regular) }
  static func medium(_ size: CGFloat) -> Font { .custom("DM Sans", size: size).weight(.medium) }

  static func registerFonts() {
    for name in ["dm-sans-regular", "dm-sans-medium"] {
      if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      }
    }
  }

  /// Read from disk once; the pill redraws with every microphone level.
  static let logo: NSImage = {
    if let url = Bundle.main.url(forResource: "aparta-logo", withExtension: "png"), let img = NSImage(contentsOf: url) { return img }
    return NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
  }()
}

extension Color {
  init(light: UInt32, dark: UInt32) {
    self.init(nsColor: NSColor(name: nil) { appearance in
      let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
      return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    })
  }
}

/// The logo's light field: warm orange rising from the bottom-left, cool blue from the top-right.
struct BrandBackdrop: View {
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let dark = scheme == .dark
    ZStack {
      (dark ? Color(red: 0.07, green: 0.075, blue: 0.085) : Color(red: 0.965, green: 0.965, blue: 0.972))
      RadialGradient(
        colors: [Color(light: 0xF3A27A, dark: 0x8A3F1F).opacity(dark ? 0.22 : 0.3), .clear],
        center: .bottomLeading, startRadius: 0, endRadius: 760)
      RadialGradient(
        colors: [Color(light: 0xAFC6DE, dark: 0x27415F).opacity(dark ? 0.28 : 0.35), .clear],
        center: .topTrailing, startRadius: 0, endRadius: 820)
    }
    .ignoresSafeArea()
  }
}

/// Glass surface with the Brand card radius.
struct GlassCard<Content: View>: View {
  var radius: CGFloat = 16
  var padding: CGFloat = 18
  @ViewBuilder var content: Content

  var body: some View {
    content
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
  }
}

struct PageHeader<Trailing: View>: View {
  let title: String
  var subtitle: String?
  @ViewBuilder var trailing: Trailing

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(Brand.display(32)).tracking(-0.9).foregroundStyle(Brand.ink)
        if let subtitle { Text(subtitle).font(.system(size: 13)).foregroundStyle(Brand.muted) }
      }
      Spacer()
      trailing
    }
  }
}

extension PageHeader where Trailing == EmptyView {
  init(title: String, subtitle: String? = nil) {
    self.init(title: title, subtitle: subtitle) { EmptyView() }
  }
}

/// Dark primary pill and glass secondary pill, both 32 pt high.
struct BrandButtonStyle: ButtonStyle {
  var primary = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 13, weight: .medium))
      .padding(.horizontal, 14)
      .frame(height: 32)
      .foregroundStyle(primary ? Brand.onInk : Brand.ink)
      .background {
        if primary { Capsule().fill(Brand.ink.opacity(configuration.isPressed ? 0.8 : 1)) }
      }
      .glassEffect(primary ? .identity : .regular.interactive(), in: Capsule())
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
  }
}

extension ButtonStyle where Self == BrandButtonStyle {
  static var brand: BrandButtonStyle { BrandButtonStyle() }
  static var brandPrimary: BrandButtonStyle { BrandButtonStyle(primary: true) }
}

struct KeyCap: View {
  let text: String
  var body: some View {
    Text(text)
      .font(.system(size: 11, weight: .medium, design: .rounded))
      .padding(.horizontal, 7)
      .frame(height: 20)
      .foregroundStyle(Brand.ink)
      .background(RoundedRectangle(cornerRadius: 5).fill(Brand.ink.opacity(0.07)))
      .overlay(RoundedRectangle(cornerRadius: 5).stroke(Brand.line))
  }
}

struct EmptyState: View {
  let icon: String
  let title: String
  let text: String
  var body: some View {
    VStack(spacing: 8) {
      Image(systemName: icon).font(.system(size: 22, weight: .light)).foregroundStyle(Brand.faint)
      Text(title).font(Brand.medium(15)).foregroundStyle(Brand.ink)
      Text(text).font(.system(size: 12.5)).foregroundStyle(Brand.muted).multilineTextAlignment(.center).frame(maxWidth: 320)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 44)
  }
}

/// Liquid Glass segmented control: a glass track with a tinted glass thumb that slides to the selection.
/// Replaces the system `.segmented` picker everywhere so switches look and read the same across the app.
struct GlassSegmented<T: Hashable>: View {
  let options: [(value: T, title: String)]
  @Binding var selection: T
  var width: CGFloat?
  @Namespace private var thumb

  init(_ options: [(value: T, title: String)], selection: Binding<T>, width: CGFloat? = nil) {
    self.options = options
    self._selection = selection
    self.width = width
  }

  var body: some View {
    GlassEffectContainer(spacing: 0) {
      HStack(spacing: 0) {
        ForEach(options.indices, id: \.self) { i in
          let on = options[i].value == selection
          Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) { selection = options[i].value }
          } label: {
            Text(options[i].title)
              .font(.system(size: 12.5, weight: on ? .semibold : .medium))
              .foregroundStyle(on ? Brand.onInk : Brand.ink)
              .lineLimit(1)
              .frame(maxWidth: .infinity)
              .frame(height: 26)
              .contentShape(Capsule())
          }
          .buttonStyle(.plain)
          .background {
            if on {
              Capsule()
                .fill(Brand.accent.opacity(0.9))
                .glassEffect(.regular.tint(Brand.accent).interactive(), in: Capsule())
                .glassEffectID("thumb", in: thumb)
            }
          }
          .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        }
      }
      .padding(3)
      .glassEffect(.regular, in: Capsule())
      .overlay(Capsule().strokeBorder(Brand.line, lineWidth: 0.5))
    }
    .frame(width: width)
    .fixedSize(horizontal: width == nil, vertical: true)
  }
}

extension GlassSegmented where T: CaseIterable & RawRepresentable, T.RawValue == String {
  init(selection: Binding<T>, width: CGFloat? = nil) {
    self.init(T.allCases.map { ($0, $0.rawValue) }, selection: selection, width: width)
  }
}

/// Brand switch: accent track when on (black in light, white in dark), quiet ink track when off.
struct BrandToggleStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 8) {
      configuration.label
      Button {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { configuration.isOn.toggle() }
      } label: {
        ZStack(alignment: configuration.isOn ? .trailing : .leading) {
          Capsule()
            .fill(configuration.isOn ? Brand.accent : Brand.ink.opacity(0.12))
          Circle().fill(configuration.isOn ? Brand.onInk : Color.white).shadow(color: .black.opacity(0.18), radius: 1.5, y: 1).padding(2)
        }
        .frame(width: 36, height: 21)
        .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
    }
  }
}

extension ToggleStyle where Self == BrandToggleStyle {
  static var brand: BrandToggleStyle { BrandToggleStyle() }
}

extension View {
  /// Text field in the Brand look, matching `LabeledField`.
  func brandField() -> some View {
    textFieldStyle(.plain)
      .font(.system(size: 13))
      .padding(.horizontal, 10)
      .frame(height: 30)
      .background(RoundedRectangle(cornerRadius: 9).fill(Brand.ink.opacity(0.05)))
      .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Brand.line))
  }

  /// Menu picker or menu as a glass pill, like the secondary Brand buttons.
  func brandMenu() -> some View {
    pickerStyle(.menu)
      .buttonStyle(.borderless)
      .menuStyle(.button)
      .font(.system(size: 13, weight: .medium))
      .foregroundStyle(Brand.ink)
      .tint(Brand.ink)
      .padding(.horizontal, 10)
      .frame(height: 30)
      .glassEffect(.regular.interactive(), in: Capsule())
      .overlay(Capsule().strokeBorder(Brand.line, lineWidth: 0.5))
  }
}
