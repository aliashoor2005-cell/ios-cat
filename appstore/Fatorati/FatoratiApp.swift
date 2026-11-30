import SwiftUI
import PhotosUI

@main
struct FatoratiApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            NavigationView { HomeView() }
                .navigationViewStyle(.stack)
                .appEnvironment(model)
        }
    }
}

// Language direction, theme, accent colour and the toast are applied to the
// main window and to every sheet (sheets do not always inherit them).
struct AppEnvironment: ViewModifier {
    @ObservedObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .environmentObject(model)
            .environmentObject(model.printer)
            .environment(\.layoutDirection, model.rtl ? .rightToLeft : .leftToRight)
            .preferredColorScheme(model.s.dark ? .dark : .light)
            .accentColor(AppModel.orange)
            .overlay(ToastView(text: model.toast), alignment: .bottom)
    }
}

extension View {
    func appEnvironment(_ m: AppModel) -> some View { modifier(AppEnvironment(model: m)) }
}

struct ToastView: View {
    let text: String?
    var body: some View {
        if let t = text {
            Text(t)
                .font(.subheadline)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Capsule().fill(Color.black.opacity(0.85)))
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }
}

/// Lighter look while a tile is pressed — the action runs on release, at once.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

// MARK: - photo picker (no photo-library permission needed)

struct PhotoPicker: UIViewControllerRepresentable {
    var maxSide: CGFloat = 260
    var onPick: (UIImage) -> Void
    @Environment(\.presentationMode) private var presentation

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let vc = PHPickerViewController(configuration: config)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker
        init(_ p: PhotoPicker) { parent = p }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.presentation.wrappedValue.dismiss()
            guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
            let maxSide = parent.maxSide, onPick = parent.onPick
            provider.loadObject(ofClass: UIImage.self) { obj, _ in
                guard let img = obj as? UIImage else { return }
                let small = PhotoPicker.resize(img, maxSide: maxSide)
                DispatchQueue.main.async { onPick(small) }
            }
        }
    }

    /// Shrinks the picture and bakes in its orientation (white background).
    static func resize(_ img: UIImage, maxSide: CGFloat) -> UIImage {
        let s = img.size
        let scale = min(1, maxSide / max(s.width, s.height))
        let ns = CGSize(width: floor(s.width * scale), height: floor(s.height * scale))
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        return UIGraphicsImageRenderer(size: ns, format: f).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: ns))
            img.draw(in: CGRect(origin: .zero, size: ns))
        }
    }
}

// MARK: - small reusable pieces

struct NameSheet: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.presentationMode) private var presentation
    let title: String
    @State var text: String
    let onSave: (String) -> Void

    var body: some View {
        NavigationView {
            Form {
                TextField(m.t("categoryName"), text: $text)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(m.t("cancel")) { presentation.wrappedValue.dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(m.t("save")) { onSave(text); presentation.wrappedValue.dismiss() }
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

struct ItemThumb: View {
    let image: UIImage?
    var size: CGFloat = 48
    var body: some View {
        ZStack {
            Color(.tertiarySystemFill)
            if let i = image { Image(uiImage: i).resizable().scaledToFill() }
            else { Text("🍽").font(.system(size: size * 0.45)) }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct Badge: View {
    let n: Int
    var body: some View {
        Text("\(n)")
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(.black)
            .padding(.horizontal, 6)
            .frame(minWidth: 24, minHeight: 24)
            .background(Capsule().fill(AppModel.orange))
    }
}
