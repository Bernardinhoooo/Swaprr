# Swaprr

Uma app de Mac para trocar o formato de imagens sem perder qualidade.
Arraste imagens para a esquerda, escolha o formato e as convertidas aparecem à direita.

- **Entrada:** qualquer imagem que o macOS abra — JPEG, PNG, WebP, HEIC, TIFF, GIF, AVIF… — e pode misturar formatos.
- **Saída:** JPEG, PNG, HEIC, WebP, AVIF, TIFF, GIF, BMP, ICO, ICNS e PDF.
- PNG, TIFF, WebP e BMP são sem perdas; JPEG, HEIC e AVIF saem na qualidade máxima.
- A orientação da câmara é aplicada e os metadados (EXIF, GPS) acompanham a imagem.
- Uma imagem que já está no formato escolhido não é recomprimida.
- Os ficheiros são guardados junto aos originais, sem nunca substituir nada.

## Instalar

1. Abra o `Swaprr-<versão>.dmg`.
2. Arraste o **Swaprr** para a pasta **Aplicações**.
3. Abra o Swaprr. Como a app ainda não está assinada pela Apple, o macOS avisa na primeira vez:
   carregue em **Concluído**, vá a **Definições do Sistema › Privacidade e Segurança** e, em baixo,
   carregue em **Abrir mesmo assim**. Só é preciso uma vez.

Funciona em Macs com Apple Silicon e Intel, com macOS 14 ou mais recente.

## Criar o instalador

```bash
scripts/make-dmg.sh
```

O ficheiro fica em `build/Swaprr-<versão>.dmg` (a versão vem do `Resources/Info.plist`).

## Compilar

Precisa só das Command Line Tools do Xcode (`xcode-select --install`).

```bash
scripts/build-app.sh --open
```

A app fica em `build/Swaprr.app`, para Apple Silicon e Intel. Na primeira vez o script descarrega e compila a
[libwebp](https://chromium.googlesource.com/webm/libwebp), porque o macOS lê WebP mas não o consegue gravar.

## Estrutura

| Pasta | O quê |
| --- | --- |
| `Sources/Swaprr` | A app em SwiftUI: interface (`ContentView`), estado (`Store`) e conversão (`Converter`) |
| `Resources` | `Info.plist` e ícone |
| `scripts` | Compilar a app e gerar o ícone |
| `vendor/CWebP` | Ponte entre o Swift e a libwebp |
| `design` | O protótipo HTML do design |
