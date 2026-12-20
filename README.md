<p align="center">
  <img src="docs/banner.png" width="100%" alt="FileDiet: libere espaço no seu Mac, sem mistério">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white" alt="macOS 14 ou mais novo">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/SwiftUI-nativo-0A84FF" alt="SwiftUI nativo">
  <a href="https://github.com/mandriaza/FileDiet/releases/latest"><img src="https://img.shields.io/github/v/release/mandriaza/FileDiet?label=vers%C3%A3o&color=34C77B" alt="Versão mais recente"></a>
</p>

<p align="center">
  <b>Descubra o que está enchendo o seu Mac e libere espaço com segurança.</b><br>
  Caches, restos de apps desinstalados, arquivos esquecidos, itens que abrem sozinhos e rastros de navegação, num app nativo, leve e em português.
</p>

---

## Recursos

O FileDiet reúne onze ferramentas numa só janela. Nada é apagado nem alterado sem você ver e confirmar.

<sub>Capturas da versão 0.10, tiradas da janela real no macOS 27 (modo escuro); a da barra de menus é da 0.5.3.</sub>

### Escaneamento rápido

- Um clique mede caches, logs, temporários e restos de desenvolvimento em poucos segundos.
- Resume o lixo encontrado, a maior categoria e o espaço livre no disco.
- **Onde está o espaço:** as maiores pastas da sua pasta pessoal, descendo até a subpasta culpada (ex.: Filmes › CapCut › Projects); um clique abre o Mapa do disco já nela.
- **Limpar agora** leva para a Lixeira só o que é marcado como *Seguro*.
- Atalhos para os outros módulos quando você quiser ir além.

<p align="center"><img src="docs/screenshots/escaneamento-rapido.png" width="900" alt="Escaneamento rápido"></p>

### Limpeza do sistema

- Categorias detalhadas: caches e logs de apps, Xcode (DerivedData, Archives, simuladores, suporte a aparelhos), caches de npm, Cargo, Gradle e Maven, backups e atualizações de iPhone/iPad, Lixeira.
- Também acha **instaladores esquecidos** (.dmg, .pkg, .xip, .iso em Downloads e na Mesa), **downloads com mais de 90 dias**, **anexos do Mail** e **dependências de projetos parados** (node_modules, target, .build, venv… só de projetos sem mudanças há 7+ dias e com o arquivo do projeto ao lado). Todos aparecem com o selo *Cuidado* e nunca entram no Escaneamento rápido.
- Cada item recebe um selo **Seguro**, **Cuidado** ou **Não mexer**; só os seguros vêm marcados.
- Abra uma categoria para escolher subpasta por subpasta, ou mostre qualquer uma no Finder.
- **Itens de sistema** (caches do sistema, logs do sistema e atualizações baixadas, em `/Library` e `/private/var/log`) aparecem com o selo **Administrador** e vêm sempre desmarcados. Se você marcar, o macOS pede a sua senha e eles são apagados de vez, sem passar pela Lixeira (são do sistema). Só o conteúdo de uma lista fechada de pastas pode ser apagado assim; caches do próprio macOS (`com.apple.*`) aparecem bloqueados.
- **Caches fora do lugar de costume:** o cache do CapCut e do Adobe Premiere e qualquer pasta de cache de 100 MB+ em Application Support, Filmes, Música, Imagens e Documentos. Se o app dono do cache estiver aberto, o item fica bloqueado até você fechá-lo.
- Mostra também o que fica fora do alcance (swap, dados de apps) e os snapshots locais do Time Machine, só para informar.

<p align="center"><img src="docs/screenshots/limpeza.png" width="900" alt="Limpeza do sistema"></p>

### Desinstalador

- Lista os apps de `/Applications` e `~/Applications` com tamanho e data do último uso.
- Busca por nome ou bundle id, ordena por nome, tamanho ou último uso e filtra os sem uso há 6+ meses.
- Encontra as sobras em `~/Library` (caches, preferências, containers, dados de apps…) e deixa você escolher o que sai.
- **Sobras órfãs**: restos de apps que você já apagou. Apps da Apple e o próprio FileDiet ficam protegidos.

<p align="center"><img src="docs/screenshots/desinstalador.png" width="900" alt="Desinstalador"></p>

### Grandes e antigos

- Procura arquivos acima de 50 MB, 100 MB, 500 MB ou 1 GB na pasta pessoal ou em qualquer pasta.
- Agrupa por tipo (vídeos, instaladores, compactados, áudio, documentos) e mostra o último acesso.
- Filtra os sem abrir há 6+ meses ou 1+ ano e destaca bons candidatos: instaladores esquecidos em Downloads e possíveis duplicados.
- Um toque em "Cópia repetida" (ou *Ver em Duplicados* no menu de contexto) confere o conteúdo em Duplicados, na mesma pasta.
- Pré-visualização com Quick Look antes de decidir.

<p align="center"><img src="docs/screenshots/grandes-e-antigos.png" width="900" alt="Grandes e antigos"></p>

### Duplicados

- **Arquivos idênticos:** compara o conteúdo (tamanho, primeiros 64 KB e SHA-256 completo), então acha cópias com nomes diferentes. Mostra os grupos pelo espaço que dá para liberar e já deixa marcado tudo menos a cópia mais antiga.
- **Versões repetidas:** o mesmo arquivo salvo ou exportado várias vezes na mesma pasta ("Video(1).mov", "Video(2).mov", "Video copy.mov"). Nada vem marcado; a versão mais recente é sugerida para ficar.
- **Fotos semelhantes:** usa o reconhecimento de imagem do macOS para achar cópias, versões redimensionadas e fotos em sequência, em três níveis de semelhança. Nada vem marcado; a foto de maior resolução é sugerida para ficar.
- **Clones APFS:** cópias feitas pelo Finder em discos APFS dividem o mesmo espaço com o original. O FileDiet reconhece esses clones, marca com o selo *Clone* e não conta como espaço liberável o que não seria liberado de verdade.
- Nunca deixa apagar todas as cópias de um grupo, ignora links físicos (apagar um não liberaria espaço) e não lê arquivos que só existem na nuvem. A biblioteca do app Fotos fica de fora.
- Antes de mover, confere de novo se cada arquivo continua igual ao da busca; o que mudou sai da seleção. Tudo vai para a Lixeira, depois de uma confirmação.

<p align="center"><img src="docs/screenshots/duplicados.png" width="900" alt="Duplicados"></p>

### Atualizações de apps

- Mostra quais apps instalados têm versão nova, consultando o feed Sparkle do próprio app, o Homebrew (`brew outdated`) e a Mac App Store.
- O FileDiet só informa: copia o comando `brew upgrade --cask …` ou abre a página do app. Nada é instalado sozinho.

<p align="center"><img src="docs/screenshots/atualizacoes-de-apps.png" width="900" alt="Atualizações de apps"></p>

### Segurança

- Painel só de leitura: FileVault, firewall, Gatekeeper, SIP, versão do macOS e do XProtect, login automático, SSH e compartilhamento de tela, cada um com a explicação e o atalho para o ajuste certo.
- Permissões de apps (câmera, microfone, tela, acessibilidade, disco, fotos…), quando o FileDiet tem Acesso Total ao Disco; e programas em segundo plano cujo app já não existe.

<p align="center"><img src="docs/screenshots/seguranca.png" width="900" alt="Segurança"></p>

### Barra de menus e avisos

- Ícone opcional com espaço livre, memória e processador, e atalho para o Escaneamento rápido.
- **Arquivo › Exportar Relatório…** (⇧⌘E) salva em Markdown o que foi medido: disco, o que pode ser limpo, arquivos grandes e duplicados.
- Avisos que só notificam (pouco espaço, Lixeira grande, Downloads grande, memória sob pressão, crescimento desde a última medição); nada é limpo sozinho. Tudo configurável em Ajustes (⌘,), inclusive abrir ao iniciar a sessão.

<p align="center"><img src="docs/screenshots/barra-de-menus.png" width="340" alt="Janela da barra de menus"></p>

### Mapa do disco

- Gráfico radial das pastas por tamanho, da pasta pessoal, do disco inteiro ou de uma pasta escolhida.
- Clique para entrar nas pastas e volte pela trilha no topo.
- Lista ao lado com tamanho e porcentagem de cada item; marque o que quiser mandar para a Lixeira.

<p align="center"><img src="docs/screenshots/mapa-do-disco.png" width="900" alt="Mapa do disco"></p>

### Itens de início

- Reúne o que abre sozinho com o Mac: itens de início de sessão, agentes do usuário (`~/Library/LaunchAgents`) e agentes e serviços de outros fabricantes em `/Library` (componentes da Apple ficam de fora).
- Mostra se cada item está rodando, se abre ao iniciar, se fica sempre ativo ou roda de tempos em tempos, e aponta itens **quebrados** (o app que eles abriam já foi apagado).
- **Desativar** para o agente e impede que ele volte a abrir; **Remover** tira o item de sessão da lista ou manda o arquivo de configuração do agente para a Lixeira. Remover itens de `/Library` e desativar serviços do sistema pedem a senha de administrador.
- Itens registrados direto no macOS pelos apps mais novos são ligados e desligados em Ajustes do Sistema; o app avisa e abre o painel certo.

<p align="center"><img src="docs/screenshots/itens-de-inicio.png" width="900" alt="Itens de início"></p>

### Manutenção

- Rotinas do macOS para quando algo não vai bem: liberar memória inativa, limpar o cache de DNS, reindexar o Spotlight, reconstruir a base do Launch Services, limpar o cache de fontes, desbastar snapshots locais do Time Machine e verificar o disco (só leitura).
- Cada tarefa explica quando ajuda e o que pode acontecer depois; só *Liberar memória inativa* e *Limpar o cache de DNS* vêm marcadas, e nada roda sem confirmação.
- As tarefas que precisam de administrador rodam juntas, com um único pedido de senha.
- Resumo no topo: memória livre e usada, espaço livre, há quanto tempo o Mac está ligado e quantos snapshots locais existem.

<p align="center"><img src="docs/screenshots/manutencao.png" width="900" alt="Manutenção"></p>

### Privacidade

- Encontra cache, histórico, cookies e dados de formulários do Safari, Chrome, Edge, Brave, Firefox, Arc, Opera e Vivaldi, perfil por perfil.
- Também limpa as listas de itens recentes do macOS e as miniaturas da Visualização Rápida; as redes Wi‑Fi conhecidas aparecem só para consulta.
- Só o cache vem marcado; histórico, cookies e formulários têm o selo *Cuidado* e explicam o que você perde (por exemplo, sair das contas nos sites).
- Navegador aberto bloqueia a limpeza dos dados dele; o app oferece encerrá-lo antes. Tudo vai para a Lixeira.

<p align="center"><img src="docs/screenshots/privacidade.png" width="900" alt="Privacidade"></p>

> As capturas usam dados reais de um Mac; a de *Grandes e antigos* aponta para uma pasta de demonstração e, na de *Privacidade*, os nomes dos perfis do navegador foram trocados por nomes genéricos.

## Segurança em primeiro lugar

- **Tudo vai para a Lixeira**, sempre depois de uma confirmação que lista o que vai sair e quanto espaço libera. Dá para desfazer pelo Finder. As únicas remoções definitivas são esvaziar a própria Lixeira e os itens de sistema marcados por você na Limpeza do sistema, e o aviso deixa isso claro.
- **Caminhos protegidos**: pastas do sistema (`/System`, `/usr`, `/Library`…) e as pastas principais do usuário (Documentos, Mesa, Downloads, `~/Library`…) são recusadas, mesmo que algum módulo peça.
- **Senha de administrador só quando você pede.** O que mexe no sistema usa o pedido de senha padrão do macOS, uma vez por ação; nada fica instalado (nenhum ajudante, nenhuma permissão permanente). Na limpeza, só o conteúdo de uma lista fechada de pastas (`/Library/Caches`, `/Library/Logs`, `/private/var/log`, `/Library/Updates`) pode ser apagado, e cada caminho é conferido de novo, já como administrador, imediatamente antes de apagar, para um link trocado no meio do caminho não desviar a remoção.
- **Privacidade**: senhas, favoritos, extensões e configurações dos navegadores nunca são tocados; só os tipos de dado listados na tela.
- Pastas sem permissão de leitura são sinalizadas e o tamanho aparece como parcial, em vez de um número errado.

## Atualizações automáticas

A partir da versão 0.3, o FileDiet procura versões novas sozinho: ao abrir (no máximo uma vez a cada 24 horas, se a opção estiver ligada) ou pelo menu **FileDiet › Verificar atualizações…**. Quando há uma, mostra as notas da versão com **Atualizar agora**, **Lembrar depois** e **Pular esta versão**.

Desde a 0.7, a versão nova também aparece numa faixa no topo da janela (**Atualizar** abre as notas; o × fecha a faixa), e os **Ajustes** ficam no pé da barra lateral, além do menu e do ⌘,.

<p align="center"><img src="docs/screenshots/faixa-atualizacao.png" width="900" alt="Faixa de nova versão no topo da janela"></p>

Antes de instalar, tudo precisa passar:

- o pacote vem só da página de releases deste repositório, e o **SHA-256** dele confere com o publicado junto (sem o arquivo de verificação, o app só oferece abrir a página da release);
- o app novo tem uma **assinatura válida** (e o mesmo certificado do app em uso, quando ele tem um), o mesmo identificador e a versão anunciada;
- a versão antiga **vai para a Lixeira**, nunca é apagada; se algo falhar no meio, ela volta para o lugar.

As versões publicadas desde a 0.3.1 são assinadas ad-hoc (sem certificado). Nesse caso não há certificado para comparar, e o atualizador confere a integridade da assinatura, o identificador, a versão e o SHA-256 do pacote. O registro fica em `~/Library/Logs/FileDiet/updater.log`.

## Instalação

<img src="docs/icon.png" width="96" align="right" alt="Ícone do FileDiet">

1. Baixe o `.zip` da [versão mais recente](https://github.com/mandriaza/FileDiet/releases/latest) e descompacte.
2. Arraste o **FileDiet.app** para a pasta Aplicativos.
3. O app é para Macs com **Apple Silicon** e **macOS 14 ou mais novo**.
4. Como ele não é notarizado pela Apple, o macOS bloqueia a primeira abertura. Tente abrir uma vez e depois vá em
   **Ajustes do Sistema → Privacidade e Segurança** e clique em **Abrir Mesmo Assim**.
5. Na primeira varredura, o macOS pergunta pelas pastas Mesa, Documentos e Downloads: toque em **Permitir**.
   Para medir também a Lixeira, o Mail, o Safari e os dados de outros apps, toque em **Liberar acesso** no aviso do módulo:
   os Ajustes abrem no meio da tela com um guia ao lado (no macOS 27, escolha **Ignorar Proteções do Sistema**, não "Escolher Pastas").
   O FileDiet percebe sozinho quando o acesso chega.
6. Da versão 0.3 em diante, o app se atualiza sozinho (veja acima), sem repetir esses passos.

## Compilar do código

Precisa só das **Command Line Tools** (`xcode-select --install`), sem Xcode.

```sh
./build.sh        # compila e monta build/app.noindex/FileDiet.app
./install.sh      # compila, fecha o app aberto, instala em /Applications e abre
```

O `build.sh` compila com `swiftc` e assina com o certificado próprio do projeto (**FileDiet Signing**, no Chaveiro), para que todas as versões tenham a mesma identidade e o macOS mantenha permissões como o Acesso Total ao Disco entre atualizações. Sem esse certificado, assina ad-hoc.

Para regerar o ícone e o banner:

```sh
cat Tools/IconArt.swift Tools/make-icon.swift | swift - --preview docs/icon.png   # Resources/AppIcon.icns + prévia
cat Tools/IconArt.swift Tools/make-banner.swift | swift -                         # docs/banner.png
```

## Como funciona

App nativo em Swift 6 e SwiftUI, sem dependências. Os tamanhos vêm de `totalFileAllocatedSize`, o espaço realmente ocupado em disco.

```
Sources/
├── Core/          base comum: tema, medição de pastas, FileOps (Lixeira, caminhos protegidos), AdminRunner (senha de administrador)
├── Shell/         janela principal e barra lateral
├── Cleanup/       Escaneamento rápido e Limpeza do sistema (catálogo de categorias, varredura, limpeza)
├── Uninstaller/   lista de apps, busca de sobras e órfãs
├── LargeFiles/    varredura de arquivos grandes, filtros e agrupamento
├── DiskMap/       árvore de pastas e gráfico radial
├── Duplicates/    comparação por SHA-256, fotos semelhantes (Vision) e agrupamento
├── Monitor/       barra de menus, leitura de CPU/RAM/disco e avisos
├── History/       medições anteriores e relatório de crescimento
├── AppUpdates/    versões novas de apps (Sparkle, Homebrew, App Store)
├── Security/      estado de proteção e permissões (só leitura)
├── Startup/       leitura dos itens de início e ações (desativar, remover)
├── Maintenance/   catálogo de tarefas, execução e leituras do sistema
├── Privacy/       navegadores conhecidos, varredura de rastros e limpeza
└── Updater/       busca de versões no GitHub, verificação (SHA-256, assinatura) e instalação
Tools/             geradores do ícone e do banner
build.sh           compila e assina · install.sh instala em /Applications · release.sh publica uma versão
```

## Roteiro

- [x] v0.1: análise só leitura, lista por tamanho, Finder e exportação em Markdown.
- [x] v0.2: os cinco módulos, ícone novo, README com capturas de tela.
- [x] v0.3: Itens de início, Manutenção e Privacidade; limpeza de pastas do sistema com senha de administrador; atualizações automáticas; assinatura com certificado próprio e `install.sh`.
- [x] v0.4: módulo Duplicados (arquivos idênticos e fotos semelhantes) e novos alvos na Limpeza (instaladores, downloads antigos, anexos do Mail, dependências de projetos).
- [x] v0.5: barra de menus e avisos, histórico de medições, atualizações de apps, módulo Segurança, extensões/resetar/histórico no Desinstalador, apps pesados, mais tarefas de Manutenção e prévia dos arquivos antes de limpar.
- [x] v0.5.1: corrige o app que fechava logo ao abrir.
- [x] v0.5.2: clones APFS nos Duplicados, conferência dos arquivos antes de apagar, app mais leve e telas que se ajustam à largura da janela.
- [x] v0.5.3: Mapa do disco com a lista ao lado do gráfico e resumo da Manutenção na largura toda.
- [x] v0.6: detecção mais inteligente: caches fora de ~/Library/Caches (CapCut, Premiere, navegadores), versões repetidas nos Duplicados, "Onde está o espaço" no Escaneamento rápido, Acesso Total ao Disco guiado e textos que não cortam na janela mínima.
- [x] v0.7: interface mais viva: fundo com a cor de cada módulo, escaneamento com partículas, números que contam, confete ao terminar a limpeza, ícones coloridos, sons opcionais, faixa de versão nova no topo e Ajustes na barra lateral.
- [x] v0.7.1: um pedido de permissão só (Acesso Total ao Disco, explicado nas boas-vindas); nada de pedidos soltos por pasta, e a lista de itens de sessão só com o botão.
- [x] v0.9: visual novo: barra lateral em seções com o disco em anel, Escaneamento rápido refeito, tela de resultado da limpeza.
- [x] v0.8: segue a aparência do sistema (claro ou escuro) e usa Liquid Glass no macOS 26 ou mais novo (botões, faixa de versão, barra lateral).
- [x] v0.10: visual de primeira em todos os módulos (cartões no estilo dos widgets da Apple, ilustrações animadas, números grandes); assinatura fixa, para o macOS não esquecer as permissões a cada versão; permissões pedidas só quando precisa (primeiro as pastas Mesa, Documentos e Downloads; o Acesso Total ao Disco só para Lixeira, Mail, Safari e dados de outros apps), com um guia ao lado dos Ajustes.
- [x] v0.10.1–0.10.3: telas paradas leves (animações pelo Core Animation, CPU de até 44% para menos de 5%); limpeza do CapCut sem deslogar; modo claro conferido; Acesso Total ao Disco vale sem reabrir o app.
- [x] v0.11: exportar relatório em Markdown pelo menu; *Ver em Duplicados* em Grandes e antigos.

Roteiro em [docs/roadmap.md](docs/roadmap.md); histórico e decisões em [docs/historico.md](docs/historico.md) e [docs/decisoes.md](docs/decisoes.md).
