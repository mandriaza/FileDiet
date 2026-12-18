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
