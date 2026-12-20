# Roadmap — FileDiet

Onde está e o que vem. O histórico por versão (v0.1 a v0.12.0) fica em [`historico.md`](historico.md).
Decisões em [`decisoes.md`](decisoes.md), erros em [`erros-e-licoes.md`](erros-e-licoes.md).
O comportamento atual está no código (`Sources/`), não nestes arquivos.

## Onde está
- v0.12.3 publicada (2026-12-19): arrasto da janela sem lag (desfoque desliga durante o movimento). Antes, v0.12.2: corrige o ícone (a 0.12.1 saiu com o do BarStats). Antes, v0.12.1: ícone em camadas e rótulos de VoiceOver. Antes, v0.12.0: fundo da janela translúcido e `Design.swift`. Antes, v0.11.2: Acesso Total reconhecido de novo.
- Assinatura fixa "FileDiet Signing 2" (chaveiro em `~/.config/filediet-signing`); o `release.sh` recusa ad-hoc.
- Publicar: `Resources/Info.plist`, commit e push, `./release.sh X.Y.Z notas.md`, `./install.sh` (skill `release`).
- Testes sem tela: `Tools/selftest.sh` (`--render`, `--cpu`), `Tools/scan.sh`, `Tools/telas.sh`, `Tools/capturas.sh`,
  `Tools/links-ajustes.sh`.

## Roteiro de teste do dono (uso real)
- [ ] Verificação automática: com uma versão nova no GitHub, a faixa aparece sozinha no topo (ao abrir, a cada
      15 min ou ao voltar para o app depois de 5 min). "Atualizar agora" pelo menu já ok (19/12).
- [ ] Arquivo › Exportar Relatório… (⇧⌘E) gera um Markdown com disco, Limpeza, Grandes e Duplicados.
- [ ] Grandes e antigos: clicar no selo "Cópia repetida" abre Duplicados na mesma pasta.
- [ ] Tirar e devolver o Acesso Total uma vez: as telas se atualizam sozinhas, sem reabrir.
- [ ] Ícone da barra de menus e notificações (pouco espaço, Lixeira grande) ao vivo.
- [ ] Ícone novo em camadas: ver no Dock e nos Ajustes em claro, escuro e tingido (macOS 26+).

## Próximos passos
Cada passo termina compilando, com as telas no render (claro e escuro) e a CPU parada medida.

- [x] 1. Sistema visual: `Sources/Core/Design.swift` com raios, espaçamentos e tipos (raios e 3 tipos de número já
      usados nas telas; compila, 19 telas renderizam). Falta migrar espaçamentos e demais fontes aos poucos, junto dos passos 2 e 3.
- [x] 2. Tela inicial de cada módulo no padrão "uma ideia por tela": ilustração grande, frase curta, um botão.
      Um módulo por vez; conferir pelo render. Feito 19/12: os módulos com escaneamento já abrem com herói e um botão; Segurança, Atualizações e Itens de início leem na hora e mostram o resultado.
- [x] 3. HIG 1b: fundo translúcido atrás do conteúdo (Materials, Sidebars), no lugar do fundo opaco. Feito 19/12: `WindowBlur` (desfoque atrás da janela) sob o fundo do tema a 86%; falta ver na janela real (passo 5).
- [x] 4. HIG 1c: reavaliar as cores dos ícones da barra lateral (mantidas por orientarem; mudar só se o dono achar demais). Decisão 19/12: mantidas.
- [x] 5. Revisão visual na janela real ativa (computer-use com permissão do dono), módulo a módulo, com a régua
      CleanMyMac. Feito 19/12 na cópia instalada (0.11.2 + passos 1 a 4): Escaneamento, Grandes, Mapa, Itens de início, Manutenção, Privacidade e Segurança sem corte e com o fundo translúcido; sem achados.

- [x] 6. Xcode (instalado 19/12). Feito 19/12:
  - (a) Instruments pelo `xctrace` (Time Profiler, Allocations, Leaks) com `--scan all`: perfil plano, sem ponto quente dominante; pico de memória 17,7 MB; Leaks sem vazamento. CPU parada na versão otimizada: 1,6 a 1,8% (Limpeza, Duplicados, Segurança; a de teste -Onone dá até 6%).
  - (b) XCTest: `Tools/testes.sh` (SwiftPM em `Package.swift`, só para teste) roda 8 testes: proteção de caminhos, versões repetidas, Duplicados, Grandes e classificação; só lê pastas temporárias.
  - (c) Notarização: **bloqueada**, falta conta Apple Developer paga; fica para quando houver.
  - (d) Sparkle: dispensado, o atualizador próprio já verifica ao abrir, a cada 15 min e ao voltar ao app (ver decisoes.md).
  - (e) Ícone em camadas `Resources/FileDietIcon.icon` (gerado por `Tools/make-icon-layers.swift`, compilado pelo `actool` no `build.sh`) para claro, escuro e tingido no macOS 26+; 4 botões só com ícone ganharam rótulo para o VoiceOver. Falta o dono ver o ícone escuro/tingido no Dock.

- [x] 7. Mais testes (feito 19/12): 17 testes XCTest no total (atualizador: versão, checksum, ad-hoc; Limpeza: filtro e medição; Mapa de disco: árvore, agrupamento de pequenos, cancelamento). `CLAUDE.md` do projeto manda rodar `Tools/testes.sh` antes de todo commit de passo. Testes só leem pastas temporárias; nunca mandam nada para a Lixeira.

- [x] 8. Acessibilidade geral (feito 19/12, por código): linhas clicáveis de Grandes, Duplicados, Manutenção e Mapa agora são botões para o VoiceOver (com ações Marcar/Desmarcar/Pré-visualizar/Abrir pasta e estado selecionado); gráfico em anéis com rótulo e dica; movimento já respeita "Reduzir movimento". Não medidos: contraste e ordem de foco (precisam do Accessibility Inspector, só pela interface).
- [x] 9. Desempenho (feito 19/12): `--scan diskmap [pasta]` novo; Mapa de disco varreu 149 mil arquivos (38 GB) em 1,3 s com 25 MB de memória; hang-risks do Instruments zerado em Limpeza, Mapa, Grandes e Duplicados (janela parada). Sem ajuste necessário.
- [x] 10. Recurso novo (feito 19/12): aviso "Downloads grande" (padrão 10 GB, configurável em Ajustes › Avisos), junto dos avisos de pouco espaço, Lixeira e memória (no máximo 1 por dia, só com Acesso Total, nunca apaga). Caches ficaram de fora (já cobertos pela Limpeza). 18 testes.
  - [ ] Roteiro do dono: com Downloads acima do limite, a notificação aparece uma vez e some no dia seguinte só se continuar grande.
- [x] 11. Capturas e README (feito 19/12): 11 capturas refeitas pelo `Tools/capturas.sh` com o fundo translúcido; README cita o aviso de Downloads. `barra-de-menus.png` e `faixa-atualizacao.png` não entram no script e ficaram como estavam.
Ordem: 8, 9, 10, 11 (as capturas por último, com o visual final).

## Fica de fora
Antivírus e tempo real, VPN e bloqueio de anúncios, remover idiomas e binários universais, trituradora, recursos de
disco do DiskGeeker, limpeza de nuvem e Gmail, explicação por IA. Motivos em [`historico.md`](historico.md).
