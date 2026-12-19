# Erros e lições

## 2026-12-18 — Duas cópias do FileDiet no Launchpad
- **O que houve:** a cópia de teste `build/FileDiet.app` apareceu no Launchpad ao lado da instalada.
- **Causa:** rodei o `--scan` direto de dentro do `.app` de build/ e, pior, o Spotlight indexa `build/` e
  registra o app de novo sozinho em menos de 30 s, mesmo depois do `lsregister -u` do `build.sh`
  (o `lsregister` mostra "from spotlight"). `.metadata_never_index` não adianta.
- **Como evitar:** o app compilado fica em `build/app.noindex/` (o Spotlight ignora pastas `.noindex`);
  o modo sem janela roda por `Tools/scan.sh`, que copia só o executável para fora do `.app`. Regra do dono:
  nunca duas cópias no Launchpad, nem em teste.

## 2026-12-18 — Janela inteira renderizada fora da tela não serve para capturas
- **O que houve:** tentei gerar as capturas do README renderizando a `RootView` inteira no modo `--render`.
- **Causa:** a barra lateral (List de sidebar) usa material com vibrancy, que `cacheDisplay` não desenha:
  os nomes dos módulos saem quase invisíveis e a linha selecionada fica preta. Além disso, o escaneamento
  real mostra pastas pessoais do dono.
- **Como evitar:** o modo de teste serve para conferir telas de módulos isoladas; capturas da janela
  inteira para o README só da janela real, com dados de demonstração.

## 2026-12-18 — Faixa de versão nova não apareceu
- **O que houve:** publiquei a 0.7.1 pouco depois de o dono instalar a 0.7.0; a faixa não apareceu.
- **Causa:** a verificação automática só rodava 1 vez a cada 24 h (a última tinha sido na instalação).
- **Como evitar:** verificar sempre ao abrir e a cada 4 h; ao publicar duas versões seguidas, avisar o
  dono para usar "Verificar atualizações…" até a nova regra estar instalada.

## 2026-12-18 — Guia abria Privacidade e Segurança, não a lista de Acesso Total ao Disco
- **O que houve:** o dono tocou em liberar acesso e os Ajustes pararam na página principal de Privacidade.
- **Causa:** URL com o identificador antigo (`com.apple.preference.security?Privacy_AllFiles`); no macOS atual
  o painel é a extensão `com.apple.settings.PrivacySecurity.extension`, e só ela aceita a âncora.
- **Como evitar:** atalhos para Ajustes usam o identificador da extensão (ver `CFBundleIdentifier` em
  /System/Library/ExtensionKit/Extensions/*.appex e as âncoras em TCCServiceList.plist).

## 2026-12-18 — Capturas não mostram a cor do Liquid Glass
- **O que houve:** nas capturas (`Tools/capturas.sh`) os botões de vidro tingido saíram cinza; na tela real, com a janela ativa, ficam verdes (conferido na tela).
- **Causa:** a janela de captura nunca fica ativa (fica atrás, ou o macOS recusa `activate` vindo de processo lançado pelo terminal), e o vidro tira a cor em janela inativa. `controlActiveState` não muda isso.
- **Como evitar:** não confiar em captura para conferir cor de vidro; olhar a janela real ativa. Capturas do README da v0.8 ficaram as da v0.7 até haver jeito de ativar a janela de captura.

## 2026-12-18: lições da v0.9/v0.10 (visual)
- **Interface básica:** seguir só a HIG deixou o app com cara de app de sistema, e o dono achou feio. Antes de desenhar, buscar referências: `~/Claude/Apple HIG/referencias-visuais/`, vencedores do Apple Design Award, widgets da Apple e o CleanMyMac como régua de nível.
- **TimelineView em tela parada:** travava e gastava CPU nos ícones flutuantes. Animação contínua só com `phaseAnimator` ou animação declarativa, e `drawingGroup()` em peças com gradiente.
- **Render sem janela com vidro:** um `glassEffect` deixa o PNG inteiro em branco. `primaryActionStyle()` usa o botão antigo quando `FILEDIET_RENDER_SIZE` está definida.
- **Cortes na janela baixa:** o herói dos Duplicados cortava o botão. Herói sempre dentro de `ViewThatFits(in: .vertical)`, com versão compacta e `ScrollView` como último recurso. Rótulo e data longos truncavam nos cartões da Manutenção: textos curtos e data sem ano.
- **Interruptor:** `Toggle` com rótulo deixa a chave colada no texto. Usar `HStack` com texto, `Spacer` e `Toggle().labelsHidden()`.
- **Zero em destaque:** "Zero bytes" ou "Zero KB" grande e verde parece erro. Valor zero some ou vira "Nada marcado".
- **Conferência:** testar cada tela na janela real ativa e em vários tamanhos (mínimo, médio, tela cheia), nos modos claro e escuro.
- **Agentes em paralelo no mesmo projeto:**
  - um quebrava a compilação do outro ("modified during the build"), resolvido com trava no build;
  - nunca mandar terminar "rápido", porque um deles entregou 75% sem compilar;
  - usar `-Onone -j NCPU` e incremental, que deixaram o build em 0,7 a 10 s.
- **Assinatura ad-hoc:** fazia o macOS esquecer o Acesso Total ao Disco a cada versão. Certificado fixo num chaveiro próprio, e o `release.sh` recusa ad-hoc.
- **Permissões espalhadas:** cada permissão era pedida só quando um módulo precisava, e o dono quer todas de uma vez. A primeira abertura mostra uma folha com Acesso Total, Notificações e Automação, cada uma com o seu estado ao vivo.
  - Testar com `tccutil reset All br.local.filediet` e `defaults delete br.local.filediet welcome.perms.v1`.
  - O `tccutil` não zera as Notificações: se foram negadas antes, o botão abre os Ajustes.
- **Endereço do Acesso Total no macOS 26/27:** `...PrivacySecurity.extension?Privacy_AllFiles` só rola a página até a linha, sem abrir a lista, e nenhum outro endereço abre (testados 5). Tentar ler o TCC.db também não põe mais o app na lista.
  - Solução: uma janelinha flutuante com o ícone do app para arrastar até a lista, como nos apps de limpeza conhecidos.
  - O arrasto do SwiftUI (`onDrag`) ativa o app, e a janela principal cobre os Ajustes. Usar `NSDraggingSource` do AppKit num `NSPanel` que não ativa o app.
  - Arrasto sintético (computer-use) não inicia uma sessão de arrasto: esse teste precisa ser feito à mão.
- **Ajustes no meio da tela:** `tell application "System Settings" to set bounds of window 1` funciona e pede só a Automação para os Ajustes, sem Acessibilidade. O guia se posiciona pela moldura da janela, lida com `CGWindowListCopyWindowInfo`, que não exige gravação de tela.
- **macOS 27, passo novo no Acesso Total:** depois de adicionar o app, o sistema mostra "Escolha as pastas que o app pode acessar, em vez de ter acesso total ao disco", com os botões "Ignorar Proteções do Sistema", "Cancelar" e "Escolher Pastas" (este é o botão em destaque). Para o acesso total, o botão certo é "Ignorar Proteções do Sistema". O guia ganhou esse passo e avisa para não usar "Escolher Pastas".

- 2026-12-18: Limpar 'Caches de apps de vídeo' deslogava o CapCut (achado pelo dono). (serve a outros projetos)
  Causa: ~/Movies/CapCut/User Data/Cache não é só cache: guarda bancos de login e estado (ressdk_db, ILASDKDB, cloudDraft, strategy…) e o alvo apagava todas as subpastas. Como evitar: Pasta 'Cache' de app conhecido: listar o conteúdo e proteger bancos/estado (HiddenCaches.knownKeep); conferir login do app depois de limpar.

- 2026-12-18: Telas paradas gastavam 27–44% de CPU (Escaneamento, Manutenção, Limpeza, Mapa). (serve a outros projetos)
  Causa: Animação contínua com phaseAnimator faz o SwiftUI refazer a vista (com sombras) a cada quadro. Como evitar: Movimento contínuo decorativo só por Core Animation (loopMotion); medir com 'selftest.sh --cpu <módulo>' antes de publicar.

- 2026-12-18: Medição de CPU deu ~100% em todo módulo. (serve a outros projetos)
  Causa: O wait() com RunLoop.run(until:) gira sem dormir quando não há fontes de entrada; media o próprio laço. Como evitar: Para medir CPU, esperar com Timer e app.run(), nunca laço de espera próprio.

- 2026-12-19: Botões principais cinza claro com texto branco no modo claro (ilegíveis). (serve a outros projetos)
  Causa: A tinta do .glassEffect some com a janela inativa e o vidro fica cinza; no claro o texto branco perde contraste. Como evitar: Botão com texto branco sobre vidro leva base de cor sólida por baixo; conferir capturas em claro e escuro com a janela inativa.

- 2026-12-19: Comemoração seguia redesenhando a cada quadro depois das partículas.
  Causa: TimelineView(.animation) das partículas ficava ativo até tocar em Pronto, embora a explosão durasse ~3 s. Como evitar: Animação de duração fixa tira o TimelineView da tela ao terminar (flag com asyncAfter); medir com FD_CELEBRATE.

- 2026-12-19: Depois de liberar o Acesso Total ao Disco era preciso reabrir o FileDiet (achado pelo dono).
  Causa: A checagem do acesso só rodava com o guia aberto (e parava ao fechá-lo); ligar o app direto nos Ajustes não era percebido. Ao perceber, só Limpeza e Privacidade mediam de novo. Como evitar: Vigia global enquanto falta o acesso (3 s e ao voltar para o app); ao chegar, refazer toda varredura parcial; botão Reabrir no guia.

- 2026-12-19: Ligar o Firewall pela recomendação abria o lugar errado nos Ajustes (achado pelo dono). (serve a outros projetos)
  Causa: O link usava com.apple.Firewall-Settings.extension, que não existe mais; o Firewall fica em Rede (com.apple.Network-Settings.extension?Firewall). Como evitar: Conferir os links x-apple.systempreferences contra /System/Library/ExtensionKit/Extensions a cada macOS novo (laço com PlistBuddy).

- 2026-12-19: Com o Acesso Total ao Disco ligado, o FileDiet continuava pedindo (achado pelo dono). (serve a outros projetos)
  Causa: O teste do acesso abria só `~/Library/Application Support/com.apple.TCC/TCC.db`, que não existe neste macOS; "arquivo não existe" virava "sem acesso". Como evitar: Testar vários locais protegidos e aceitar o primeiro que abrir; teste sem tela com `open … --args --access`, nunca rodando o binário pelo Terminal (aí vale o acesso do Terminal).

- 2026-12-19: Expliquei ao dono que a verificação de atualização era "a cada 24 h" (achado pelo dono). (serve a outros projetos)
  Causa: Li a seção "Atualizações automáticas" do PLANO, escrita em 11/12 e nunca atualizada; o código verifica ao abrir, a cada 15 min e ao voltar ao app desde 18/12. Como evitar: Comportamento atual se confere no código; ao mudar um comportamento, atualizar no mesmo commit a seção do plano que o descreve e marcar o trecho antigo como superado (aviso no topo do PLANO).

## 2026-12-19: FileDiet 0.12.1 saiu com o ícone do BarStats
- O que houve: o `build.sh` chamou o `actool` com caminho relativo (`Resources/AppIcon.icon`); o `actool` exporta o ícone por um processo auxiliar que resolveu o caminho pela pasta de outro projeto (BarStats) e empacotou o ícone dele. O nome `AppIcon` igual nos dois apps também ajudou a confundir. A prévia que conferi veio de outra compilação e não pegou o erro.
- Como evitar: `actool` sempre com caminho absoluto e nome de ícone único por app (`FileDietIcon`); olhar o ícone do `.app` final, não o da compilação de teste; o `build.sh` agora para com ERRO se o `actool` falhar.
