<div align="center">

<img src="../assets/AppIcon_256.webp" width="112" height="112" alt="Ícone do Miro" />

# Miro

**Um tradutor nativo e silencioso em Liquid Glass para macOS.**

*Idiomas, refletidos com clareza óptica.*

<br />

[English](../README.md) · [简体中文](./README.zh-CN.md) · [繁體中文](./README.zh-TW.md) · [日本語](./README.ja.md) · [한국어](./README.ko.md) · [Français](./README.fr.md) · [Deutsch](./README.de.md) · [Español](./README.es.md) · **Português** · [Русский](./README.ru.md) · [Italiano](./README.it.md) · [العربية](./README.ar.md)

</div>

<br />

<div align="center">
  <img src="../assets/showcase/hero-demo.webp" width="960" alt="Orbe de tradução ao passar o cursor, Liquid Glass em múltiplas ilhas, streaming ao vivo e dock líquido de ações no Miro" />
</div>

<br />

## Filosofia

A maioria das ferramentas de tradução ocupa sua tela com caixas rígidas, barras abarrotadas e ruído visual. O **Miro** reduz a tradução à pura intenção: passe o cursor, digite, leia e permaneça no seu ritmo.

Construído nativamente em Swift e SwiftUI para **macOS 26+**, o Miro adota a linguagem material **Liquid Glass** da Apple — flutuando sobre sua área de trabalho como ilhas de vidro independentes que refratam a luz com leveza.

---

## Destaques

### Liquid Glass flutuante em múltiplas ilhas
- **Arquitetura de vidro desacoplada**: Uma barra superior dividida, um cartão editorial sem bordas e um dock flutuante de ações, separados por respiros reais para que seu papel de parede e seus documentos transpareçam naturalmente.
- **Transformação fluida em dois estados**: Chame o Miro como uma cápsula enxuta de entrada rápida no estilo Spotlight de 58pt; envie o texto e veja o painel se expandir suavemente para uma tela completa de tradução com tipografia adaptativa, **fonética IPA UK / US clicável** e etiquetas gramaticais.
- **Harmonia no Modo Claro e no Modo Escuro**: Realces ópticos nas bordas, contraste e translucidez calibrados para os modos claro e escuro, com estilos de vidro **Regular** e **Clear** e quatro temas Prism refrativos (`Glacier`, `Aurora`, `Amber` e `Pure`).

### Dock líquido de ações
- **Física de fusão ao arrastar**: Três cápsulas de vidro flutuantes — `Copiar`, `Origem | Destino` e `Ouvir` — formam um dock líquido e elástico logo abaixo da tradução.
- **Controle bilíngue sem esforço**: Destaca automaticamente o idioma estrangeiro conforme o seu idioma nativo; arraste a cápsula central para a esquerda para copiar ou para a direita para ouvir o texto original ou traduzido, com fusão orgânica do vidro, confirmação em esmeralda e ondas acústicas ao vivo.

<br />

<div align="center">
  <img src="../assets/showcase/features-showcase.webp" width="960" alt="Liquid Glass claro e escuro do Miro, temas Prism, matriz multimotor, atalhos personalizados e 12 idiomas" />
</div>

<br />

### Orbe óptico de tradução ao passar o cursor
- **Captura sem cliques**: Selecione texto em navegadores, PDFs ou editores e o discreto orbe de lente dupla do Miro surge acima à direita do cursor — deslize sobre ele para traduzir na hora, sem poluir a área de transferência.
- **Precisão por Acessibilidade e seguro para clique triplo**: A inspeção profunda em WebKit/Chromium reconhece seleções reais de texto, preserva a seleção por clique duplo e triplo e ignora automaticamente cliques no Finder, botões e controles deslizantes.

### Matriz multimotor e fonética offline
- **Tradução gratuita sem configuração**: Pronto para uso imediato com Google como motor principal e contingência automática, divisão semântica concorrente para textos longos, **cache LRU instantâneo de 0ms**, **fonética IPA UK / US offline** com áudio ao clique e marcações gramaticais.
- **Traga sua própria IA em streaming**: Conecte **DeepSeek**, **OpenRouter**, **Gemini**, **SiliconFlow**, **Ollama** local ou qualquer endpoint Chat Completions compatível com OpenAI, com streaming token a token ao vivo e teste de conexão integrado.

### Detecção inteligente em 12 idiomas e idioma nativo
- **Textos mistos e idioma nativo**: Detecta e traduz automaticamente entre **12 idiomas** — inglês, chinês simplificado, chinês tradicional, japonês, coreano, francês, alemão, espanhol, português, russo, italiano e árabe — usando seu **Idioma nativo** para orientar roteamento, fonética estrangeira e leitura padrão.
- **Inversão bidirecional em um clique**: Evita traduções redundantes para o mesmo idioma e inverte origem e destino instantaneamente.

### Atalhos globais, atualização nativa e fluxo inteligente de janelas
- **Detecção de conflitos em tempo real**: Grave atalhos globais personalizados para alternar o painel flutuante com foco automático (`⌥ Space`) e traduzir o texto selecionado (`⌥ D`), aplicados imediatamente com verificação de conflitos.
- **Atualizador automático integrado**: Verifica GitHub Releases nativamente com **verificação SHA-256**, faz substituição atômica e reinício em um clique e reconcilia permissões de Acessibilidade após atualizar.
- **Prioridade de ajustes e barra de menus**: As preferências ficam em primeiro plano e restauram o painel ao fechar; ícone Retina de lente dupla, pausa do orbe em um clique, instância única, abertura ao iniciar sessão e **8 idiomas de interface**.

---

<div align="center">
  <sub>Projetado para macOS 26+ · Feito com Swift, SwiftUI e Liquid Glass nativo · <a href="https://github.com/xhornleo/Miro/releases/latest">Última versão</a></sub>
</div>
