# Swaprr

Uma app de Mac para trocar o formato de imagens sem perder qualidade.
Arraste imagens para a esquerda, escolha o formato e as convertidas aparecem à direita.

- **Entrada:** qualquer imagem que o macOS abra — JPEG, PNG, WebP, HEIC, TIFF, GIF, AVIF… — e pode misturar formatos.
- **Saída:** JPEG, PNG, HEIC, WebP, AVIF, TIFF, GIF, BMP, ICO, ICNS e PDF.
- PNG, TIFF, WebP e BMP são sem perdas; JPEG, HEIC e AVIF saem na qualidade máxima.
- A orientação da câmara é aplicada e os metadados (EXIF, GPS) acompanham a imagem.
- Uma imagem que já está no formato escolhido não é recomprimida.
- Os ficheiros são guardados junto aos originais, sem nunca substituir nada.

## Compilar

Precisa só das Command Line Tools do Xcode (`xcode-select --install`).

```bash
scripts/build-app.sh --open
```

A app fica em `build/Swaprr.app`. Na primeira vez o script descarrega e compila a
[libwebp](https://chromium.googlesource.com/webm/libwebp), porque o macOS lê WebP mas não o consegue gravar.

## Estrutura

| Pasta | O quê |
| --- | --- |
| `Sources/Swaprr` | A app em SwiftUI: interface (`ContentView`), estado (`Store`) e conversão (`Converter`) |
| `Resources` | `Info.plist` e ícone |
| `scripts` | Compilar a app e gerar o ícone |
| `vendor/CWebP` | Ponte entre o Swift e a libwebp |
| `design` | O protótipo HTML do design |
