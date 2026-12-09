# Fluidify para iPhone (Swift / SwiftUI)

Port nativo de **Fluidify Android** para iOS 17+ con la misma UI (los 3 modos: **Liquid Glass**, **Grafito** y **Liquid Obsidian**), mismos colores, tipografías, extracción local de YouTube Music sin Python, Supabase, LiveKit, ShazamKit y WidgetKit.

## Cómo abrir y compilar en Xcode (Mac)

1. Instala [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
2. Desde esta carpeta (`Fluidify iOS/`), ejecuta:
   ```bash
   xcodegen generate
   open Fluidify.xcodeproj
   ```
3. Selecciona tu equipo de firma (*Signing & Capabilities → Team*) en los targets `Fluidify` y `FluidifyWidget`, conecta tu iPhone y pulsa **Run (⌘R)**.

> Si no tienes Mac, puedes usar el workflow incluido en `.github/workflows/ios-build.yml` con GitHub Actions (`macos-15`) para compilar el proyecto automáticamente.
