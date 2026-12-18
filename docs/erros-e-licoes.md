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
