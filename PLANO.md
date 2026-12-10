# Plano — reduzir "Dados do Sistema" no macOS

Alvo: a categoria **Dados do Sistema** (System Data) em
*Ajustes do Sistema → Geral → Armazenamento*. O macOS joga ali tudo o que não
encaixa nas outras categorias, por isso ela costuma crescer sem explicação.

## Fase 1 — Medir (só leitura, nada é apagado)

Levantar o tamanho de cada suspeito e guardar um retrato com data em `relatorios/`.

| Suspeito | Onde fica | Como medir |
|---|---|---|
| Snapshots locais do Time Machine | APFS | `tmutil listlocalsnapshots /` |
| Caches de apps | `~/Library/Caches`, `/Library/Caches` | `du -sh` |
| Logs e diagnósticos | `~/Library/Logs`, `/private/var/log`, `/Library/Logs/DiagnosticReports` | `du -sh` |
| Arquivos temporários | `/private/var/folders` | `du -sh` (precisa de sudo para tudo) |
| Swap e imagem de hibernação | `/private/var/vm` | `du -sh` |
| Xcode | `~/Library/Developer` (DerivedData, Archives, simuladores, DeviceSupport) | `du -sh`, `xcrun simctl list` |
| Backups de iPhone/iPad | `~/Library/Application Support/MobileSync/Backup` | `du -sh` |
| Docker / VMs | `~/Library/Containers/com.docker.docker`, imagens de VM | `du -sh`, `docker system df` |
| Gerenciadores de pacotes | Homebrew, npm, pip, Cargo, Gradle, CocoaPods | `brew cleanup -n`, `du -sh` nos caches |
| Containers de apps | `~/Library/Containers`, `~/Library/Group Containers` | `du -sh` por app |
| Atualizações baixadas | `/Library/Updates`, instaladores do macOS | `du -sh` |
| Índice do Spotlight | `/System/Volumes/Data/.Spotlight-V100` | `du -sh` (sudo) |

Saída esperada: tabela ordenada por tamanho, com quanto cada item representa do
total de Dados do Sistema mostrado nos Ajustes.

## Fase 2 — Classificar

Para cada item medido, decidir:

- **Seguro apagar** — o sistema ou o app recria sozinho (caches, DerivedData, logs antigos).
- **Apagar com cuidado** — dados que podem fazer falta (backups de iPhone, simuladores, imagens Docker).
- **Não mexer** — swap, Spotlight, arquivos do sistema protegidos (SIP).

## Fase 3 — Limpar

- Script com modo **simulação** por padrão (mostra o que faria e quanto liberaria).
- Execução real só com confirmação item a item.
- Preferir as ferramentas oficiais quando existirem (`tmutil deletelocalsnapshots`,
  `xcrun simctl delete unavailable`, `brew cleanup`, `docker system prune`).
- Medir de novo depois e registrar o ganho.

## Fase 4 — Manter

- Relatório periódico (ex.: mensal) comparando com o anterior.
- Alerta quando um item crescer além de um limite.

## Decisões tomadas

- **Swift + SwiftUI**, app nativo compilado com `swiftc` via `build.sh`, sem Xcode
  (mesmo esquema do BarStats). É compilado, usa as APIs do próprio macOS para medir
  o espaço real em disco (`totalFileAllocatedSize`) e não depende de nada instalado.
- **Interface mínima:** uma janela com
  - botão **Analisar** e barra de progresso;
  - lista dos itens ordenada por tamanho, com selo *Seguro / Cuidado / Não mexer*;
  - caixa de seleção nos itens apagáveis, total selecionado no rodapé;
  - botão **Limpar selecionados** (sempre pede confirmação e manda para a Lixeira
    quando possível) e **Mostrar no Finder** em cada item.

## Versão 0.2 — app de limpeza completo

Janela com barra lateral, visual escuro nas cores do ícone. Cada módulo em sua pasta:

| Módulo | Pasta | O que faz |
|---|---|---|
| Escaneamento rápido | `Sources/Cleanup` | Tela inicial: um botão que escaneia e oferece limpar o que é seguro |
| Limpeza do sistema | `Sources/Cleanup` | Caches, logs, temporários, Xcode, caches de desenvolvimento, Lixeira |
| Desinstalador | `Sources/Uninstaller` | Remove apps junto com as sobras em ~/Library |
| Grandes e antigos | `Sources/LargeFiles` | Arquivos pesados e esquecidos na pasta pessoal |
| Mapa do disco | `Sources/DiskMap` | Gráfico radial das pastas por tamanho, navegável |

Base comum em `Sources/Core/Shared.swift` (tema, medição, `FileOps`) e a janela em `Sources/Shell`.

### Regras de segurança

- Tudo que é apagado vai para a **Lixeira**, sempre depois de uma confirmação
  (a única remoção definitiva é esvaziar a própria Lixeira, também confirmada).
- `FileOps.isProtected` recusa pastas do sistema e as pastas principais do usuário.
- Itens que exigem administrador aparecem desabilitados (sem `sudo` por enquanto).

### Restrição do ambiente

Compila só com as Command Line Tools, sem Xcode. Nelas falta o plugin de macros do
SwiftUI, então **`@State` e `#Preview` não compilam**: o estado das telas fica em
`ObservableObject` com `@Published`.

## Andamento

- [x] v0.1: análise só leitura, lista por tamanho, detalhamento, Finder e exportação em Markdown.
- [x] v0.2: os cinco módulos acima, ícone novo, README com banner e capturas de tela.
- [ ] Medição e limpeza com senha de administrador para as pastas do sistema.
- [ ] Mais módulos: itens de início de sessão, manutenção (DNS, Spotlight), privacidade.
