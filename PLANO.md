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

## Andamento

- [x] v0.1: análise só leitura, lista por tamanho, detalhamento, Finder e exportação em Markdown.
- [ ] Limpeza dos itens selecionados (com confirmação e Lixeira).
- [ ] Medição com senha de administrador para as pastas do sistema.

## Decisões em aberto

- Rodar com `sudo` para medir pastas do sistema, ou ficar só no que o usuário enxerga.
- Formato do relatório: Markdown, CSV ou página HTML.
