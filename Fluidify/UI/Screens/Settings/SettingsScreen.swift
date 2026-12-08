import SwiftUI

struct SettingsScreen: View {
    var onOpenAccount: () -> Void
    var onOpenEqualizer: () -> Void
    var onOpenAlarm: () -> Void
    var onOpenMods: () -> Void
    var onOpenTour: () -> Void
    var onOpenAdmin: () -> Void

    @State private var settings = SettingsStore.shared
    @State private var cloud = SupabaseClient.shared
    @State private var db = LocalDatabase.shared
    @State private var statusBanner: String?

    var body: some View {
        NavigationStack {
            List {
                // Account Section
                Section("Cuenta y nube") {
                    Button(action: onOpenAccount) {
                        HStack(spacing: Space.md) {
                            IconBadge(systemName: "person.crop.circle.fill", color: FluidColors.accent, size: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(cloud.session.map { "@\($0.username)" } ?? "Iniciar sesión / Registrarse")
                                    .font(FluidTypography.titleSmall)
                                    .foregroundStyle(FluidColors.onSurface)
                                Text(cloud.session != nil ? "Sincronización en la nube activa" : "Guarda tus favoritas y conecta con amigos")
                                    .font(FluidTypography.bodySmall)
                                    .foregroundStyle(FluidColors.onSurfaceVariant)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(FluidColors.onSurfaceMuted)
                        }
                    }

                    if cloud.session != nil {
                        Button("Subir copia a la nube ahora") {
                            Task {
                                try? await cloud.uploadBackup()
                                statusBanner = "Copia subida correctamente"
                            }
                        }
                        Button("Restaurar copia desde la nube") {
                            Task {
                                let ok = (try? await cloud.downloadBackup()) ?? false
                                statusBanner = ok ? "Biblioteca restaurada" : "No hay copia en la nube"
                            }
                        }
                    }
                }

                // Visual Style (3 Design Modes)
                Section("Apariencia y Estilo Visual") {
                    Picker("Estilo visual", selection: $settings.designMode) {
                        ForEach(DesignModeValue.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.navigationLink)

                    Picker("Color de acento", selection: $settings.themeVariant) {
                        ForEach(ThemeVariant.allCases) { v in
                            Text(v.displayName).tag(v)
                        }
                    }

                    NavigationLink("Mods de Fluidify") {
                        ModsPage()
                    }
                }

                // Audio & Playback
                Section("Audio y reproducción") {
                    Toggle("Audio Hi-Fi", isOn: $settings.hifiEnabled)
                    Toggle("Ahorro de datos", isOn: $settings.dataSaving)
                    Toggle("Crossfade entre canciones", isOn: $settings.crossfadeEnabled)
                    if settings.crossfadeEnabled {
                        Stepper("Duración: \(settings.crossfadeSeconds)s", value: $settings.crossfadeSeconds, in: 1...12)
                    }
                    Toggle("Descarga automática al reproducir", isOn: $settings.autoDownloadEnabled)
                    Toggle("Mantener pantalla encendida en reproductor", isOn: $settings.keepScreenOn)

                    Button(action: onOpenEqualizer) {
                        Label("Ecualizador", systemImage: "slider.vertical.3")
                    }
                    Button(action: onOpenAlarm) {
                        Label("Alarma musical", systemImage: "alarm.fill")
                    }
                }

                // Spotify Optional Keys
                Section("Metadatos de Spotify (opcional)") {
                    TextField("Spotify Client ID", text: $settings.spotifyClientId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Spotify Client Secret", text: $settings.spotifyClientSecret)
                }

                // Cache & Extras
                Section("Almacenamiento y extras") {
                    Button("Limpiar caché de URLs de audio") {
                        Task {
                            await YouTubeMusicExtractor.shared.invalidateCache()
                            statusBanner = "Caché limpiada"
                        }
                    }
                    Button("Ver tour de bienvenida", action: onOpenTour)
                    Button("Panel de administración", action: onOpenAdmin)
                }
            }
            .scrollContentBackground(.hidden)
            .background(FluidColors.voidObsidian)
            .navigationTitle("Ajustes")
            .overlay(alignment: .bottom) {
                if let statusBanner {
                    Text(statusBanner)
                        .font(FluidTypography.labelMedium)
                        .foregroundStyle(FluidColors.onAccent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(FluidColors.accent))
                        .padding(.bottom, 140)
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                                self.statusBanner = nil
                            }
                        }
                }
            }
        }
    }
}

struct ModsPage: View {
    @State private var settings = SettingsStore.shared

    var body: some View {
        List {
            ForEach($settings.mods) { $mod in
                Toggle(isOn: $mod.isEnabled) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(mod.title)
                            .font(FluidTypography.titleSmall)
                            .foregroundStyle(FluidColors.onSurface)
                        Text(mod.description)
                            .font(FluidTypography.bodySmall)
                            .foregroundStyle(FluidColors.onSurfaceVariant)
                    }
                }
                .tint(FluidColors.accent)
            }
        }
        .scrollContentBackground(.hidden)
        .background(FluidColors.voidObsidian)
        .navigationTitle("Mods de Fluidify")
    }
}

struct EqualizerScreen: View {
    @State private var settings = SettingsStore.shared
    private let freqLabels = ["60Hz", "230Hz", "910Hz", "3.6kHz", "14kHz"]

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xl) {
                GlassCard {
                    Toggle("Activar ecualizador", isOn: $settings.equalizerEnabled)
                        .tint(FluidColors.accent)
                }
                .padding(.horizontal, Space.lg)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.sm) {
                        ForEach(EqualizerPreset.builtIn) { preset in
                            GlassPill(title: preset.name) {
                                settings.equalizerBands = preset.bandsDb
                                settings.equalizerEnabled = true
                            }
                        }
                    }
                    .padding(.horizontal, Space.lg)
                }

                GlassCard {
                    HStack(spacing: Space.md) {
                        ForEach(0..<5, id: \.self) { idx in
                            VStack(spacing: Space.sm) {
                                Text(String(format: "%+.0fdB", settings.equalizerBands[idx]))
                                    .font(FluidTypography.labelSmall)
                                    .foregroundStyle(FluidColors.accent)

                                Slider(
                                    value: Binding(
                                        get: { settings.equalizerBands[idx] },
                                        set: { settings.equalizerBands[idx] = $0 }
                                    ),
                                    in: -12...12,
                                    step: 1
                                )
                                .tint(FluidColors.accent)
                                .rotationEffect(.degrees(-90))
                                .frame(width: 120, height: 36)
                                .padding(.vertical, 44)

                                Text(freqLabels[idx])
                                    .font(FluidTypography.labelSmall)
                                    .foregroundStyle(FluidColors.onSurfaceVariant)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.horizontal, Space.lg)
            }
            .padding(.vertical, Space.lg)
        }
        .background(FluidColors.voidObsidian)
        .navigationTitle("Ecualizador")
    }
}

struct AlarmScreen: View {
    @State private var db = LocalDatabase.shared
    @State private var scheduler = AlarmScheduler.shared
    @State private var showAdd = false
    @State private var selectedDate = Date()
    @State private var label = "Despertador Fluidify"

    var body: some View {
        List {
            if db.alarms.isEmpty {
                EmptyStateView(
                    icon: "alarm",
                    title: "Sin alarmas",
                    subtitle: "Despierta escuchando tu música favorita con subida gradual de volumen."
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(db.alarms) { alarm in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(alarm.formattedTime)
                                .font(FluidTypography.displaySmall)
                                .foregroundStyle(FluidColors.onSurface)
                            Text(alarm.label)
                                .font(FluidTypography.bodySmall)
                                .foregroundStyle(FluidColors.onSurfaceVariant)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { alarm.isEnabled },
                            set: { val in
                                var copy = db.alarms
                                if let idx = copy.firstIndex(where: { $0.id == alarm.id }) {
                                    copy[idx].isEnabled = val
                                    db.saveAlarms(copy)
                                    scheduler.schedule(copy[idx])
                                }
                            }
                        ))
                        .tint(FluidColors.accent)
                    }
                }
                .onDelete { offsets in
                    var copy = db.alarms
                    for idx in offsets { scheduler.cancel(copy[idx].id) }
                    copy.remove(atOffsets: offsets)
                    db.saveAlarms(copy)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(FluidColors.voidObsidian)
        .navigationTitle("Alarma musical")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .onAppear { scheduler.requestPermission() }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    DatePicker("Hora", selection: $selectedDate, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                    TextField("Etiqueta", text: $label)
                }
                .navigationTitle("Nueva alarma")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Guardar") {
                            let comps = Calendar.current.dateComponents([.hour, .minute], from: selectedDate)
                            let alarm = MusicAlarm(
                                hour: comps.hour ?? 8,
                                minute: comps.minute ?? 0,
                                track: db.favorites.first ?? db.history.first,
                                label: label
                            )
                            var copy = db.alarms
                            copy.append(alarm)
                            db.saveAlarms(copy)
                            scheduler.schedule(alarm)
                            showAdd = false
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }
}

struct AdminScreen: View {
    @State private var cloud = SupabaseClient.shared

    var body: some View {
        List {
            Section("Estado del sistema") {
                LabeledContent("Plataforma", value: "iOS (SwiftUI)")
                LabeledContent("Modo visual", value: DesignThemeManager.shared.current.displayName)
                LabeledContent("Sesión", value: cloud.session?.username ?? "Invitado")
                LabeledContent("Anuncios activos", value: "\(cloud.announcements.count)")
            }
        }
        .scrollContentBackground(.hidden)
        .background(FluidColors.voidObsidian)
        .navigationTitle("Admin")
    }
}
