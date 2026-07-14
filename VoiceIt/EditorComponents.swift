import SwiftUI
import UIKit

enum VoiceItSurface {
    static func background(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color.secondary.opacity(0.08) : .white
    }

    static func primaryOutline(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .white : .black
    }
}

struct EditorActionButton: View {
    let title: String
    let color: Color
    let background: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(color)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(color, lineWidth: 2)
                }
        }
        .buttonStyle(.plain)
    }
}

struct SharedAudioItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ActivityViewController: UIViewControllerRepresentable {
    let items: [Any]
    let onComplete: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            DispatchQueue.main.async { onComplete() }
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
