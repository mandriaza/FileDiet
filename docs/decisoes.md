
## 2026-12-18: Acesso Total ao Disco obrigatório
- O dono decidiu ("inegociável") que o FileDiet só funciona com o Acesso Total ao Disco. A folha de boas-vindas não fecha sem ele: tem só "Sair" e "Começar", que fica desligado até o acesso chegar. Notificações e Itens de início seguem opcionais na mesma folha.

## 2026-12-18: Acesso Total ao Disco só quando for preciso (substitui a decisão anterior)
- O dono decidiu que o FileDiet pede o Acesso Total ao Disco "apenas quando extremamente necessário". A folha de boas-vindas que bloqueava o app saiu.
- Cada módulo funciona com o que o macOS deixa ler. Quando falta o acesso, aparece o aviso do módulo; o botão dele abre o guia: Ajustes no meio da tela e instruções à direita.
- Notificações e Itens de início também só pedem permissão quando são usados.
- O dono pediu: antes do Acesso Total, pedir sempre os popups de pasta (Mesa, Documentos, Downloads). Saem na primeira varredura de Escaneamento, Limpeza, Grandes, Duplicados e Mapa. Pedir a pasta do usuário inteira não existe no macOS: as proteções valem por categoria.
- 2026-12-19: o dono retirou do plano a prévia (Quick Look) no Escaneamento rápido; a prévia fica nas telas que listam arquivos.

- 2026-12-18 (dono): versão nova tem que aparecer logo que sai no GitHub. O atualizador verifica ao abrir, a cada 15 min e ao voltar para o app (5 min); a automática mostra a faixa no topo.

## 2026-12-19: Sparkle dispensado
- O atualizador próprio (`Sources/Updater`, com verificação do pacote) já faz a verificação automática pedida em 18/12. Sparkle traria dependência externa, chave EdDSA e outro fluxo de assinatura sem ganho. Reabrir só se a notarização entrar e o dono quiser o fluxo do Sparkle.
