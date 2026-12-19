# Histórico do plano (até a v0.11.2, 2026-12-19)

> Era o `PLANO.md`. O que vem agora fica em [`roadmap.md`](roadmap.md).
> **Histórico, não manual.** Cada seção descreve o app na data dela; o comportamento atual está no código.
> Antes de explicar ao dono como algo funciona, conferir no código (`grep` em `Sources/`). Ao mudar um
> comportamento, atualizar também a seção que o descreve (ex.: "Atualizações automáticas").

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
- [x] v0.3 (2026-12-10): Itens de início, Manutenção, Privacidade, limpeza de pastas do sistema com
      senha de administrador, atualizações automáticas pelo GitHub, assinatura com certificado próprio
      ("FileDiet Signing"), `install.sh` e `release.sh`.
- [x] Relatório comparando com a medição anterior e alerta quando o total crescer demais (v0.5).
- [x] Prévia de cada limpeza (lista de arquivos) antes de confirmar (v0.5).
- [x] v0.3.1 (2026-12-11): atualização automática também para cópias ad-hoc; `release.sh` assina ad-hoc.
- [x] v0.3.2 (2026-12-11): menus em português, janela única, menus Módulos e Ações com atalhos, Ajustes (⌘,), Sobre e Ajuda.
- [x] v0.5.1 (2026-12-11): corrige o fechamento logo ao abrir (laço App ↔ MenuBarExtra causado pelas medições do monitor; preferência da barra em `MenuBarSetting`). Testado abrindo pelo `open`: 0% CPU, ~116 MB, todos os módulos abrem.
- [x] v0.5.2 (2026-12-11): desempenho e ajustes. Modelos dos módulos fora da observação do App (`AppModels`), disco do rodapé e menus com views próprias; Grandes e antigos com lista em cache e achados em lote (0,25 s). Duplicados: clones APFS (getattrlist `ATTR_CMNEXT_CLONEID`) não contam como espaço liberável e ganham selo "Clone"; reconfere tamanho/data antes de apagar; leituras que falham são contadas. Telas que se ajustam à largura (Mapa do disco, Manutenção, Duplicados, Grandes e antigos, Escaneamento rápido). Testado: render da tela com clone real (`cp -c`) e abertura pelo `open` (0% CPU, ~115 MB).
- [x] v0.5.3 (2026-12-11): Mapa do disco voltava a empilhar a lista embaixo do gráfico mesmo com espaço (ViewThatFits media o tamanho ideal) e cortava o texto do centro: agora decide pela largura medida (GeometryReader, ≥ 640 lado a lado). Manutenção: grade do resumo ocupava só metade da largura (faltava `maxWidth: .infinity`). README com capturas novas de todos os módulos, geradas fora da tela com dados de demonstração.
- [ ] Testar a verificação automática: ao abrir, a cada 15 min ou ao voltar ao app, a faixa da versão nova aparece sozinha no topo. "Atualizar agora" pelo menu já ok (dono, 19/12). Exportar relatório em Markdown pelo menu.

## Concorrentes e próximos recursos

Levantamento completo (10 concorrentes, matriz de recursos, fichas e fontes) em
[`docs/CONCORRENTES.md`](docs/CONCORRENTES.md) (2026-12-11). Critério para entrar: vários concorrentes têm,
combina com o FileDiet (grátis, seguro, tudo para a Lixeira com confirmação, foco em espaço) e dá para
fazer bem só com as APIs do macOS.

- [x] **v0.4 — Mais espaço (2026-12-11):** módulo Duplicados (arquivos idênticos por SHA-256 e fotos
      semelhantes pelo Vision, 3 níveis, nunca apaga todas as cópias); novos alvos na Limpeza: instaladores
      esquecidos, downloads com 90+ dias, anexos do Mail, dependências de projetos parados há 7+ dias.
      Fora do que foi planejado: o link "Ver em Duplicados" em Grandes e antigos (a marca de duplicado
      por nome+tamanho continua lá).
- [x] **v0.5 — Vigiar o Mac, Apps, Segurança (2026-12-11):** ícone na barra de menus (espaço livre, RAM, CPU,
      atalho do Escaneamento rápido) e avisos que só notificam (pouco espaço, Lixeira grande, memória sob
      pressão); Ajustes com barra de menus, avisos e "abrir ao iniciar"; histórico de medições com "o que
      cresceu desde a última vez"; apps pesados na Manutenção; módulo Atualizações de apps (Sparkle,
      Homebrew, App Store; só informa); Desinstalador com extensões e plugins, resetar app e histórico de
      remoções com "colocar de volta"; módulo Segurança (FileVault, firewall, Gatekeeper, SIP, XProtect e
      permissões de apps, só leitura); Manutenção: reindexar o Mail, cache do Quick Look, reiniciar Dock e
      Finder, Launchpad, espaço purgável; prévia dos arquivos antes de limpar.
      Não verificado em tela real (sem computer use): menu bar ao vivo, notificações, "abrir ao iniciar",
      banco TCC real (precisa de Acesso Total ao Disco), links dos Ajustes do Sistema.
- [ ] Testar à mão: ícone da barra de menus, Ajustes, "Atualizar agora" 0.4.0 → 0.5.0, botões "Abrir ajuste".
- [x] "Ver em Duplicados" em Grandes e antigos: selo "Cópia repetida" clicável e item no menu de contexto; abre Duplicados na mesma pasta com o filtro de tamanho mais próximo. Dono: conferir o clique. exportar relatório em Markdown pelo menu; prévia também no Escaneamento rápido.

**Fica de fora:** antivírus e tempo real, VPN e bloqueio de anúncios, remover idiomas e binários universais
(mexe em apps assinados), trituradora (sem garantia em SSD/APFS), recursos de disco do DiskGeeker (NTFS,
clonagem, criptografia), limpeza de nuvem e Gmail (exige login nas contas), explicação por IA (depende de
serviço externo).

## Atualizações automáticas

**[Superado em 2026-12-18 pela v0.9.1: assinatura com o certificado "FileDiet Signing 2"; ad-hoc é recusado.]**
**Cópias ad-hoc (2026-12-11, no código, ainda sem release).** O certificado "FileDiet Signing" não está
mais no Chaveiro deste Mac, então a cópia instalada e os novos builds são ad-hoc. O atualizador agora aceita
cópias ad-hoc: não compara certificado (não há), mas mantém SHA-256, `codesign --verify`, identificador,
versão exata e a regra de nunca rebaixar; o instalador confere a cópia nova pelo próprio hash. Cópias com
certificado seguem com a comparação completa. Vale da próxima versão em diante: quem está na v0.3.0
atualiza uma vez à mão. Falta: `release.sh` exige o certificado (decidir: assinar ad-hoc ou criar outro).

- **Verificação:** (atual, decisão do dono: versão nova aparece logo que sai no GitHub) sempre ao abrir o app, a cada
  15 min com ele aberto e ao voltar para ele se passaram 5 min (só com "Verificar atualizações automaticamente" ligado); ou pelo menu **FileDiet › Verificar atualizações…**. Consulta
  `releases/latest` do GitHub, ignora rascunhos e pré-lançamentos e compara a tag `vX.Y.Z` com a
  versão do app, número a número.
- **Janela:** mostra a versão nova e as notas da release, com **Atualizar agora**, **Lembrar depois**
  e **Pular esta versão** (a versão pulada não é mais oferecida automaticamente).
- **Antes de instalar, tudo precisa passar:**
  1. se o app em execução tem certificado, o novo precisa ter o mesmo (cópias ad-hoc pulam esta etapa);
  2. a release traz `FileDiet-X.Y.Z.zip` e `FileDiet-X.Y.Z.zip.sha256` (sem o `.sha256`, só oferece a
     página da release), com endereço exatamente `github.com/mandriaza/FileDiet/releases/download/<tag>/<nome>`;
  3. o SHA-256 do pacote baixado confere com o publicado;
  4. o pacote, extraído com `ditto` numa pasta temporária própria, contém exatamente `FileDiet.app`;
  5. `codesign --verify --deep --strict` passa, o identificador é `br.local.filediet` e a versão é a anunciada;
  6. o requisito designado do app novo é idêntico ao do app em execução (mesmo certificado);
  7. a versão é maior que a do app em execução e que a de um FileDiet já presente no destino (nunca rebaixa).
- **Instalação:** um script de shell desanexado (o texto vai no próprio comando, não num arquivo) espera o
  app fechar (até 20 s), copia a versão nova para uma pasta oculta ao lado do destino, confere de novo a
  assinatura (`-R` com o requisito) e a versão exata, troca por renomeação na mesma pasta (antiga vira
  reserva, nova entra) e confere o destino. Se algo falhar, a nova sai do lugar e a antiga volta. No fim a
  antiga vai para a Lixeira; sobras (cópia recusada ou incompleta) também vão para a Lixeira: nada é
  apagado com `rm` na pasta de aplicativos. Depois reabre o app. Pasta sem permissão de escrita: o mesmo
  script roda pelo `AdminRunner` (como root; nesse caso só escreve no registro se ele já existir e não for
  um link, e reabre o app como o usuário com `launchctl asuser`). App aberto de fora de `/Applications`
  (ex.: `build/`): avisa e instala em `/Applications`.
- **Publicar:** `./release.sh X.Y.Z notas.md` confere a árvore git limpa, o commit já enviado, a tag livre e
  maior que a última, e a versão no `Info.plist`; compila, exige a assinatura "FileDiet Signing 2" com o
  certificado fixado no script (SHA-1 `9EACE330…`), gera o `.zip` e o `.sha256`, confere o pacote, cria a
  release com `gh` apontando para o commit e confere que os dois arquivos foram enviados.
  `RELEASE_DRY_RUN=1` faz tudo menos publicar.

## v0.6 — Detecção mais inteligente (pedido do dono, 2026-12-18)

Uso real em 2026-12-18: o Escaneamento rápido achou 5 GB, mas o espaço estava no CapCut
(`~/Movies/CapCut`): 23 GB de cache `User Data/Cache/SmartCrop` e 19 GB em 34 exportações repetidas
("Butterfly Lucki(N).mov"). Só o Mapa do disco mostrou. O app precisa achar isso sozinho.

- [x] **Passo 1 — Caches fora de `~/Library/Caches` (2026-12-18):** catálogo de apps conhecidos (CapCut, Final Cut
      Render Files, Premiere Media Cache, DaVinci CacheClip, caches de Electron/Chromium em Application
      Support) e detector genérico de pastas `Cache`/`Caches`/`GPUCache`/`Code Cache`/`ShaderCache` de
      100 MB+ na pasta pessoal (profundidade limitada, sem contar o que outro alvo já conta). Conhecido =
      seguro; genérico = revisar. Recusa limpar com o app dono do cache aberto.
      Feito: alvos "Caches de apps de vídeo" (CapCut, Premiere; seguro) e "Outros caches grandes"
      (busca pelo nome em Application Support, Filmes, Música, Imagens, Documentos; cuidado; sem Containers
      para não pedir permissão de dados de outros apps). Item de app aberto fica bloqueado
      (`RunningApps.owner`). Final Cut e DaVinci ficaram para depois (caches dentro de bibliotecas).
      Modo sem janela `FileDiet --scan <alvo|all>`. Testado: --scan real (CapCut 1,8 GB, Chrome bloqueado
      por estar aberto) e casos do dono do cache (CapCut, Code ≠ Xcode, Chrome).
- [x] **Passo 2 — Exportações repetidas (2026-12-18):** em Duplicados, grupo "Versões repetidas": mesma pasta, mesmo
      nome-base com sufixo `(N)`/número, vídeo/áudio/imagem de 100 MB+; sugere manter a mais nova.
      Feito: aba "Versões repetidas" em Duplicados. Marcas de cópia reconhecidas: "(N)", " (N)", "copy",
      "cópia" (com número); números soltos não ("Aula 1" ≠ "Aula 2"). Nada vem marcado; fica a mais recente.
      Testado: `Tools/scan.sh versions <pasta> <MB>` com pasta de exemplo (grupos certos) e na pasta pessoal
      (achou um PDF repetido de 167 MB). Tela não conferida ao vivo.
- [x] **Passo 3 — "Onde está o espaço" no Escaneamento rápido (2026-12-18):** cartão com as 5 maiores
      pastas da pasta pessoal (de 1 GB+), descendo até a subpasta que tem 60%+ do tamanho da de cima
      (`SpaceHotspots`); clique abre o Mapa do disco já nela. Medido em segundo plano depois das categorias.
      Testado: `Tools/scan.sh hotspots` na pasta pessoal em 7,6 s (CapCut › Projects 16 GB, VM do Claude
      8,3 GB, Downloads, Documents › Claude). Tela e clique não conferidos ao vivo.
- [x] **Passo 4 — Acesso Total ao Disco guiado (2026-12-18):** `FullDiskAccess` (lê o TCC.db: confere
      e põe o app na lista) e `FullDiskAccessGuide` (guia sobre a janela, abre os Ajustes, confere a cada 2 s
      por até 10 min e mede de novo Limpeza e Privacidade quando o acesso chega). Limpeza, Escaneamento
      rápido, Privacidade e Segurança usam o mesmo guia. `Tools/selftest.sh` roda qualquer modo sem janela
      fora do .app. Testado: render do guia. Não conferido ao vivo: o app aparecer na lista sozinho e a
      detecção depois de ligar (o dono confere; se os Ajustes pedirem "Sair e Reabrir", a detecção é na reabertura).
- [x] **Passo 5 — Textos quebrando (2026-12-18):** `--render` aceita `FILEDIET_RENDER_SIZE=LxA` e
      `FILEDIET_RENDER_WAIT`; telas novas no modo de teste (Escaneamento, Limpeza, Grandes, Mapa, Itens de
      início, Privacidade, Versões); `Tools/telas.sh <saída> [LxA]` gera tudo e monta folhas. Na janela mínima:
      corrigidos o rótulo cortado "Snapshots do Time Machine", o aviso do navegador aberto na Privacidade
      (cortava) e os avisos de Acesso Total ao Disco (diziam "reabra o app"). O dono aponta se ainda vir
      algum texto quebrando: mandar print ou dizer a tela e o tamanho.
- Teste de cada passo sem tela: pasta de exemplo no scratchpad e o modo `--scan` (novo, sem janela).
- [x] **Publicada a v0.6.0 (2026-12-18).** [x] Teste do atualizador pelo próprio app (0.5.3 → 0.6.0), feito pelo dono em 2026-12-18: funcionou, uma cópia só no Launchpad.

## v0.7 — Interface mais mágica (pedido do dono, 2026-12-18)

- [x] **Primeiro passo — fácil de achar (pedido do dono, 2026-12-18):** Ajustes e atualização não podem
      ficar só no menu da barra de cima. Feito: faixa "Nova versão disponível · Atualizar" no topo da janela
      (`UpdateBanner`; "Atualizar" abre a janela da atualização, o × fecha até a próxima versão encontrada;
      pular a versão também some com ela) e "Ajustes" no pé da barra lateral (`SettingsLink`, ponto verde se
      houver versão nova). Testado: compila e a tela `update-banner` renderiza certa a 700×450.
      **Roteiro para o dono (quando sair a próxima versão):** abrir o app antigo → a faixa aparece no topo →
      "Atualizar" abre a janela da atualização; "Lembrar depois" fecha a janela e a faixa continua; o × some
      com ela. Clicar em "Ajustes" no pé da barra lateral abre os Ajustes.

O dono quer a interface "mais mágica, com efeitos maravilhosos", no nível do CleanMyMac (referência de
qualidade, sem copiar a identidade dele). Ideias a detalhar antes de codar: animação contínua no
escaneamento (partículas, anel que respira), transições entre módulos, contagem animada dos números,
celebração ao terminar a limpeza, fundos com gradiente que muda por módulo, ícones com brilho e
profundidade, sons discretos opcionais. Conferir desempenho (CPU parada perto de 0%) com efeitos ligados.

Passos (um por vez; cada um termina compilando, com a tela renderizada no modo de teste e CPU medida):
- [x] **Passo 2 — Fundo vivo por módulo (2026-12-18):** `ModuleBackground` (cor por módulo em `Module.tint`,
      dois brilhos radiais, troca suave de 0,6 s ao mudar de módulo; desenho estático, sem custo parado).
      Grandes e antigos, Duplicados e Atualizações de apps deixaram de pintar fundo próprio.
      `FILEDIET_RENDER_MODULE=<módulo>` mostra o fundo no modo de teste. Testado: render de Escaneamento e
      Duplicados. Não conferido ao vivo: a troca animada ao clicar na barra lateral.
- [x] **Passo 3 — Escaneamento que respira (2026-12-18):** halo radial que pulsa, brilho largo sob o anel de
      progresso e 26 partículas (`ScanParticles`, um Canvas calculado só do tempo) atrás do anel, sem mudar o
      layout. Só anima enquanto escaneia; com "Reduzir movimento" fica parado. Testado: render no meio do
      escaneamento. Não medido: CPU durante o escaneamento com a janela aberta (o dono confere no Monitor
      de Atividade se notar o app pesado).
- [x] **Passo 4 — Números que contam (2026-12-18):** `CountingBytes` conta até o valor em 1,1 s, com a
      unidade fixa na do valor final; usado em Lixo encontrado, Maior categoria e Espaço livre do
      Escaneamento rápido. Respeita "Reduzir movimento". Testado: os valores finais batem com o resumo.
      Não conferido ao vivo: a contagem em si (o render sem janela só pega o fim).
- [x] **Passo 5 — Celebração ao limpar (2026-12-18):** ao terminar uma limpeza com algo liberado,
      `CleanupCelebrationOverlay` (por cima do conteúdo, sem bloquear cliques) mostra 90 pedaços de confete
      em leque (Canvas, 3 s) e um selo com o total contando; some sozinho em ≈3 s. Com "Reduzir movimento",
      só o selo. Tela de teste `celebration`. Testado: render com o confete no ar.
      **Roteiro para o dono:** limpar algo pequeno no Escaneamento rápido ou na Limpeza → confete e selo
      "X liberados" aparecem e somem sozinhos; dá para clicar na janela durante a celebração.
- [x] **Passo 6 — Ícones com profundidade (2026-12-18):** `ModuleIcon` (quadrado na cor do módulo, luz no
      topo, sombra, borda clara, símbolo cheio de `Module.iconSymbol`) na barra lateral (22 pt) e no
      `ModuleHeader` (44 pt). Tela de teste `sidebar-icons`. Testado: render da barra e de um cabeçalho.
- [x] **Passo 7 — Sons discretos (2026-12-18):** `EffectSounds` (Tink ao terminar o escaneamento, Glass ao
      terminar a limpeza, volume 0,35); depois de limpar toca só o da limpeza. Ajustes › Efeitos, desligado
      por padrão. Testado: render dos Ajustes. **Roteiro para o dono:** ligar em Ajustes › Efeitos, escanear
      (som curto) e limpar algo (outro som, sem o do escaneamento logo depois).
- [x] **Capturas por código (pedido do dono, 2026-12-18: "método padrão"):** `Tools/capturas.sh` cria uma pasta
      de demonstração em /Users/Shared (clones APFS e cópias, apagada no fim) e roda o modo `--capture`
      (`CaptureMode`): janela real atrás das outras, sem mexer em mouse e teclado, pastas fictícias no lugar
      das pessoais, `screencapture -l` de cada módulo direto em docs/screenshots. Refazer a cada release que
      muda tela. Falta: a janela da barra de menus (segue a captura da 0.5.3).
- [x] **Publicada a v0.7.0 (2026-12-18).**
- Todo efeito respeita "Reduzir movimento" (Acessibilidade) e não roda com a janela escondida.

## v0.7.1 — Permissões: Acesso Total ao Disco primeiro (decisão do dono, 2026-12-18)

Referência: HIG › Privacy (pedir quando o recurso é usado, tela explicativa antes do pedido do sistema).
O dono achou que o app pede permissões demais, separadas. Escolheu "Acesso primeiro": um pedido só, no começo.
Limite do macOS: a lista de itens de sessão fica em /private/var/db/com.apple.backgroundtaskmanagement (só
administrador lê), então a Automação (System Events) continua necessária para ela; passa a ser pedida só
quando a pessoa toca no botão que explica o pedido.

- [x] **Passo 1 — Sem pedidos soltos (2026-12-18):** `ProtectedPaths` (lista das pastas protegidas do macOS) e
      `ProtectedPaths.list`/`isBlocked` (com `GrantCache`, 5 s): sem Acesso Total ao Disco, medição de tamanho,
      Limpeza, Onde está o espaço, caches escondidos, Privacidade, Desinstalador, extensões, Grandes e antigos,
      Duplicados e Mapa do disco pulam essas pastas e marcam "parcial" (o aviso com o guia já existia). Pasta
      protegida escolhida pela própria pessoa como raiz continua sendo lida (pedido no momento do uso).
      Testado: `Tools/scan.sh all` sem o acesso: Downloads, Documentos e Containers ficam de fora, sem erro.
      **Roteiro para o dono:** com o acesso desligado, abrir o app e escanear: nenhum pedido "quer acessar a
      Mesa/Documentos/Downloads/dados de outros apps" deve aparecer.
- [x] **Passo 2 — Boas-vindas (2026-12-18):** `WelcomeSheet`/`WelcomeState` na primeira abertura sem o acesso
      (também para quem atualiza): explica o Acesso Total ao Disco, "Liberar acesso" abre o guia de sempre,
      "Agora não" dispensa para sempre. Tela de teste `welcome`. Testado: render.
      **Roteiro para o dono:** sem o acesso, apagar a chave (`defaults delete br.local.filediet welcome.done`,
      se existir) e abrir o app: a folha aparece antes de qualquer pedido; "Liberar acesso" abre o guia.
- [x] **Passo 3 — Automação só no botão (2026-12-18):** `StartupLoginResult.notAsked`; Itens de início não roda o
      System Events até a pessoa tocar em "Ver lista" (com a explicação); depois lê sempre
      (`startup.loginAllowed`). Testado: render da tela.
- [x] **Passo 4 — Notificações (2026-12-18):** conferido no código: `Notifier.post` só pede no primeiro aviso
      de verdade (e só com avisos ligados); nada é pedido ao abrir o app. Sem mudança.
- [x] **Publicada a v0.7.1 (2026-12-18).**

## v0.8 — HIG e Liquid Glass

- [x] **Atalhos para Ajustes (2026-12-18, achado do dono):** "Liberar acesso" abria Privacidade e Segurança e não
      a lista de Acesso Total ao Disco: o identificador antigo `com.apple.preference.security` para na página
      principal no macOS atual. Agora `com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles` (o mesmo
      nos atalhos de Automação e do módulo Segurança). Âncora conferida no TCCServiceList.plist do sistema.

- [x] **Atualizador (2026-12-18, achado do dono: a faixa não apareceu):** a verificação automática era 1 vez a
      cada 24 h, então a 0.7.1 publicada logo depois da 0.7.0 só apareceria no dia seguinte. Agora verifica
      sempre ao abrir e depois a cada 4 h (superado: hoje 15 min, ver abaixo); a automática só mostra a faixa (a janela abre só na verificação
      manual ou no "Atualizar"). Vale a partir da próxima versão instalada.

- [x] **Passo 1 — Revisão HIG (2026-12-18):** lidas Sidebars, Motion, Materials, Dark Mode e Onboarding
      (`~/Claude/Apple HIG/paginas/`). Já seguem: movimento opcional (Reduzir movimento), contagem e confete só
      em momentos raros, celebração que não bloqueia, permissão explicada nas boas-vindas, símbolos SF. Desvios:
  - [x] **1a — Aparência do sistema (feito 2026-12-18):** `Theme.background`/`panel` adaptáveis (NSColor dinâmico),
        sem `preferredColorScheme(.dark)` na janela nem na do atualizador; `FILEDIET_RENDER_APPEARANCE=light` nos
        testes e nas capturas (padrão escuro). Testado: render claro de Escaneamento, Duplicados e Itens de início.
        **Roteiro para o dono:** trocar Ajustes do Sistema › Aparência para Clara e olhar os módulos.
        Antes: o app força o escuro (`preferredColorScheme(.dark)`) e as cores do tema
        são fixas. Dark Mode: "evite aparência própria do app; fique bom nos dois modos". Tema com cores que
        se adaptam (claro/escuro), sem forçar; conferir as telas nos dois modos (render com aparência clara).
  - [ ] **1b — Fundo opaco atrás do conteúdo:** Materials: "prefira translucidez a cores opacas em janelas" e
        Sidebars: "estenda o conteúdo rico por baixo da barra lateral". Entra no passo do Liquid Glass.
  - [ ] **1c — Ícones coloridos da barra lateral:** Sidebars: "cores com propósito claro". Mantidos: a cor
        identifica o módulo e é a mesma do fundo dele (propósito de orientação). Reavaliar se o dono achar demais.
  - Ajustes no pé da barra lateral: Sidebars pede não pôr ação crítica lá; Ajustes não é crítica (também no ⌘,).
- [x] **Passo 2 — Liquid Glass (feito 2026-12-18; botões verdes conferidos na janela real ativa):** feito no código (`Sources/Core/Glass.swift`):
      `floatingGlass` na faixa de atualização e no selo da celebração, `extendsUnderSidebar`
      (`backgroundExtensionEffect`) no fundo do módulo, `primaryActionStyle` (vidro tingido de verde,
      `GlassPrimaryButtonStyle`) nos 20 botões principais; macOS 14–25 mantém o visual antigo
      (`LegacyPrimaryButtonStyle`). Captura: boas-vindas escondidas no `--capture`. **Capturas:** nas capturas
      (janela atrás das outras = inativa) o macOS tira a cor do vidro e os botões saem cinza; confirmar na
      janela ativa (o dono olha, ou captura com a janela ativa por alguns segundos, se ele permitir).
      Pedido original: a interface deve aproveitar ao máximo o
      Liquid Glass (macOS 26+, SDK 27.3 aqui; HIG › Materials). Com `if #available(macOS 26, *)`: barra
      lateral e barras padrão do sistema com vidro (tirar fundos opacos que o escondem), `glassEffect` e
      `GlassEffectContainer` só na camada de controles e navegação (Materials: "não use Liquid Glass na camada
      de conteúdo" — os cartões ficam sem vidro) e em botões flutuantes, `.buttonStyle(.glass/.glassProminent)`, faixa de
      atualização e celebração em vidro; seguir a aparência do sistema (claro/escuro). macOS 14–25 fica como hoje.


## v0.9 — Interface de primeira (pedido do dono, 2026-12-18)
O dono quer a interface **linda, "stunning"**, no mínimo no nível do CleanMyMac, que é a régua de qualidade. Não é para copiar
arte, nomes ou telas dele. Hoje falta direção visual: as telas foram feitas só com a HIG como base, sem referência de
acabamento.

**Referências (onde buscar):**
- Apple HIG local: `~/Claude/Apple HIG/paginas/` (Materials, Color, Typography, Layout, Motion, Icons).
- Apps da própria Apple no macOS 26: Ajustes do Sistema › Armazenamento, Fotos, Música, Saúde/Fitness para cartões,
  números grandes e animações.
- CleanMyMac, como régua: telas cheias de um assunto só, ilustração grande por módulo, poucos números enormes, um botão
  central, resultado em tela própria. Serve de comparação de nível, não de modelo.

- Widgets da Apple: Bateria e Tela (anéis e barras), Tempo (fundo vivo e número enorme), Atividade (anéis com
  gradiente). São o modelo para o disco, o lixo encontrado e o resultado da limpeza.
- Central de Controle do macOS 26: blocos de vidro e controles grandes, modelo para os Ajustes e as ações rápidas.
- Sessões da WWDC25 "Meet Liquid Glass" e "Get to know the new design system", e o exemplo da Apple "Landmarks" (Liquid
  Glass na barra lateral, fundo que continua por baixo dela).
- Apple Design Resources (kit de interface do macOS 26).
- Mac apps caprichados: Raycast, Things, Screen Studio, iStat Menus, Flighty. Para cada um, ver o que faz bonito:
  tipografia, profundidade, movimento.

**Passos:**
- [x] Atualizador: verifica ao abrir, ao voltar para o app (5 min) e a cada 15 min. Antes eram 4 h, e a faixa não
      aparecia logo depois da release.
- [x] Ajustes como item da barra lateral, acima do disco, abrindo dentro da janela. A janela separada ficava escondida
      atrás e parecia que nada acontecia.
- [x] 0 — Barra lateral nova (feito, v0.9.0): ícones maiores, seções (Limpeza, Espaço, Proteção), vidro do macOS 26, item selecionado
      com a cor do módulo e o disco como widget com anel no pé.
- [ ] 1 — Sistema visual: escala de tipos, espaçamentos, raios, cores por módulo e materiais (vidro só em
      controles). Um arquivo `Sources/Core/Design.swift` como fonte única.
- [x] 2 — Tela de resultado da limpeza (feito, v0.9.0; não vista na janela real, só render): tela própria em vez do selo com confete (que o dono achou bugado).
      Anel animado, valor liberado contando, disco antes e depois, botão "Pronto".
- [x] 3 — Escaneamento rápido refeito na v0.9.0 (herói com ícones que saem de trás do botão, phaseAnimator em vez de
      TimelineView, que travava; CPU parada resolvida na 0.10.1). Falta: tela inicial de cada módulo no padrão "uma ideia por tela": ilustração grande, frase curta, um botão.
- [x] 4 — Listas e resultados: menos texto miúdo, grupos claros, números grandes. (feito na v0.10)
- [ ] 5 — Revisão visual na janela real ativa (computer-use com permissão do dono), módulo a módulo, comparando
      com a régua.


## v0.9.1: Acesso Total ao Disco que dura (achado em 2026-12-18)
**Causa:** desde 11/12 os builds são assinados ad-hoc, porque o certificado "FileDiet Signing" sumiu do Chaveiro. O macOS
amarra o Acesso Total ao Disco à assinatura. Assinado ad-hoc, cada versão é outro app para o sistema: o FileDiet
aparece ligado na lista, mas a liberação não vale para a cópia nova.

- [x] 1. (feito: chaveiro próprio em ~/.config/filediet-signing, SHA-1 9EACE330…) Criar um certificado novo de assinatura de código no Chaveiro (autoassinado, "FileDiet Signing 2"). Precisa do
      ok do dono: mexe no Chaveiro e pode pedir a senha dele.
- [x] 2. (feito; release.sh agora recusa ad-hoc) `build.sh`, `install.sh` e `release.sh` assinam sempre com ele. O requisito designado passa a ser identificador
      mais certificado, e as próximas versões mantêm o acesso.
- [x] 3. (já funcionava: cópia ad-hoc aceita qualquer assinatura válida) Atualizador: aceitar a troca de ad-hoc para certificado uma vez, e depois exigir o mesmo certificado.
- [x] 4. (feito no guia: passo 3) O app detecta "ligado na lista, mas sem acesso" e explica: desligar e ligar de novo o FileDiet na lista.
- [ ] 5. Dono: depois da 0.9.1, liberar o acesso uma última vez. Conferir que a 0.9.2 chega e o acesso continua.


## v0.10 — Visual de primeira em tudo (publicada 2026-12-18)
- [x] Limpeza do sistema e Desinstalador: herói, cartões estilo widget, linhas com ícone colorido.
- [x] Grandes e antigos e Duplicados: mesmo padrão; números grandes e grupos claros.
- [x] Mapa do disco (gráfico com cores vivas e animação de entrada) e Itens de início.
- [x] Manutenção, Privacidade, Segurança e Atualizações de apps.
- [x] Cabeçalho dos módulos maior; Ajustes em blocos estilo Central de Controle; janela da barra de menus estilo widget;
      fundo com mais profundidade.
- [x] Conferência minha na janela real ativa, tela a tela, nos modos claro e escuro, corrigindo o que destoar.
- [x] Release com as duas coisas juntas (visual e assinatura fixa). Depois, o dono reinstala uma vez e libera o
      Acesso Total ao Disco pela última vez.

- Estado em 2026-12-18 16:45:
  - Feito: correções de Ajustes (interruptores à direita), Manutenção (grade de 5 e rótulos curtos), Privacidade ("Nada marcado") e Duplicados e Grandes (herói compacto com `ViewThatFits`).
  - Conferido na janela real: tamanho médio e tela cheia, nas 13 telas.
  - Falta:
    - Janela pequena: o arrasto falhou, então conferir pelo render em 780x520 (`Tools/selftest.sh --render`).
    - Modo claro.
    - Agente do Mapa do disco e dos Itens de início ainda rodando.
    - Release 0.10.0, já assinada com o certificado fixo.
    - O dono instala do zero (o app antigo está na Lixeira e o acesso foi zerado) e libera o Acesso Total ao Disco.

- 2026-12-18: v0.10.0 publicada (visual, assinatura fixa, permissões só quando precisa, guia do Acesso Total). Pendente: conferir o modo claro e a tela de comemoração na janela real; reduzir a CPU do Escaneamento rápido (~35%).

## v0.10.1 — CPU parada e CapCut (publicada 2026-12-18)
- [x] CPU das telas paradas: animações contínuas passaram para o Core Animation (`Sources/Core/LoopMotion.swift`).
      Medido com `Tools/selftest.sh --cpu <módulo> [s]` (otimizado): Escaneamento 44%→3%, Manutenção 43%→5%,
      Limpeza 27%→0,4%, Mapa 17%→3%; demais 2–4%.
- [x] CapCut deslogava ao limpar o cache: bancos de login/estado dentro de `User Data/Cache` ficam protegidos.
- [x] (dono, 19/12: ok) Dono: conferir que o botão Escanear responde ao clique e que o CapCut segue logado após limpar.

## v0.10.2 — Modo claro e comemoração (publicada 2026-12-19)
- [x] Modo claro conferido nas 11 telas (vazias e com resultado), pelas capturas do app com FILEDIET_RENDER_APPEARANCE=light.
      Corrigido: botão principal sem a tinta verde do vidro em janela inativa (base verde sólida). Prints do README refeitos.
- [x] Tela de comemoração: conferida em claro e escuro (FD_CELEBRATE no --cpu); partículas param no fim (CPU 3% aberta) e ficam visíveis no claro.

## v0.10.3 — Acesso Total sem reabrir (publicada 2026-12-19)
- [x] O app percebe o acesso liberado sem reabrir: vigia enquanto falta (3 s e ao voltar para o app), com ou sem guia.
- [x] Ao chegar: refaz Limpeza, Privacidade, Grandes e Duplicados (se tiveram pastas negadas) e Segurança.
- [x] Guia com botão "Reabrir o FileDiet" para quando o macOS só aplica o acesso depois de reabrir.
- [ ] Dono: tirar e devolver o acesso uma vez e conferir que as telas se atualizam sozinhas.

## v0.11.0 — recursos pendentes da v0.5 (publicada 2026-12-19)
- [x] Exportar relatório em Markdown: Arquivo › Exportar Relatório… (⇧⌘E); disco, Limpeza (só o limpável), Grandes e Duplicados. Teste: FD_REPORT=<arquivo> no Tools/capturas.sh.
- [x] "Ver em Duplicados" em Grandes e antigos: selo "Cópia repetida" clicável e item no menu de contexto; abre Duplicados na mesma pasta com o filtro de tamanho mais próximo. Dono: conferir o clique.
- [-] Prévia (Quick Look) no Escaneamento rápido: retirada pelo dono em 2026-12-19 (a tela só mostra pastas e categorias; a prévia já existe em Grandes, Duplicados e Limpeza).

## v0.11.1 — Firewall (publicada 2026-12-19)
- [x] "Abrir ajuste" do Firewall abria o lugar errado: agora Rede › Firewall. Conferência dos links: `Tools/links-ajustes.sh`.
- [x] Script de links também confere âncoras (inclusive `Privacy_*` montadas no código); cópia de `ferramentas/links-ajustes.sh` da skill `app-mac`, que também guarda o guia dos apps Mac e a tabela de âncoras.

## v0.11.2 — Acesso Total reconhecido de novo (publicada 2026-12-19)
- [x] Com o acesso ligado, o app ainda pedia: o teste lia `~/Library/Application Support/com.apple.TCC/TCC.db`, que não existe neste macOS. Agora testa vários locais protegidos (Mail, Safari, Messages, Cookies, TCC do sistema); um que abra basta.
- [x] Teste sem tela: `open -n -W FileDiet.app --args --access <arquivo>` grava o resultado (pelo `open`, para valer o acesso do app, não o do Terminal).
