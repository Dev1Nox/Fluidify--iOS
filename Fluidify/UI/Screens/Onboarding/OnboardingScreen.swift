import SwiftUI

struct OnboardingScreen: View {
    @State private var settings = SettingsStore.shared
    @State private var page = 0

    private let slides: [(icon: String, title: String, subtitle: String)] = [
        ("waveform.circle.fill", "Música sin límites", "Busca y reproduce canciones, álbumes y artistas de YouTube Music gratis y sin anuncios."),
        ("sparkles", "Liquid Glass, Grafito o Obsidian", "Cambia el lenguaje visual completo de la app en tiempo real desde Ajustes."),
        ("person.2.wave.2.fill", "Social, Party & Llamadas", "Comparte temas en el chat, escucha sincronizado en Party/Jam y haz llamadas con música.")
    ]

    var body: some View {
        VStack(spacing: Space.xl) {
            Spacer()

            TabView(selection: $page) {
                ForEach(Array(slides.enumerated()), id: \.offset) { idx, slide in
                    VStack(spacing: Space.lg) {
                        IconBadge(systemName: slide.icon, color: FluidColors.accent, size: 96)
                        Text(slide.title)
                            .font(FluidTypography.displaySmall)
                            .foregroundStyle(FluidColors.onSurface)
                            .multilineTextAlignment(.center)
                        Text(slide.subtitle)
                            .font(FluidTypography.bodyLarge)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, Space.xl)
                    }
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .frame(height: 360)

            Spacer()

            Button {
                CupertinoHaptics.medium()
                if page < slides.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    settings.onboardingCompleted = true
                }
            } label: {
                Text(page < slides.count - 1 ? "Siguiente" : "Empezar a escuchar")
                    .font(FluidTypography.titleMedium)
                    .foregroundStyle(FluidColors.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(FluidColors.accent))
            }
            .padding(.horizontal, Space.xl)
            .padding(.bottom, Space.xxl)
        }
        .background(FluidColors.voidObsidian)
    }
}
