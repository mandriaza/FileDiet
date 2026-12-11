# Concorrentes do FileDiet

Levantamento de 2026-12-11 (duas passadas de pesquisa). Fontes: sites oficiais, centrais de ajuda e notas de versão; quando o site
oficial não pôde ser lido, análises de terceiros (algumas escritas por concorrentes, indicado na ficha).
"(não confirmado)" = não encontrado em fonte oficial. Preços mudam por loja e país: valem como referência.

## Resumo

| App | Fabricante | Preço (na data) | Forma | Foco |
|---|---|---|---|---|
| CleanMyMac | MacPaw | assinatura (≈US$40/ano; "a partir de US$3,33/mês") ou compra única ≈US$120; teste 7 dias; também no Setapp | GUI | Suíte completa: limpeza, malware, atualizador, menu bar |
| OnyX | Titanium Software | grátis (doação) | GUI | Manutenção e ajustes ocultos do macOS, para usuário técnico |
| Mole | tw93 (open source) | CLI grátis (GPL-3.0); app "Mole for Mac" US$19 único | CLI + app | Limpeza para desenvolvedores, dry-run, JSON |
| iBoysoft Cleaner | iBoysoft | US$29,95/ano ou US$59,95 vitalício | GUI | Limpador simples com explicação por IA |
| iBoysoft DiskGeeker | iBoysoft | Free / US$29,95/ano / US$89,95/ano (Pro) | GUI | Gerência de discos (NTFS, clonagem, criptografia) |
| Avast Cleanup Premium | Gen Digital | assinatura ≈US$60–66/ano (não confirmado); sem licença só escaneia | GUI | Limpeza + fotos + navegador |
| MacKeeper | Clario Tech | US$71,40/ano (1 Mac), US$89,40/ano (3 Macs), US$14,95/mês | GUI | Suíte com antivírus, VPN, bloqueio de anúncios |
| CCleaner for Mac | Gen Digital (Piriform) | grátis limitado; Pro ≈US$39,95/ano (não confirmado) | GUI | Limpeza minimalista + navegador |
| MacCleaner Pro | Nektony | US$39,95/ano ou US$85,95 vitalício; teste 2 dias | GUI (pacote de 6 apps) | Limpeza + desinstalador forte + duplicados |
| MacBooster 8 | IObit | ≈US$40–60/ano (não confirmado) | GUI | Limpeza + antimalware + RAM |

## Matriz de funcionalidades

Legenda: ✓ tem · ~ parcial ou não confirmado · — não tem/não encontrado.
Colunas: CMM CleanMyMac · ONX OnyX · MOL Mole · IBC iBoysoft Cleaner · IDG DiskGeeker · AVA Avast ·
MKP MacKeeper · CCL CCleaner · MCP MacCleaner Pro · MBO MacBooster · **FD FileDiet**

| Área | Funcionalidade | CMM | ONX | MOL | IBC | IDG | AVA | MKP | CCL | MCP | MBO | **FD** |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Limpeza | Caches, logs e temporários do sistema e de apps | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Limpeza | Xcode (DerivedData, simuladores, suporte a aparelhos) | ✓ | — | ~ | ✓ | — | — | — | ~ | — | — | ✓ |
| Limpeza | Caches de ferramentas de dev (npm, pip, Homebrew…) | — | — | ✓ | — | — | — | — | ~ | — | — | ✓ |
| Limpeza | Artefatos de projetos (node_modules, target, venv) | — | — | ✓ | — | — | — | — | — | — | — | — |
| Limpeza | Arquivos de IA / modelos locais | ✓ | — | — | — | — | — | — | — | — | — | — |
| Limpeza | Arquivos de idioma | ✓ | — | — | — | — | — | ~ | — | ✓ | — | — |
| Limpeza | Binários universais (remover código Intel) | ✓ | — | ✓ | — | — | — | — | — | — | — | — |
| Limpeza | Anexos do Mail | ✓ | — | — | — | — | — | ~ | — | ✓ | ✓ | — |
| Limpeza | Instaladores esquecidos (DMG, PKG, ZIP) | ✓ | — | ✓ | — | — | — | — | — | ✓ | — | ~ |
| Limpeza | Downloads antigos | ✓ | — | — | ✓ | — | ✓ | — | ✓ | ✓ | — | — |
| Limpeza | Backups de iPhone/iPad | ✓ | — | — | — | — | — | — | — | — | — | ✓ |
| Limpeza | Lixeiras (inclusive de discos externos e do Mail) | ✓ | ✓ | ✓ | ✓ | — | ✓ | — | ✓ | ✓ | ✓ | ~ |
| Limpeza | Snapshots locais do Time Machine | ✓ | ✓ | — | — | — | — | — | — | — | — | ✓ |
| Limpeza | Espaço purgável | ✓ | — | — | — | — | — | — | — | ✓ | — | — |
| Limpeza | Swap | — | ✓ | — | — | — | — | — | — | — | — | ✓ |
| Limpeza | Preferências quebradas, itens de login quebrados, usuários excluídos | ✓ | — | — | — | — | — | — | — | — | — | — |
| Limpeza | Nuvem (iCloud, Google Drive, OneDrive, Dropbox) | ✓ | — | — | — | — | — | — | — | — | — | — |
| Limpeza | E-mail (Gmail em massa, newsletters) | ✓ | — | — | — | — | — | — | — | — | — | — |
| Limpeza | Discos externos | ~ | — | ~ | ✓ | — | ✓ | — | ✓ | ✓ | — | — |
| Apps | Desinstalador com restos | ✓ | ✓ | ✓ | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Apps | Restos de apps já apagados | ✓ | — | ✓ | ✓ | — | ✓ | ✓ | — | ✓ | ✓ | ✓ |
| Apps | Filtros: sem uso, grandes, incompatíveis | ✓ | — | — | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Apps | Resetar app ao estado inicial | — | — | — | — | — | — | — | — | ✓ | ✓ | — |
| Apps | Histórico e restauração do que foi removido | — | — | ✓ | — | — | — | — | — | ✓ | — | — |
| Apps | Extensões de navegador, plugins, painéis de preferência | — | — | — | — | — | — | ✓ | — | ✓ | — | — |
| Apps | Atualizador de apps de terceiros | ✓ | — | — | — | — | — | ✓ | ~ | ✓ | — | — |
| Apps | Resumo do app por IA | — | — | — | — | — | — | — | — | ✓ | — | — |
| Espaço | Arquivos grandes e antigos | ✓ | — | — | ✓ | ~ | — | — | ✓ | ✓ | ✓ | ✓ |
| Espaço | Mapa visual do disco | ✓ | — | ✓ | ✓ | ✓ | — | — | — | ✓ | — | ✓ |
| Espaço | Explicação do arquivo por IA ("é seguro apagar?") | ✓ | — | — | ✓ | ✓ | — | — | — | — | — | — |
| Espaço | Duplicados exatos | ✓ | ✓ | — | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ | ~ |
| Espaço | Fotos semelhantes | ✓ | — | — | ✓ | — | ✓ | ✓ | — | ✓ | ~ | — |
| Espaço | Fotos ruins (borradas, escuras) | — | — | — | — | — | ✓ | — | ✓ | — | — | — |
| Espaço | Pastas duplicadas, áudio semelhante, mesclar pastas | — | — | — | — | — | — | — | — | ✓ | — | — |
| Espaço | Arquivos ocultos (mostrar/buscar) | — | ✓ | — | — | — | — | — | — | ✓ | — | — |
| Espaço | Trituradora (apagar sem recuperação) | ~ | ✓ | — | ✓ | — | — | ~ | — | — | — | — |
| Desempenho | Itens de início, agentes e daemons | ✓ | — | ~ | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Desempenho | Liberar RAM | ✓ | — | — | ✓ | — | — | ✓ | — | ✓ | ✓ | ✓ |
| Desempenho | Apps pesados / encerrar processos | ~ | — | ~ | — | — | — | — | — | ✓ | ✓ | — |
| Manutenção | Limpar cache de DNS | ✓ | — | ✓ | ✓ | — | — | — | — | — | — | ✓ |
| Manutenção | Reindexar Spotlight | ✓ | ✓ | ✓ | ✓ | — | — | — | — | ✓ | — | ✓ |
| Manutenção | Reindexar / acelerar o Mail | ✓ | ✓ | — | — | — | — | — | — | ✓ | — | — |
| Manutenção | Reconstruir Launch Services e outras bases | — | ✓ | ~ | — | — | — | — | — | — | — | ✓ |
| Manutenção | Cache de fontes | — | ✓ | — | — | — | — | — | — | — | — | ✓ |
| Manutenção | Scripts periódicos | ✓ | ✓ | — | — | — | — | — | — | — | — | — |
| Manutenção | Reparar permissões de disco | ✓ | ~ | — | — | — | — | — | — | — | ✓ | — |
| Manutenção | Verificar / reparar disco | — | ✓ | ✓ | — | ✓ | — | — | — | — | ~ | ✓ |
| Manutenção | Quick Look, estado salvo de apps, vacuum de SQLite | — | ~ | ✓ | — | — | — | — | — | — | — | ~ |
| Manutenção | Ajustes ocultos (Finder, Dock, capturas de tela, animações) | — | ✓ | — | — | — | — | — | — | — | — | — |
| Privacidade | Limpar dados de navegadores | ✓ | ✓ | — | ✓ | — | ✓ | — | ✓ | — | ✓ | ✓ |
| Privacidade | Itens recentes, redes Wi-Fi salvas | ✓ | ~ | — | — | — | — | — | — | — | ✓ | ~ |
| Privacidade | Limpeza automática de navegador / exceções de cookies | — | — | — | — | — | ✓ | — | ✓ | — | — | — |
| Privacidade | Permissões de apps (câmera, microfone, pastas) | ✓ | — | — | — | — | — | — | — | ✓ | — | — |
| Privacidade | Bloquear acesso à rede por app | — | — | — | — | — | — | — | — | ✓ | — | — |
| Privacidade | Abas duplicadas ou pesadas do Chrome | ✓ | — | — | — | — | — | — | — | — | — | — |
| Privacidade | Bloqueio de anúncios, VPN, vazamento de dados | — | — | — | — | — | — | ✓ | ~ | — | — | — |
| Segurança | Varredura e remoção de malware/adware | ✓ | — | — | — | — | — | ✓ | — | — | ✓ | — |
| Segurança | Proteção em tempo real | ✓ | — | — | — | — | — | ✓ | — | — | — | — |
| Segurança | Status de Gatekeeper, SIP, firewall, XProtect | — | ✓ | — | — | — | — | — | — | — | ~ | — |
| Segurança | Controle de pendrives (USB Defender) | — | — | — | — | ✓ | — | — | — | — | — | — |
| Monitor | Ícone/painel na barra de menus | ✓ | — | ✓ | — | — | — | ✓ | ✓ | ✓ | ✓ | — |
| Monitor | CPU, RAM, disco, rede, bateria | ✓ | ~ | ✓ | — | — | ✓ | ✓ | ✓ | ✓ | ✓ | ~ |
| Monitor | Alertas (pouco espaço, lixeira cheia, RAM alta) | ✓ | — | ✓ | — | — | ✓ | ✓ | — | — | — | — |
| Monitor | Ventoinha, carga da bateria, manter tela ligada | — | — | ✓ | — | — | — | — | — | — | — | — |
| Automação | Varredura ou limpeza agendada | — | ~ | — | — | — | ✓ | ✓ | ~ | — | — | — |
| Automação | Lembretes / assistente de próximos passos | ✓ | — | — | — | — | — | ✓ | — | — | — | — |
| Automação | Linha de comando, JSON, dry-run, histórico de operações | — | — | ✓ | — | — | — | — | — | — | — | — |
| Automação | Início/repouso/desligamento agendado | — | ✓ | — | — | — | — | — | — | — | — | — |
| Disco | NTFS/BitLocker, clonagem, criptografia, benchmark, backup por versões, instaladores do macOS, unidades de rede | — | — | — | — | ✓ | — | — | — | — | — | — |
| Comercial | Grátis por completo | — | ✓ | ✓ | — | — | — | — | — | — | — | ✓ |
| Comercial | Suporte humano 24/7 | — | — | — | — | — | — | ✓ | ~ | — | — | — |

Notas da coluna FD (estado em 2026-12-11, v0.3.2): "Duplicados ~" = só marca nome+tamanho em Grandes e
antigos; "Lixeiras ~" = só a Lixeira do usuário; "Instaladores ~" = só atualizações de
iPhone/iPad (IPSW) e atualizações baixadas do macOS; "Monitor ~" = só o espaço livre no rodapé;
"Recentes/Wi-Fi ~" = limpa itens recentes, redes Wi-Fi só são mostradas; "Quick Look ~" = só o cache do
Quick Look (na Privacidade).

## Fichas

### CleanMyMac (MacPaw) — série 5.7 (a página oficial indica 5.7.x; build exato divergiu entre leituras)
- **Preço:** assinatura mensal/anual ou compra única (só a versão maior atual); MacPaw Store, App Store e
  Setapp; 1, 2 ou 5 Macs; reembolso 30 dias. Sem plano pago, só escaneia. Macworld cita edições Basic e
  Plus (Space Lens e Cloud Cleanup só no Plus) — (não confirmado).
- **Mudança em relação ao CleanMyMac X (out/2024):** redesenho, 6 módulos e 25+ ferramentas, Assistente
  com relatórios de saúde e lembretes, My Clutter renovado, permissões de apps no Protection, menu bar nova.
- **Histórico da série 5:** 5.0 redesenho (out/2024) · 5.0.5 espaço purgável · 5.1 Space Lens em bolhas ·
  5.2.1 Cloud Cleanup (iCloud, Google Drive, OneDrive) · 5.2.6 Smart Insights (Apple Intelligence explica
  arquivos do sistema) · 5.3 Dropbox · 5.4 My Activity · 5.5 My Tools · 5.5.5 Applications escaneia em
  segundo plano · 5.6 central de notificações · 5.7 Email Cleanup (Gmail) · 5.7.1 Screen Cleaning Mode ·
  5.7.2 Browser Care (extensão do Chrome).
- **Smart Care:** uma passada com limpeza, ameaças, desempenho, atualizações e espaço; exclusões em
  Ajustes › Scanning e "Safety Database" contra erros de limpeza.
- **Cleanup:** preferências quebradas, versões de documentos, caches e logs, lixo do Xcode, arquivos de IA e
  modelos locais, anexos do Mail, lixeiras (externas, Mail, disco), itens de login quebrados, usuários
  excluídos, backups de iOS, idiomas, binários universais.
- **Protection (Moonlock Engine):** malware, adware, ransomware, cryptominers; monitor em tempo real e
  varredura em segundo plano (DMG, anexos, compactados); privacidade (Safari, Chrome, Firefox, recentes,
  Wi-Fi); permissões de apps.
- **Performance:** itens de login e em segundo plano; manutenção (DNS, RAM, purgável, scripts periódicos,
  Spotlight, permissões, acelerar Mail, snapshots do Time Machine; scripts periódicos só até o Ventura e
  liberar RAM só em Intel; nenhuma das 8 na edição da App Store).
- **Applications:** desinstalador, restos e instaladores, atualizador (apps de fora da App Store e macOS).
- **My Clutter:** grandes e antigos, duplicados, imagens semelhantes, downloads (Chrome, Safari, Slack).
- **Space Lens:** mapa de bolhas. **Cloud Cleanup:** iCloud, Google Drive, OneDrive, Dropbox.
- **Outros:** Email Cleanup (Gmail), Browser Care (abas do Chrome), modo de limpar tela, My Tools,
  My Activity (estatísticas), Smart Insights (IA). Trituradora e Assistente: (não confirmado) na série 5.
- **Menu bar:** bateria, dispositivos, CPU, rede, RAM, armazenamento, saúde; alertas (bateria, lixeira cheia,
  RAM alta, apps travados, pouco espaço, malware, apps para atualizar); lembretes de limpeza.
- **Agendamento de limpeza:** não existe nas fontes lidas (só monitor em tempo real e lembretes).
- **Diferenciais:** escopo enorme num app, interface simples, acessibilidade (VoiceOver, Reduce Motion).
- **Críticas:** caro; compra única sem upgrade; antimalware deixou passar ameaças em teste (Macworld);
  versão da App Store perde manutenção, alertas e parte da limpeza; Cloud Cleanup pede acesso às contas.
- **Fontes:** macpaw.com/cleanmymac · macpaw.com/cleanmymac/mac-cleanup ·
  macpaw.com/support/cleanmymac/knowledgebase/{purchase-options,editions,missing-features,moonlock-engine} ·
  macrumors.com/2024/10/16/macpaw-releases-redesigned-cleanmymac · macworld.com (análise do X) ·
  macpaw.com/cleanmymac/whats-new · macpaw.com/support/cleanmymac/knowledgebase/{feature-plans,maintenance-tasks,smart-care} ·
  apps.apple.com/us/app/cleanmymac/id1339170533.

### OnyX (Titanium Software) — v5.1.3 (3/12/2026)
- **Preço:** grátis (doação), sem registro; uma versão por macOS; assinado e notarizado; ≈7 MB.
- **Manutenção:** verificar sistema de arquivos; reconstruir Spotlight, Mail, Launch Services, CoreDuet,
  cache XPC; limpeza em grupos (Sistema, Apps, Internet, Outros: caches, fontes, logs, diagnósticos,
  estados salvos, histórico de navegadores, itens recentes, protetores de tela e papéis de parede baixados);
  scripts periódicos; forçar esvaziar Lixeira; "Run Tasks" em lote; desinstalador de apps. Reparar
  permissões: (não confirmado) na versão atual.
- **Utilitários:** snapshots APFS (criar/apagar), contabilidade de processos, início/repouso/desligamento
  agendado, atalhos para apps escondidos (Storage Management, Screen Sharing, Wireless Diagnostics,
  Directory Utility, Calibrador de Tela, manuais UNIX).
- **Arquivos:** mostrar/ocultar itens, checksum, duplicados exatos e AppleDouble, apagar com 3 passagens.
- **Parâmetros:** dezenas de ajustes de Finder, Dock, Safari, menus, login, Launchpad, capturas de tela,
  animações (com restaurar padrão).
- **Segurança/Info:** Gatekeeper e SIP (firewall e XProtect: não confirmado); memória, swap (esvaziar),
  volumes, kernel, estado térmico. Aba "Automation" e agendamento de início/desligamento: (não confirmado).
- **Não tem:** malware, fotos semelhantes, atualizador, menu bar, itens de login, alertas, revisão por item.
- **Críticas:** para usuário técnico, explica pouco, tarefas lentas sem progresso.
- **Fontes:** titanium-software.fr/en/onyx.html · titanium-software.fr/en/onyx_release.html ·
  titanium-software.fr/en/license.html ·
  en.wikipedia.org/wiki/OnyX · thesweetbits.com/tools/onyx-mac · (concorrentes) macpaw.com/reviews/onyx-review,
  mackeeper.com/blog/onyx-review. Detalhe das abas vem de análises — (não confirmado em fonte oficial).

### Mole (tw93/Mole, comando `mo`)
- **Preço:** CLI grátis e open source (GPL-3.0), via Homebrew; macOS 12+; também Windows/Linux. App nativo
  "Mole for Mac" fechado, US$19 único (2 Macs), macOS 14+, com menu bar, ventoinha e carga da bateria.
- **`mo clean`:** caches, logs, temporários, caches de dev, restos de apps, Lixeira; pula apps abertos e
  explica; `--dry-run`, `--whitelist` (`~/.config/mole/whitelist`).
- **`mo uninstall`:** app + LaunchAgents, preferências e restos; `--list` JSON, `--dry-run`, `--permanent`,
  `--keep-data`; lista referências em shell/MCP sem editar.
- **`mo optimize`:** caches e serviços (Finder, DNS, bancos), verificação de disco; no app também Spotlight,
  Quick Look, vacuum de SQLite, estado salvo, auditoria de itens de login, agentes órfãos.
- **`mo analyze`:** explorador de disco interativo com prévia e envio à Lixeira; `--json`.
- **`mo status`:** painel ao vivo com nota de saúde (CPU, RAM, disco, SMART, I/O, térmica, bateria, rede,
  GPU, processos com sparklines), alertas de CPU, processos zumbis; `--json --watch`.
- **`mo purge`:** node_modules, target, .build, dist, venv por projeto; protege projetos recentes e Git.
- **`mo installer`:** DMG/PKG/ISO/XIP/ZIP em Downloads, Desktop, Homebrew, iCloud, Mail, Telegram.
- **`mo slim`:** remove código Intel de apps universais (envia original à Lixeira).
- **Outros:** `mo history` (log de operações), `mo touchid` (Touch ID para sudo), Raycast/Alfred, `llms.txt`.
- **Críticas:** só terminal na versão grátis; `clean`, `purge` e `installer` apagam definitivamente; sem
  duplicados nem fotos semelhantes.
- **Fontes:** github.com/tw93/Mole · mole.fit · mole.tw93.fun/docs.

### iBoysoft Cleaner
- **Preço:** US$29,95/ano ou US$59,95 vitalício (1 Mac); teste escaneia tudo, sem limpar; macOS 11–27.
- **Smart Scan:** downloads antigos, caches de apps, sistema e navegadores, logs, Xcode, Lixeira.
- **Desinstalador:** grupos Aplicativos, Grandes (>100 MB), Grandes e antigos, Incompatíveis, Restos,
  Store, Vendor; mostra arquivos associados.
- **Grandes arquivos** (mínimo ajustável, inclui discos externos, por tipo); **duplicados** lado a lado;
  **fotos semelhantes**; **otimizador de espaço** por pasta com explicação por IA e fila de exclusão.
- **Itens de login** (por usuário, root, serviços, Privileged Helper Tool).
- **Utilitários:** liberar RAM, trituradora, reindexar Spotlight, limpar DNS.
- **Críticas:** sem antimalware; exclusão do otimizador é permanente; sem análises independentes.
- **Fontes:** iboysoft.com/mac-cleaner.html · iboysoft.com/mac-cleaner/online-help.html ·
  iboysoft.com/mac-cleaner/purchase.html.

### iBoysoft DiskGeeker — v4.8
- **Preço:** Free / Basic US$29,95/ano / Pro US$89,95/ano; macOS 10.13–27.
- **Discos Windows:** NTFS leitura e escrita, BitLocker (ext4 não confirmado).
- **Gerência:** montar/desmontar/ejetar, unidades de rede SMB/AFP/FTP.
- **Criptografia:** BitLocker e FileVault; bloquear e desbloquear volumes.
- **Clonagem** de disco e de partição; **File Keeper** (backup por versões em APFS);
  **USB Defender** (senha para pendrives, whitelist).
- **Reparo/diagnóstico:** First Aid, teste de velocidade de leitura e escrita.
- **Espaço:** análise com explicação por IA, lixo do sistema.
- **Instaladores do macOS:** baixar DMG/ISO (10.6 a 27) e criar pendrive de instalação.
- **Não é limpador completo:** sem duplicados, desinstalador, navegador, monitor.
- **Fontes:** iboysoft.com/disk-utility · iboysoft.com/disk-utility/online-help.html.

### Avast Cleanup Premium (Mac)
- **Preço:** assinatura anual (≈US$60–66, fonte de 2022/2023 — não confirmado); sem licença só escaneia.
- **Limpeza rápida** e **excesso de arquivos** (cache, logs, Lixeira, downloads).
- **Navegador:** modos básico/completo/personalizado, histórico mais antigo que X, varredura automática
  agendada por navegador, exceções de cookies.
- **Duplicados** (idênticos); **fotos** desfocadas, escuras e semelhantes; **desinstalador** com filtros de
  não usados e grandes; **itens de início**; **monitor** de CPU, disco e bateria; **alertas** (excesso,
  pouco espaço, Lixeira cheia); limpeza de discos externos.
- **Só no Windows:** registro, desfragmentador, recuperação, atualizador, Undo Center.
- **Críticas:** notificações demais, varreduras longas, sem antimalware.
- **Fontes:** support.avast.com/en-us/article/139 · support.avast.com/en-us/article/40/?option=mac ·
  techradar.com/reviews/avast-cleanup-premium · (concorrente) macpaw.com/reviews/avast-review.

### MacKeeper (Clario Tech)
- **Preço:** 12 meses 1 Mac US$71,40; 3 Macs US$89,40; mensal US$14,95; garantia 14 dias; versão grátis
  escaneia (uma correção grátis por ferramenta — não confirmado).
- **Segurança:** antivírus em tempo real com quarentena; Adware Cleaner; ID Theft Guard (vazamentos).
- **Limpeza:** Safe Cleanup (caches e logs); duplicados e fotos/capturas semelhantes com nível ajustável;
  Smart Uninstaller (restos, plugins, widgets, painéis; apps sem uso há 6 meses).
- **Desempenho:** Memory Cleaner; Login Items com processos suspeitos; Update Tracker (atualizar apps).
- **Privacidade:** StopAd (extensão Safari/Chrome); VPN Private Connect.
- **Transversais:** Find & Fix (tudo de uma vez), varredura diária automática, menu bar, chat 24/7,
  suporte remoto Premium.
- **Críticas:** reputação antiga (marketing agressivo, vazamento de 2015); caro; picos de CPU.
- **Fontes:** mackeeper.com · mackeeper.com/pricing · mackeeper.com/product ·
  mackeeper.com/help/what-is-mackeeper · macworld.com/article/668110/mackeeper-5-review.html.

### CCleaner for Mac (Gen Digital)
- **Preço:** grátis limitado (limpeza manual); Pro ≈US$39,95/ano; planos multiplataforma com VPN
  (não confirmado — site oficial não pôde ser lido).
- **Limpeza:** Quick Clean (cache, logs, Lixeira, downloads, grandes, lixo de dev), Clean Clutter item a
  item, duplicados (inclusive discos externos), Analyze Photos (duplicadas e de baixa qualidade),
  esvaziar Lixeira automaticamente (Pro).
- **Apps:** desinstalador com filtros (sem uso há 6 meses, >1 GB).
- **Sistema:** itens de início, monitor (especificações, sensores, disco, bateria), menu bar.
- **Privacidade:** Safari, Chrome, Firefox por tipo de dado; limpeza automática no Pro.
- **Agendamento:** fontes se contradizem (não confirmado).
- **Críticas:** interface desajeitada, suporte difícil, falsos positivos em fotos, histórico de segurança
  (2017, versão Windows).
- **Fontes:** macworld.com/article/352988/cccleaner-review-macos.html · drbuho.com/review/ccleaner-for-mac-review ·
  newsroom.gendigital.com (lançamento do CCleaner for Mac 2) · (concorrentes) cleanmymac.com/blog/ccleaner-for-mac-review,
  mackeeper.com/blog/ccleaner-review.

### MacCleaner Pro (Nektony) — pacote de 6 apps, v4.0.5
- **Preço:** US$14,95/mês, US$39,95/ano ou US$85,95 vitalício; teste 2 dias; grátis após o teste: escanear,
  Speed Up, Memory Cleaner, Funter. Apps também vendidos avulsos.
- **App principal:** Fast/Deep Cleanup (caches, logs, temporários, instaladores, idiomas, anexos do Mail,
  capturas de tela, Lixeira, compactados, downloads, espaço purgável); Speed Up (Login Items, Launch
  Agents, Daemons, apps pesados por RAM/CPU, reindexar Spotlight e Mail, extensões de navegador);
  Manage Files por categoria; Biggest Files; tudo vai para a Lixeira.
- **App Cleaner & Uninstaller:** restos por bundle ID, restos de apps apagados, remoção em lote,
  atualizador (App Store, Sparkle, Homebrew, GitHub…), resetar app, extensões/plugins/painéis, controle de
  rede por app, auditoria de permissões e notarização, histórico com restauração, resumo por IA, modo Expert.
- **Duplicate File Finder:** por conteúdo (SHA-256), pastas duplicadas e semelhantes, fotos semelhantes
  (JPG/HEIC, slider), áudio semelhante, comparar arquivos, Smart Select, mesclar pastas, restaurar.
- **Disk Space Analyzer:** sunburst, maiores itens, discos externos, ocultos.
- **Memory Cleaner (grátis):** liberar RAM, uso por app, limpeza automática, encerrar travados, menu bar.
- **Funter (grátis):** mostrar/ocultar arquivos ocultos, busca dentro de pacotes.
- **Não faz:** antimalware, limpeza de cookies/histórico.
- **Fontes:** nektony.com/llms.txt · nektony.com/store · nektony.com/knowledge/maccleaner-pro-overview ·
  nektony.com/knowledge/duplicate-file-finder-overview.

### MacBooster 8 (IObit)
- **Preço:** ≈US$40–60/ano conforme o número de Macs (não confirmado); versão grátis só diagnostica.
- **System Junk** (20+ tipos, anexos de e-mail, restos); **Large & Old Files**; **duplicados** (converte em
  aliases); **Virus Scan** e **Malware Removal** (sem tempo real); **Privacy** (cookies, senhas salvas,
  recentes, HTML5, Safari e Chrome); **Turbo Boost** (permissões de disco, caches de terceiros);
  **Memory Clean**; **Startup Optimization**; **Uninstaller** (remover ou resetar); desfragmentar
  (não confirmado); **Mini** na menu bar (memória, disco, rede, lixo, firewall); Lightning Booster (RamDisk);
  lista de ignorados.
- **Críticas:** caro, sem proteção em tempo real, remoção definitiva sem registro, análises antigas.
- **Fontes:** macbooster.net · macsecurity.net/view/221-macbooster-review ·
  (concorrente) nektony.com/reviews/macbooster-vs-maccleaner-pro.

## Lacunas do FileDiet (o que vários concorrentes têm)

Ordenado por quantos dos 10 têm. Sem prioridade decidida.

| Funcionalidade | Quantos têm |
|---|---|
| Duplicados exatos | 8 |
| Fotos semelhantes | 5 (+1 parcial) |
| Ícone/painel na barra de menus | 6 |
| Monitor de CPU/RAM/disco/bateria | 7 |
| Alertas (pouco espaço, lixeira cheia) | 4 |
| Downloads antigos | 5 |
| Trituradora | 3 (+1 parcial) |
| Atualizador de apps de terceiros | 3 (+1 parcial) |
| Anexos do Mail | 3 |
| Antimalware | 3 |
| Apps pesados / encerrar processos | 2 (+2 parciais) |
| Varredura agendada | 2 (+2 parciais) |
| Permissões de apps | 2 |
| Arquivos de idioma, binários universais, espaço purgável | 2 cada |

Onde o FileDiet já se destaca: grátis e aberto; foco em "Dados do Sistema"; tudo para a Lixeira com
confirmação; limpeza de dev (Xcode, caches de ferramentas), swap, snapshots, backups de iOS; privacidade em
8 navegadores; manutenção de Launch Services e fontes.
